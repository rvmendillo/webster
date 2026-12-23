import Foundation

/// The user's progress, in one small SQLite file.
public final class ProgressStore: Sendable {
    /// Marks the file as Lacuna's: "LCNA".
    static let application = 0x4C43_4E41
    static let version = 1

    static let schema = """
    CREATE TABLE answer (id INTEGER PRIMARY KEY, word TEXT NOT NULL, kind INTEGER NOT NULL, right INTEGER NOT NULL, hard INTEGER NOT NULL,
      seconds REAL NOT NULL, at REAL NOT NULL, place INTEGER NOT NULL);
    CREATE INDEX answer_word ON answer (word);
    CREATE TABLE card (word TEXT PRIMARY KEY, stability REAL NOT NULL, difficulty REAL NOT NULL, last REAL NOT NULL, due REAL NOT NULL, taught REAL NOT NULL) WITHOUT ROWID;
    CREATE TABLE mark (word TEXT PRIMARY KEY, mark INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE result (id INTEGER PRIMARY KEY, test TEXT NOT NULL, at REAL NOT NULL, seconds REAL NOT NULL, right INTEGER NOT NULL, asked INTEGER NOT NULL,
      low REAL, high REAL, missed TEXT NOT NULL);
    CREATE TABLE day (day REAL PRIMARY KEY, known REAL NOT NULL, low REAL NOT NULL, high REAL NOT NULL, mastered INTEGER NOT NULL, learning INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE setting (key TEXT PRIMARY KEY, value TEXT NOT NULL) WITHOUT ROWID;
    """

    public let url: URL
    let database: Database

    /// Opens the file, or makes a new one.
    public init(url: URL) throws {
        self.url = url
        database = try Database(path: url.path, mode: .readWrite)
        // The file may be copied by the user at any time, so nothing is left in side files.
        try database.execute("PRAGMA journal_mode = DELETE; PRAGMA synchronous = FULL")
        let version = try database.first("PRAGMA user_version") { $0.int(0) } ?? 0
        if version == 0 {
            try database.transaction {
                try database.execute(Self.schema + "PRAGMA application_id = \(Self.application); PRAGMA user_version = \(Self.version)")
            }
        }
        try Self.check(database)
    }

    /// Throws unless this is a whole file of ours that this version of the app can read.
    static func check(_ database: Database) throws {
        guard try database.first("PRAGMA application_id", read: { $0.int(0) }) == application else { throw BackupError.notOurs }
        guard try database.first("PRAGMA user_version", read: { $0.int(0) }) ?? 0 <= version else { throw BackupError.tooNew }
        guard try database.first("PRAGMA quick_check", read: { $0.text(0) }) == "ok" else { throw BackupError.damaged }
    }

    public func close() { database.close() }

    // MARK: answers

    public func add(_ answers: [Answer]) throws {
        try database.transaction {
            for a in answers {
                try database.run("INSERT INTO answer (word, kind, right, hard, seconds, at, place) VALUES (?,?,?,?,?,?,?)", .text(a.word), .int(a.kind.rawValue), .int(a.isRight ? 1 : 0),
                                 .int(a.wasHard ? 1 : 0), .real(a.seconds), .real(a.date.timeIntervalSince1970), .int(a.place.rawValue))
            }
        }
    }

    /// Every answer, oldest first. Kinds from a later version of the app are left out.
    public func answers() throws -> [Answer] {
        try database.rows("SELECT word, kind, right, hard, seconds, at, place FROM answer ORDER BY at, id", read: Self.answer).compactMap { $0 }
    }

    public func answers(of word: String) throws -> [Answer] {
        try database.rows("SELECT word, kind, right, hard, seconds, at, place FROM answer WHERE word = ? ORDER BY at, id", .text(word), read: Self.answer).compactMap { $0 }
    }

    /// The only answers that can be taken back: what the user said about a word when sorting (Undo).
    func removeClaims(of word: String) throws {
        try database.run("DELETE FROM answer WHERE word = ? AND kind = ? AND place = ?", .text(word), .int(Kind.claim.rawValue), .int(Answer.Place.quickSort.rawValue))
    }

    private static func answer(_ row: Row) -> Answer? {
        guard let kind = Kind(rawValue: row.int(1)), let place = Answer.Place(rawValue: row.int(6)) else { return nil }
        return Answer(word: row.text(0), kind: kind, isRight: row.int(2) != 0, wasHard: row.int(3) != 0, seconds: row.real(4), date: Date(timeIntervalSince1970: row.real(5)), place: place)
    }

    // MARK: cards and marks

    public func save(_ card: Card) throws {
        try database.run("INSERT OR REPLACE INTO card VALUES (?,?,?,?,?,?)", .text(card.word), .real(card.memory.stability), .real(card.memory.difficulty),
                         .real(card.last.timeIntervalSince1970), .real(card.due.timeIntervalSince1970), .real(card.taught.timeIntervalSince1970))
    }

    public func cards() throws -> [Card] {
        try database.rows("SELECT word, stability, difficulty, last, due, taught FROM card") {
            Card(word: $0.text(0), memory: Memory(stability: $0.real(1), difficulty: $0.real(2)), last: Date(timeIntervalSince1970: $0.real(3)),
                 due: Date(timeIntervalSince1970: $0.real(4)), taught: Date(timeIntervalSince1970: $0.real(5)))
        }
    }

    public func set(_ mark: Mark?, for word: String) throws {
        if let mark {
            try database.run("INSERT OR REPLACE INTO mark VALUES (?,?)", .text(word), .int(mark.rawValue))
        } else {
            try database.run("DELETE FROM mark WHERE word = ?", .text(word))
        }
    }

    public func marks() throws -> [String: Mark] {
        Dictionary(uniqueKeysWithValues: try database.rows("SELECT word, mark FROM mark") { ($0.text(0), Mark(rawValue: $0.int(1))) }.compactMap { word, mark in mark.map { (word, $0) } })
    }

    // MARK: results and days

    public func add(_ result: TestResult) throws {
        try database.run("INSERT INTO result (test, at, seconds, right, asked, low, high, missed) VALUES (?,?,?,?,?,?,?,?)", .text(result.test), .real(result.date.timeIntervalSince1970),
                         .real(result.seconds), .int(result.right), .int(result.asked), Value(result.low), Value(result.high), .text(result.missed.joined(separator: "\n")))
    }

    /// Every result, newest first.
    public func results() throws -> [TestResult] {
        try database.rows("SELECT id, test, at, seconds, right, asked, low, high, missed FROM result ORDER BY at DESC, id DESC") {
            TestResult(id: $0.int(0), test: $0.text(1), date: Date(timeIntervalSince1970: $0.real(2)), seconds: $0.real(3), right: $0.int(4), asked: $0.int(5),
                       low: $0.optionalReal(6), high: $0.optionalReal(7), missed: $0.text(8).split(separator: "\n").map(String.init))
        }
    }

    public func save(_ note: DayNote) throws {
        try database.run("INSERT OR REPLACE INTO day VALUES (?,?,?,?,?,?)", .real(note.day.timeIntervalSince1970), .real(note.known), .real(note.low), .real(note.high),
                         .int(note.mastered), .int(note.learning))
    }

    public func days() throws -> [DayNote] {
        try database.rows("SELECT day, known, low, high, mastered, learning FROM day ORDER BY day") {
            DayNote(day: Date(timeIntervalSince1970: $0.real(0)), known: $0.real(1), low: $0.real(2), high: $0.real(3), mastered: $0.int(4), learning: $0.int(5))
        }
    }

    // MARK: settings and the open session

    /// Reads a value that was stored under a name. A value that cannot be read counts as missing.
    public func value<T: Decodable>(_ type: T.Type, for key: String) throws -> T? {
        try database.first("SELECT value FROM setting WHERE key = ?", .text(key)) { try? JSONDecoder().decode(type, from: Data($0.text(0).utf8)) } ?? nil
    }

    public func set(_ value: (some Encodable)?, for key: String) throws {
        guard let value else {
            try database.run("DELETE FROM setting WHERE key = ?", .text(key))
            return
        }
        try database.run("INSERT OR REPLACE INTO setting VALUES (?,?)", .text(key), .text(String(decoding: try JSONEncoder().encode(value), as: UTF8.self)))
    }

    /// Everything in `body` is kept, or nothing is.
    public func together(_ body: () throws -> Void) throws { try database.transaction(body) }
}
