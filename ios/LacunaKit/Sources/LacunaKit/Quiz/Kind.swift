import Foundation

/// The kinds of question. The numbers are stored with every answer, so they never change.
public enum Kind: Int, CaseIterable, Codable, Sendable {
    case meaning = 1, reverse, synonym, opposite, oddOneOut, wordParts, recall, dictation
    case fillTheGap = 11, whichMeaning, rightUse, passage
    /// "Do you know this word?", and the same about a made-up word.
    case claim = 21, madeUp

    public static let words: [Kind] = [.meaning, .reverse, .synonym, .opposite, .oddOneOut, .wordParts, .recall, .dictation]
    public static let context: [Kind] = [.fillTheGap, .whichMeaning, .rightUse, .passage]

    public var title: String {
        switch self {
        case .meaning: "Meaning"
        case .reverse: "Reverse"
        case .synonym: "Synonym"
        case .opposite: "Opposite"
        case .oddOneOut: "Odd one out"
        case .wordParts: "Word parts"
        case .recall: "Recall"
        case .dictation: "Dictation"
        case .fillTheGap: "Fill the gap"
        case .whichMeaning: "Which meaning"
        case .rightUse: "Right use"
        case .passage: "Passage"
        case .claim: "Know it?"
        case .madeUp: "Made-up word"
        }
    }

    /// What a right answer shows.
    public var skill: Skill? {
        switch self {
        case .meaning, .reverse, .synonym, .opposite, .oddOneOut: .meaning
        case .fillTheGap, .whichMeaning, .rightUse, .passage: .context
        case .recall: .recall
        case .dictation: .dictation
        case .wordParts, .claim, .madeUp: nil // knowing a part, or saying so, is not knowing the word
        }
    }

    /// Whether the first answer to such a question says if the word is known. The other kinds ask for more than its meaning.
    var showsLevel: Bool { skill == .meaning || self == .fillTheGap }

    public var isTyped: Bool { self == .recall || self == .dictation }

    /// The chance to be right without knowing the word. Most people who do not know say so.
    var luck: Double {
        switch self {
        case .recall, .dictation: 0.05
        case .whichMeaning: 0.35
        default: 0.3
        }
    }

    /// A right answer that took longer than this is counted as hard.
    var slowAfter: Double {
        switch self {
        case .reverse, .synonym, .opposite, .oddOneOut, .wordParts, .claim, .madeUp: 20
        case .meaning, .fillTheGap: 30
        case .recall, .dictation, .whichMeaning: 40
        case .rightUse: 50
        case .passage: 240
        }
    }
}

public enum Skill: Int, CaseIterable, Codable, Sendable {
    case meaning, context, recall, dictation

    public var title: String {
        switch self {
        case .meaning: "Meaning"
        case .context: "Context"
        case .recall: "Recall"
        case .dictation: "Dictation"
        }
    }

    public var kinds: [Kind] { Kind.allCases.filter { $0.skill == self } }
}

/// What it takes to call a word mastered.
public enum Bar: Int, CaseIterable, Codable, Sendable {
    case meaning, context, everything

    public var title: String {
        switch self {
        case .meaning: "Meaning"
        case .context: "Meaning + context"
        case .everything: "Everything"
        }
    }

    public var explanation: String {
        switch self {
        case .meaning: "You recognise what the word means."
        case .context: "You also know how it is used in a sentence."
        case .everything: "You can also write it from its meaning and from its sound."
        }
    }

    public var skills: [Skill] {
        switch self {
        case .meaning: [.meaning]
        case .context: [.meaning, .context]
        case .everything: [.meaning, .context, .recall, .dictation]
        }
    }
}
