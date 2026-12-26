import Foundation

/// The sixteen tests, and a game.
public enum Test: String, CaseIterable, Identifiable, Sendable {
    case level, quickSort, audit, field
    case meaning, reverse, synonym, opposite, oddOneOut, wordParts, recall, dictation
    case fillTheGap, whichMeaning, rightUse, passage
    case pairs

    public enum Group: String, CaseIterable, Identifiable, Sendable {
        case level, words, context, play

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .level: "My level"
            case .words: "Words"
            case .context: "Context"
            case .play: "Play"
            }
        }

        public var tests: [Test] { Test.allCases.filter { $0.group == self } }
    }

    public var id: String { rawValue }

    /// The kind of question that a test is made of. The Level test, Quick Sort, the Audit and the Field test mix them.
    public var kind: Kind? {
        switch self {
        case .level, .quickSort, .audit, .field, .pairs: nil
        case .meaning: .meaning
        case .reverse: .reverse
        case .synonym: .synonym
        case .opposite: .opposite
        case .oddOneOut: .oddOneOut
        case .wordParts: .wordParts
        case .recall: .recall
        case .dictation: .dictation
        case .fillTheGap: .fillTheGap
        case .whichMeaning: .whichMeaning
        case .rightUse: .rightUse
        case .passage: .passage
        }
    }

    public var group: Group {
        if self == .pairs { return .play }
        guard let kind else { return .level }
        return Kind.context.contains(kind) ? .context : .words
    }

    public var title: String {
        switch self {
        case .level: "Level test"
        case .quickSort: "Quick Sort"
        case .audit: "Dictionary Audit"
        case .field: "Field test"
        case .pairs: "Pairs"
        default: kind?.title ?? ""
        }
    }

    /// What a test measures, in one line.
    public var summary: String {
        switch self {
        case .level: "Real questions that follow your answers, from all the words there are."
        case .quickSort: "Sort words fast: you know it, or you don't."
        case .audit: "50 words drawn at random from the whole dictionary."
        case .field: "20 words of one subject, such as food, law or plants."
        case .pairs: "Match six words with their meanings, against the clock."
        case .meaning: "Choose what a word means."
        case .reverse: "Choose the word for a meaning."
        case .synonym: "Choose the word that means the same."
        case .opposite: "Choose the word that means the opposite."
        case .oddOneOut: "Find the word that does not belong."
        case .wordParts: "Know the prefixes, roots and suffixes that words are built from."
        case .recall: "Read a meaning and write the word."
        case .dictation: "Hear a word and spell it."
        case .fillTheGap: "Choose the word that a sentence needs."
        case .whichMeaning: "Tell which of its meanings a word has in a sentence."
        case .rightUse: "Tell where a word is used right."
        case .passage: "Fill the gaps in a paragraph from a book."
        }
    }

    public var length: String {
        switch self {
        case .level: "2 to 25 minutes"
        case .quickSort: "2 minutes"
        case .audit: "50 questions"
        case .pairs: "About 1 minute"
        case .field: "20 questions"
        case .passage: "1 to 5 passages"
        default: "10 to 30 questions"
        }
    }

    /// How many questions the user can choose from. One number means that there is no choice.
    public var lengths: [Int] {
        switch self {
        case .level: LevelTest.Length.allCases.map(\.most)
        case .quickSort: [50]
        case .audit: [Audit.length]
        case .field: [FieldTest.length]
        case .pairs: [PairsModel.size]
        case .passage: [1, 3, 5]
        default: [10, 20, 30]
        }
    }
}
