import Foundation

/// The number of a word in this version of the word database: 1 is the most useful word to know.
public typealias WordID = Int

/// The three sets of words.
public enum Tier: Int, CaseIterable, Codable, Sendable {
    case core, more, old
}

public enum PartOfSpeech: Int, CaseIterable, Sendable {
    case noun, verb, adjective, adverb, pronoun, preposition, conjunction, interjection, determiner, number, article, particle, contraction, prefix, suffix, name

    public var label: String { String(describing: self) }
}

/// How a spelling in a sentence is formed from its word.
public enum FormKind: Int, CaseIterable, Sendable {
    case variant, plural, past, participle, ing, present, comparative, superlative

    public var label: String {
        switch self {
        case .variant: "also spelled"
        case .plural: "plural"
        case .past: "past"
        case .participle: "past participle"
        case .ing: "-ing form"
        case .present: "he, she, it"
        case .comparative: "comparative"
        case .superlative: "superlative"
        }
    }
}

/// Who wrote a meaning or a sentence.
public enum Origin: Int, CaseIterable, Sendable {
    case wordNet, wiktionary, webster1913, book

    public var label: String {
        switch self {
        case .wordNet: "Open English WordNet"
        case .wiktionary: "Wiktionary"
        case .webster1913: "Webster's 1913"
        case .book: "Project Gutenberg"
        }
    }
}

/// The word lists and dictionaries a word was found in.
public struct Sources: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let names = ["Open English WordNet", "ENABLE", "12Dicts", "YAWL", "Wiktionary", "Webster's 1913"]
    public var names: [String] { Self.names.enumerated().filter { rawValue & (1 << $0.offset) != 0 }.map(\.element) }
}

public struct Word: Equatable, Sendable, Identifiable {
    public let id: WordID
    public let text: String
    public let tier: Tier
    public let head: WordID
    /// 3 means once per million words of text, 6 once per thousand, 0 too rare to count.
    public let frequency: Double
    /// 0: half of adults know it. +1 is harder, −1 easier (natural logarithm of the odds).
    public let difficulty: Double
    public let field: Int
    public let isOffensive: Bool
    public let isOldFashioned: Bool
    /// The subject was given by a dictionary, not guessed from the meaning.
    public let hasKnownField: Bool
    public let sources: Sources
    public let pronunciation: String?
    public let origin: String?
    /// The meaning that tests ask for.
    public let testedSense: Int?

    public var isHead: Bool { id == head }
}

/// How the definition of a word gives the word away, and what a test does about it.
public enum Giveaway: Int, Sendable {
    case none
    /// The wrong options are spelled with the same piece, so it helps nobody: "waterfall", "watermill".
    case shared
    /// The piece is hidden, and the wrong options are words whose definitions need the same.
    case masked
}

public struct Sense: Equatable, Sendable, Identifiable {
    public let id: Int
    public let part: PartOfSpeech
    public let definition: String
    /// The part of a long definition that a test shows.
    public let brief: String
    public let labels: [String]
    public let origin: Origin
    /// Near-identical meanings share a cluster.
    public let cluster: Int
}

public struct Example: Equatable, Sendable, Identifiable {
    public let id: Int
    public let word: WordID
    /// The meaning it shows, when a dictionary says so.
    public let sense: Int?
    public let text: String
    /// Where the word stands in the text.
    public let range: Range<Int>
    public let form: FormKind?
    public let origin: Origin
    public let credit: String?
    /// How well the sentence points at the meaning, 0 to 1.
    public let fit: Double
    /// Words that do not fit into the gap.
    public let wrong: [WordID]

    public var spelled: String { text.slice(range) }
    public var before: String { text.slice(0..<range.lowerBound) }
    public var after: String { text.slice(range.upperBound..<text.unicodeScalars.count) }
}

public struct Link: Equatable, Sendable {
    public enum Kind: Int, Sendable { case synonym, antonym }
    public let sense: Int
    public let kind: Kind
    public let other: WordID
}

public struct WordForm: Equatable, Sendable {
    public let text: String
    public let kind: FormKind
}

/// A prefix, a root or a suffix.
public struct WordPart: Equatable, Sendable, Identifiable {
    public let id: Int
    public let part: String
    public let kind: String
    public let language: String
    public let meaning: String

    /// Without the hint that tells two equal parts apart: "dom- (house)".
    public var spelling: String { part.replacing(/\s\([^)]*\)/, with: "") }
}

public struct Passage: Equatable, Sendable, Identifiable {
    public struct Gap: Equatable, Sendable {
        public let range: Range<Int>
        public let word: WordID
        public let form: FormKind?
    }
    public let id: Int
    public let text: String
    public let credit: String
    public let difficulty: Double
    public let gaps: [Gap]
}

/// A level of the Common European Framework of Reference for Languages.
public enum CEFR: Int, CaseIterable, Comparable, Identifiable, Sendable {
    case a1 = 1, a2, b1, b2, c1, c2

    public var id: Int { rawValue }
    public var label: String { String(describing: self).uppercased() }
    public static func < (a: CEFR, b: CEFR) -> Bool { a.rawValue < b.rawValue }
}

/// What an exam or a school system expects, or how many words native speakers know.
public struct Exam: Equatable, Sendable, Identifiable {
    public enum Measure: Equatable, Sendable {
        /// The size of the vocabulary that the syllabus names.
        case words(Int)
        /// The level it is officially linked to.
        case level(CEFR)
        /// Words of the Core set that the lowest 5%, the middle and the highest 5% know.
        case natives(low: Int, middle: Int, high: Int)
    }
    public let id: Int
    public let country: String
    public let name: String
    public let measure: Measure
    public let note: String
    /// Where the number was published.
    public let source: String
}

public struct Source: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let licence: String
    public let home: String
    public let credit: String
    public let gives: String
}

extension String {
    /// The database counts characters as Unicode scalars, as Python does.
    public func slice(_ range: Range<Int>) -> String {
        let scalars = unicodeScalars
        let start = scalars.index(scalars.startIndex, offsetBy: range.lowerBound, limitedBy: scalars.endIndex) ?? scalars.endIndex
        let end = scalars.index(start, offsetBy: range.count, limitedBy: scalars.endIndex) ?? scalars.endIndex
        return String(scalars[start..<end])
    }
}
