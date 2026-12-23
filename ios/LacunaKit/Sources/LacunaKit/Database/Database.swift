import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

/// What SQLite said when something went wrong.
public struct DatabaseError: Error, Equatable, CustomStringConvertible {
    public let code: Int32
    public let message: String

    public var description: String { "SQLite \(code): \(message)" }
    /// The disk has no room left.
    public var isFull: Bool { code & 0xFF == SQLITE_FULL }
    /// The file is not a database, or is broken.
    public var isDamaged: Bool { [SQLITE_CORRUPT, SQLITE_NOTADB].contains(code & 0xFF) }
}

/// A value bound to a statement.
public enum Value: Equatable, Sendable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByNilLiteral {
    case null, int(Int), real(Double), text(String), blob(Data)

    public init(stringLiteral value: String) { self = .text(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    public init(nilLiteral: ()) { self = .null }
    public init(_ value: String?) { self = value.map(Value.text) ?? .null }
    public init(_ value: Int?) { self = value.map(Value.int) ?? .null }
    public init(_ value: Double?) { self = value.map(Value.real) ?? .null }
}

/// The current row of a query. Only valid while the query reads it.
public struct Row {
    fileprivate let statement: OpaquePointer

    public func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
    public func real(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
    public func text(_ column: Int32) -> String { sqlite3_column_text(statement, column).map { String(cString: $0) } ?? "" }
    public func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
    public func optionalInt(_ column: Int32) -> Int? { isNull(column) ? nil : int(column) }
    public func optionalReal(_ column: Int32) -> Double? { isNull(column) ? nil : real(column) }
    public func optionalText(_ column: Int32) -> String? { isNull(column) ? nil : text(column) }
    public func blob(_ column: Int32) -> Data {
        guard let bytes = sqlite3_column_blob(statement, column) else { return Data() }
        return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
    }
}

/// A small wrapper over the system SQLite. Values are always bound, never pasted into a statement (OWASP: injection).
/// One lock guards the connection, so it can be used from any task.
public final class Database: @unchecked Sendable {
    public enum Mode { case readOnly, readWrite }

    private let lock = NSRecursiveLock()
    private var handle: OpaquePointer?
    private var statements: [String: OpaquePointer] = [:]

    /// `readOnly` opens a file that nothing else changes, such as the word database in the app.
    public init(path: String, mode: Mode) throws {
        let flags: Int32, name: String
        switch mode {
        case .readOnly:
            flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
            let escaped = path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path
            name = "file:\(escaped)?immutable=1"
        case .readWrite:
            flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
            name = path
        }
        let code = sqlite3_open_v2(name, &handle, flags, nil)
        guard code == SQLITE_OK else {
            let error = lastError(code)
            sqlite3_close_v2(handle)
            handle = nil
            throw error
        }
    }

    deinit { close() }

    public func close() {
        lock.withLock {
            statements.values.forEach { sqlite3_finalize($0) }
            statements = [:]
            sqlite3_close_v2(handle)
            handle = nil
        }
    }

    /// Runs statements that return nothing, such as a schema.
    public func execute(_ sql: String) throws {
        try lock.withLock {
            let code = sqlite3_exec(handle, sql, nil, nil, nil)
            guard code == SQLITE_OK else { throw lastError(code) }
        }
    }

    /// Runs one statement and returns how many rows it changed.
    @discardableResult
    public func run(_ sql: String, _ values: Value...) throws -> Int {
        try lock.withLock {
            _ = try rows(sql, values) { _ in }
            return Int(sqlite3_changes(handle))
        }
    }

    public func rows<T>(_ sql: String, _ values: Value..., read: (Row) throws -> T) throws -> [T] {
        try rows(sql, values, read: read)
    }

    public func rows<T>(_ sql: String, _ values: [Value], read: (Row) throws -> T) throws -> [T] {
        try lock.withLock {
            let statement = try prepared(sql)
            defer {
                sqlite3_reset(statement)
                sqlite3_clear_bindings(statement)
            }
            for (i, value) in values.enumerated() { try bind(value, at: Int32(i + 1), in: statement) }
            var out: [T] = []
            while true {
                let code = sqlite3_step(statement)
                if code == SQLITE_DONE { return out }
                guard code == SQLITE_ROW else { throw lastError(code) }
                out.append(try read(Row(statement: statement)))
            }
        }
    }

    public func first<T>(_ sql: String, _ values: Value..., read: (Row) throws -> T) throws -> T? {
        try rows(sql, values, read: read).first
    }

    /// Everything in `body` is kept, or, when it throws, nothing is.
    public func transaction<T>(_ body: () throws -> T) throws -> T {
        try lock.withLock {
            try execute("BEGIN IMMEDIATE")
            do {
                let result = try body()
                try execute("COMMIT")
                return result
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        }
    }

    private func prepared(_ sql: String) throws -> OpaquePointer {
        if let found = statements[sql] { return found }
        var statement: OpaquePointer?
        let code = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard code == SQLITE_OK, let statement else { throw lastError(code) }
        statements[sql] = statement
        return statement
    }

    private func bind(_ value: Value, at index: Int32, in statement: OpaquePointer) throws {
        let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self) // SQLITE_TRANSIENT: SQLite keeps its own copy
        let code: Int32 = switch value {
        case .null: sqlite3_bind_null(statement, index)
        case .int(let x): sqlite3_bind_int64(statement, index, Int64(x))
        case .real(let x): sqlite3_bind_double(statement, index, x)
        case .text(let x): sqlite3_bind_text(statement, index, x, -1, copy)
        case .blob(let x): x.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), copy) }
        }
        guard code == SQLITE_OK else { throw lastError(code) }
    }

    private func lastError(_ code: Int32) -> DatabaseError {
        DatabaseError(code: code, message: handle.map { String(cString: sqlite3_errmsg($0)) } ?? "The database is closed.")
    }
}
