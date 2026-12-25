import XCTest
@testable import LacunaKit

final class DatabaseTests: XCTestCase {
    private func make() throws -> Database {
        let database = try Database(path: temporaryFolder().appendingPathComponent("a file?.sqlite").path, mode: .readWrite)
        try database.execute("CREATE TABLE t (a INTEGER, b REAL, c TEXT, d BLOB)")
        return database
    }

    func testValuesComeBackAsTheyWere() throws {
        let database = try make()
        XCTAssertEqual(try database.run("INSERT INTO t VALUES (?,?,?,?)", 7, .real(0.5), "it's; DROP TABLE t", .blob(Data([1, 0, 2]))), 1)
        try database.run("INSERT INTO t VALUES (?,?,?,?)", nil, Value(nil as Double?), Value(nil as String?), .null)
        try database.run("INSERT INTO t VALUES (?,?,?,?)", 8, Value(1.5), Value("é"), .blob(Data()))
        let rows = try database.rows("SELECT * FROM t ORDER BY rowid") { row in
            "\(row.int(0)) \(row.real(1)) \(row.text(2)) \(row.blob(3).map { $0 }) \(row.isNull(0)) \(row.optionalInt(0) ?? -1) \(row.optionalReal(1) ?? -1) \(row.optionalText(2) ?? "-")"
        }
        XCTAssertEqual(rows, ["7 0.5 it's; DROP TABLE t [1, 0, 2] false 7 0.5 it's; DROP TABLE t", "0 0.0  [] true -1 -1.0 -", "8 1.5 é [] false 8 1.5 é"])
        XCTAssertEqual(try database.first("SELECT c FROM t WHERE a = ?", 8) { $0.text(0) }, "é")
        XCTAssertNil(try database.first("SELECT c FROM t WHERE a = ?", 9) { $0.text(0) })
        XCTAssertNoThrow(try database.run("SELECT a FROM t"), "rows that nobody reads")
    }

    func testATransactionIsWholeOrNothing() throws {
        let database = try make()
        struct Stop: Error {}
        XCTAssertThrowsError(try database.transaction {
            try database.run("INSERT INTO t (a) VALUES (1)")
            throw Stop()
        }) { XCTAssertTrue($0 is Stop) }
        XCTAssertEqual(try database.first("SELECT count(*) FROM t") { $0.int(0) }, 0)
        _ = try database.transaction { try database.run("INSERT INTO t (a) VALUES (1)") }
        XCTAssertEqual(try database.first("SELECT count(*) FROM t") { $0.int(0) }, 1)
    }

    func testMistakesAreReported() throws {
        let database = try make()
        XCTAssertThrowsError(try database.execute("CREATE TABEL x")) { XCTAssertTrue("\($0)".contains("syntax error")) }
        XCTAssertThrowsError(try database.run("SELECT * FROM missing")) { XCTAssertTrue("\($0)".contains("no such table")) }
        XCTAssertThrowsError(try database.run("SELECT 1", 5)) { XCTAssertNotEqual(($0 as? DatabaseError)?.code, 0) }
        try database.execute("CREATE TABLE u (a INTEGER PRIMARY KEY); INSERT INTO u VALUES (1)")
        XCTAssertThrowsError(try database.run("INSERT INTO u VALUES (1)")) { XCTAssertFalse(($0 as? DatabaseError)?.isFull ?? true) }
        XCTAssertThrowsError(try Database(path: "/nowhere/at all", mode: .readWrite))
        database.close()
        XCTAssertThrowsError(try database.run("SELECT 1"))
    }

    func testAFullDiskIsNamed() throws {
        let database = try make()
        try database.execute("PRAGMA max_page_count = 3")
        XCTAssertThrowsError(try database.run("INSERT INTO t (d) VALUES (?)", .blob(Data(count: 100_000)))) { XCTAssertTrue(($0 as? DatabaseError)?.isFull ?? false) }
    }

    func testAReadOnlyFileStaysAsItIs() throws {
        XCTAssertThrowsError(try Database(path: Words.path, mode: .readOnly).run("DELETE FROM word"))
    }
}
