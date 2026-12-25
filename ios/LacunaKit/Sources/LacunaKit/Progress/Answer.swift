import Foundation

/// One answer. Answers are kept for ever and never changed: everything else is worked out from them.
public struct Answer: Equatable, Sendable {
    /// Where the question was asked.
    public enum Place: Int, Codable, Sendable {
        case levelTest = 1, quickSort, audit, fieldTest, practice
        /// In a study session: a word before its lesson, a word shown again after a mistake, a word that was due, a word assumed known.
        case check = 11, retest, review, assumedCheck
    }

    /// The word by its spelling, so that a new word database does not break saved progress.
    public let word: String
    public let kind: Kind
    public let isRight: Bool
    /// Right, but only at the second try or after a long time.
    public let wasHard: Bool
    public let seconds: Double
    public let date: Date
    public let place: Place

    public init(word: String, kind: Kind, isRight: Bool, wasHard: Bool = false, seconds: Double = 0, date: Date, place: Place) {
        self.word = word
        self.kind = kind
        self.isRight = isRight
        self.wasHard = wasHard
        self.seconds = seconds
        self.date = date
        self.place = place
    }

    var grade: Grade { !isRight ? .again : wasHard ? .hard : .good }
}

/// What the user decided about a word.
public enum Mark: Int, Codable, Sendable {
    case skipped = 1
}

/// The schedule of a word that was taught.
public struct Card: Equatable, Sendable {
    public let word: String
    public var memory: Memory
    /// Days are counted from midnight to midnight where the user is.
    public var last: Date
    public var due: Date
    public let taught: Date
}

/// The result of one test.
public struct TestResult: Equatable, Sendable, Identifiable {
    public var id: Int
    public let test: String
    public let date: Date
    public let seconds: Double
    public let right: Int
    public let asked: Int
    /// The share known and its range, for tests that estimate one.
    public let low: Double?
    public let high: Double?
    public let missed: [String]

    public init(id: Int = 0, test: String, date: Date, seconds: Double, right: Int, asked: Int, low: Double? = nil, high: Double? = nil, missed: [String] = []) {
        (self.id, self.test, self.date, self.seconds, self.right, self.asked, self.low, self.high, self.missed) = (id, test, date, seconds, right, asked, low, high, missed)
    }
}

/// The level and the counts at the end of one day, for the chart of progress.
public struct DayNote: Equatable, Sendable, Identifiable {
    /// Midnight, where the user is.
    public let day: Date
    public let known: Double
    public let low: Double
    public let high: Double
    public let mastered: Int
    public let learning: Int
    public var id: Date { day }

    public init(day: Date, known: Double, low: Double, high: Double, mastered: Int, learning: Int) {
        (self.day, self.known, self.low, self.high, self.mastered, self.learning) = (day, known, low, high, mastered, learning)
    }
}
