import Foundation

public enum BackupError: Error, Equatable {
    case notOurs, tooNew, damaged

    public var message: String {
        switch self {
        case .notOurs: "This is not a Lacuna backup."
        case .tooNew: "This backup was made by a newer version of Lacuna. Update the app, then restore it."
        case .damaged: "This backup is damaged and cannot be read. Nothing was changed."
        }
    }
}

/// A backup is one file: a copy of the progress file. It holds no Merriam-Webster key and none of their content.
public enum Backup {
    public static let fileExtension = "lacuna"

    /// What the user sees before a backup replaces their progress.
    public struct Summary: Equatable, Sendable {
        public let answers: Int
        public let words: Int
        public let last: Date?
    }

    public static func name(_ date: Date, calendar: Calendar) -> String {
        let d = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "Lacuna %04d-%02d-%02d.%@", d.year ?? 0, d.month ?? 0, d.day ?? 0, fileExtension)
    }

    /// Writes a copy that is whole even while the app goes on.
    public static func write(_ store: ProgressStore, to url: URL) throws {
        let files = FileManager.default
        let temporary = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: temporary) }
        try store.database.run("VACUUM INTO ?", .text(temporary.path))
        let data = try Data(contentsOf: temporary)
        try data.write(to: url, options: .atomic)
    }

    /// Checks a file from outside before anything in it is used (OWASP: untrusted input).
    public static func inspect(_ url: URL) throws -> Summary {
        try open(copyOf: url) { database in
            Summary(answers: try database.first("SELECT count(*) FROM answer") { $0.int(0) } ?? 0,
                    words: try database.first("SELECT count(*) FROM card") { $0.int(0) } ?? 0,
                    last: try database.first("SELECT max(at) FROM answer") { $0.optionalReal(0).map(Date.init(timeIntervalSince1970:)) } ?? nil)
        }
    }

    /// Puts a checked backup in the place of the progress file. When anything is wrong, the old file stays as it was.
    /// The store must be closed first and opened again afterwards.
    public static func restore(_ url: URL, over target: URL) throws {
        _ = try inspect(url)
        let files = FileManager.default
        let copy = target.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        defer { try? files.removeItem(at: copy) }
        try files.copyItem(at: url, to: copy)
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: target)
        }
    }

    /// Keeps the newest seven copies. Only files with exactly our kind of name are touched.
    static func removeOldCopies(in folder: URL) throws {
        let copies = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.wholeMatch(of: /Lacuna \d{4}-\d\d-\d\d\.lacuna/) != nil }.sorted()
        for name in copies.dropLast(7) { try FileManager.default.removeItem(at: folder.appendingPathComponent(name)) }
    }

    private static func open<T>(copyOf url: URL, _ read: (Database) throws -> T) throws -> T {
        let database: Database
        do { database = try Database(path: url.path, mode: .readOnly) } catch is DatabaseError { throw BackupError.notOurs }
        defer { database.close() }
        do {
            try ProgressStore.check(database)
            let tables = Set(try database.rows("SELECT name FROM sqlite_master WHERE type = 'table'") { $0.text(0) })
            // a file with triggers or views could run statements of its own, and ours never has any
            let foreign = try database.first("SELECT count(*) FROM sqlite_master WHERE type IN ('trigger', 'view')") { $0.int(0) } ?? 0
            guard tables == ["answer", "card", "mark", "result", "day", "setting"], foreign == 0 else { throw BackupError.notOurs }
            return try read(database)
        } catch let error as DatabaseError {
            throw error.message.contains("not a database") ? BackupError.notOurs : BackupError.damaged
        }
    }
}
