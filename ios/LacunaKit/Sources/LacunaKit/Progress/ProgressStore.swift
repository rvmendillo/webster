import Foundation

/// The user's progress, in one small SQLite file.
public final class ProgressStore: Sendable {
    /// Marks the file as Lacuna's: "LCNA".
    static let application = 0x4C43_4E41
    static let version = 2

    static let schema = """
    CREATE TABLE answer (id INTEGER PRIMARY KEY, word TEXT NOT NULL, kind INTEGER NOT NULL, right INTEGER NOT NULL, hard INTEGER NOT NULL,
      seconds REAL NOT NULL, at REAL NOT NULL, place INTEGER NOT NULL);
    CREATE INDEX answer_word ON answer (word);
    CREATE TABLE card (word TEXT PRIMARY KEY, stability REAL NOT NULL, difficulty REAL NOT NULL, last REAL NOT NULL, due REAL NOT NULL, taught REAL NOT NULL) WITHOUT ROWID;
    CREATE TABLE mark (word TEXT PRIMARY KEY, mark INTEGER NOT NULL) WITHOUT ROWID;
    CREATE TABLE result (id INTEGER PRIMARY KEY, test TEXT NOT NULL, at REAL NOT NULL, seconds REAL NOT NULL, right INTEGER NOT NULL, asked INTEGER NOT NULL,
      low REAL, high REAL, missed TEXT NOT NULL);
    CREATE TABLE day (day REAL PRIMARY KEY, known REAL NOT NULL, low REAL NOT NULL, high REAL NOT NULL, mastered INTEGER NOT NULL, learning INTEGER NOT NULL,
      scale INTEGER NOT NULL DEFAULT 1) WITHOUT ROWID;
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
        if version == 1 {
            // The level counted the Core set only. Those days stay in the file, but they cannot stand in one chart with days that count every word.
            try database.transaction {
                try database.execute("ALTER TABLE day ADD COLUMN scale INTEGER NOT NULL DEFAULT 1; PRAGMA user_version = 2")
                // the sets that were chosen by default did not hold every word
                if var settings = try value(Settings.self, for: "settings"), settings.tiers == [.core, .more] {
                    settings.tiers = Set(Tier.allCases)
                    try set(settings, for: "settings")
                }
            }
        }
    }

    /// Throws unless this is a whole file of ours that this version of the app can read.
    static func check(_ database: Database) throws {
        guard try database.first("PRAGMA application_id", read: { $0.int(0) }) == application else { throw BackupError.notOurs }
        guard try database.first("PRAGMA user_version", read: { $0.int(0) }) ?? 0 <= version else { throw BackupError.tooNew }
        guard try database.first("PRAGMA quick_check", read: { $0.text(0) }) == "ok" else { throw BackupError.damaged }
    }

    public func close() { database.close() }

    // MARK: writing

    /// Writes all of these changes, or, when it throws, none of them.
    public func save(_ changes: [Change]) throws {
        try database.transaction { for change in changes { try write(change) } }
    }

    private func write(_ change: Change) throws {
        switch change {
        case .answer(let a):
            try database.run("INSERT INTO answer (word, kind, right, hard, seconds, at, place) VALUES (?,?,?,?,?,?,?)", .text(a.word), .int(a.kind.rawValue), .int(a.isRight ? 1 : 0),
                             .int(a.wasHard ? 1 : 0), .real(a.seconds), .date(a.date), .int(a.place.rawValue))
        case .takeBack(let a):
            try database.run("DELETE FROM answer WHERE word = ? AND kind = ? AND place = ? AND at = ?", .text(a.word), .int(a.kind.rawValue), .int(a.place.rawValue), .date(a.date))
        case .card(let card):
            try database.run("INSERT OR REPLACE INTO card VALUES (?,?,?,?,?,?)", .text(card.word), .real(card.memory.stability), .real(card.memory.difficulty), .date(card.last), .date(card.due), .date(card.taught))
        case .mark(let word, let mark?):
            try database.run("INSERT OR REPLACE INTO mark VALUES (?,?)", .text(word), .int(mark.rawValue))
        case .mark(let word, nil):
            try database.run("DELETE FROM mark WHERE word = ?", .text(word))
        case .result(let r):
            try database.run("INSERT INTO result (test, at, seconds, right, asked, low, high, missed) VALUES (?,?,?,?,?,?,?,?)", .text(r.test), .date(r.date), .real(r.seconds), .int(r.right),
                             .int(r.asked), Value(r.low), Value(r.high), .text(r.missed.joined(separator: "\n")))
        case .day(let note):
            try database.run("INSERT OR REPLACE INTO day VALUES (?,?,?,?,?,?,2)", .date(note.day), .real(note.known), .real(note.low), .real(note.high), .int(note.mastered), .int(note.learning))
        case .settings(let settings): try set(settings, for: "settings")
        case .session(let session): try set(session, for: "session")
        case .quota(let quota): try set(quota, for: "quota")
        case .choice(let choice): try set(choice, for: "word of the day")
        }
    }

    private func set(_ value: (some Encodable)?, for key: String) throws {
        guard let value else {
            try database.run("DELETE FROM setting WHERE key = ?", .text(key))
            return
        }
        try database.run("INSERT OR REPLACE INTO setting VALUES (?,?)", .text(key), .text(String(decoding: try JSONEncoder().encode(value), as: UTF8.self)))
    }

    // MARK: reading

    /// Everything the learner is made from.
    public func progress() throws -> SavedProgress {
        SavedProgress(answers: try answers(), cards: try cards(), marks: try marks(), settings: try value(Settings.self, for: "settings") ?? Settings(), lastLevelTest: try lastLevelTest())
    }

    /// The last finished Level test. Results of older versions of the app do not say how long the test took, and do not count.
    func lastLevelTest() throws -> SavedProgress.FinishedTest? {
        try database.first("SELECT at - seconds, at, right >= asked FROM result WHERE test = ? AND seconds > 0 ORDER BY at DESC, id DESC", .text(Test.level.rawValue)) { .init(start: $0.date(0), end: $0.date(1), isPerfect: $0.int(2) != 0) }
    }

    public func session() throws -> Session? { try value(Session.self, for: "session") }
    public func quota() throws -> MerriamWebster.Quota { try value(MerriamWebster.Quota.self, for: "quota") ?? .init() }
    func choice() throws -> WordOfTheDay.Choice? { try value(WordOfTheDay.Choice.self, for: "word of the day") }

    /// Every answer, oldest first. Kinds from a later version of the app are left out.
    public func answers() throws -> [Answer] {
        try database.rows("SELECT word, kind, right, hard, seconds, at, place FROM answer ORDER BY at, id") { row in
            guard let kind = Kind(rawValue: row.int(1)), let place = Answer.Place(rawValue: row.int(6)) else { return nil }
            return Answer(word: row.text(0), kind: kind, isRight: row.int(2) != 0, wasHard: row.int(3) != 0, seconds: row.real(4), date: row.date(5), place: place)
        }.compactMap { $0 }
    }

    public func cards() throws -> [Card] {
        try database.rows("SELECT word, stability, difficulty, last, due, taught FROM card") {
            Card(word: $0.text(0), memory: Memory(stability: $0.real(1), difficulty: $0.real(2)), last: $0.date(3), due: $0.date(4), taught: $0.date(5))
        }
    }

    public func marks() throws -> [String: Mark] {
        Dictionary(uniqueKeysWithValues: try database.rows("SELECT word, mark FROM mark") { ($0.text(0), Mark(rawValue: $0.int(1))) }.compactMap { word, mark in mark.map { (word, $0) } })
    }

    /// Every result, newest first.
    public func results() throws -> [TestResult] {
        try database.rows("SELECT id, test, at, seconds, right, asked, low, high, missed FROM result ORDER BY at DESC, id DESC") {
            TestResult(id: $0.int(0), test: $0.text(1), date: $0.date(2), seconds: $0.real(3), right: $0.int(4), asked: $0.int(5),
                       low: $0.optionalReal(6), high: $0.optionalReal(7), missed: $0.text(8).split(separator: "\n").map(String.init))
        }
    }

    public func days() throws -> [DayNote] {
        try database.rows("SELECT day, known, low, high, mastered, learning FROM day WHERE scale = 2 ORDER BY day") {
            DayNote(day: $0.date(0), known: $0.real(1), low: $0.real(2), high: $0.real(3), mastered: $0.int(4), learning: $0.int(5))
        }
    }

    /// Reads a value that was stored under a name. A value that cannot be read counts as missing.
    private func value<T: Decodable>(_ type: T.Type, for key: String) throws -> T? {
        try database.first("SELECT value FROM setting WHERE key = ?", .text(key)) { try? JSONDecoder().decode(type, from: Data($0.text(0).utf8)) } ?? nil
    }
}

extension Value {
    static func date(_ date: Date) -> Value { .real(date.timeIntervalSince1970) }
}

extension Row {
    func date(_ column: Int32) -> Date { Date(timeIntervalSince1970: real(column)) }
}

/// One thing to write to the progress file.
public enum Change: Equatable, Sendable {
    case answer(Answer)
    /// Undo, right after sorting a word by hand. No other answer is ever removed.
    case takeBack(Answer)
    case card(Card)
    case mark(String, Mark?)
    case result(TestResult)
    case day(DayNote)
    case settings(Settings)
    case session(Session?)
    case quota(MerriamWebster.Quota)
    case choice(WordOfTheDay.Choice)
}

/// What the learner is made from when the app opens.
public struct SavedProgress: Sendable {
    public var answers: [Answer]
    public var cards: [Card]
    public var marks: [String: Mark]
    public var settings: Settings
    /// Answers from before the last Level test count less for the level.
    public var lastLevelTest: FinishedTest?

    public struct FinishedTest: Equatable, Sendable {
        public let start: Date, end: Date
        /// It had no mistake.
        public let isPerfect: Bool
    }

    public init(answers: [Answer] = [], cards: [Card] = [], marks: [String: Mark] = [:], settings: Settings = Settings(), lastLevelTest: FinishedTest? = nil) {
        (self.answers, self.cards, self.marks, self.settings, self.lastLevelTest) = (answers, cards, marks, settings, lastLevelTest)
    }
}
