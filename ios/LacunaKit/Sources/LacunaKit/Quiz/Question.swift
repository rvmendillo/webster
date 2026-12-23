import Foundation

/// One question, ready to show and to mark.
public struct Question: Equatable, Sendable {
    public let kind: Kind
    /// The word it is about.
    public let word: WordID
    public let body: Body

    public enum Body: Equatable, Sendable {
        case choice(Choice)
        case typed(Typed)
        case passage(PassageTask)
    }

    /// Pick one option.
    public struct Choice: Equatable, Sendable {
        public let prompt: Prompt
        public let options: [Option]
        public let answer: Int
    }

    public enum Prompt: Equatable, Sendable {
        /// The word, with its part of speech.
        case word(String, PartOfSpeech)
        case definition(String, PartOfSpeech)
        /// A sentence. With a gap in the place of the word, or with the word marked.
        case sentence(before: String, word: String?, after: String, credit: String)
        /// The options say it all.
        case none
        /// A piece of a word, and the word it stands in.
        case part(String, in: String, language: String)
    }

    public struct Option: Equatable, Sendable {
        public let text: String
        /// Where the option comes from, shown after the answer: the word behind a definition, or the definition behind a word.
        public let note: String?
        /// The place of the word in a sentence, to mark it.
        public let marked: Range<Int>?

        init(_ text: String, note: String? = nil, marked: Range<Int>? = nil) {
            (self.text, self.note, self.marked) = (text, note, marked)
        }
    }

    /// Write the word.
    public struct Typed: Equatable, Sendable {
        public let definition: String
        public let part: PartOfSpeech
        /// The word to speak, for Dictation. Recall shows the first letter and the length instead.
        public let spoken: String?
        public let firstLetter: String
        public let length: Int
        /// Every spelling that is right.
        public let accepted: [String]
        /// Words that also fit the definition. They are not wrong, but not the word that is asked.
        public let alsoFit: [String]
        public let note: String
    }

    /// Put words from a list into the gaps of a passage.
    public struct PassageTask: Equatable, Sendable {
        public enum Piece: Equatable, Sendable { case text(String), gap(Int) }
        public let pieces: [Piece]
        /// The words in the gaps, as they are spelled there.
        public let answers: [String]
        public let words: [WordID]
        /// The answers and two extra words, in alphabetical order.
        public let bank: [String]
        public let credit: String
    }
}

/// What the app says about a typed answer.
public enum TypedMark: Equatable, Sendable {
    case right
    /// One letter is wrong, missing, extra or swapped. One more try.
    case almost
    /// A word with the same meaning. One more try.
    case otherWord
    case wrong
}

extension Question.Typed {
    public func mark(_ typed: String) -> TypedMark {
        let given = Self.plain(typed)
        guard !given.isEmpty else { return .wrong }
        if accepted.contains(where: { Self.plain($0) == given }) { return .right }
        if alsoFit.contains(where: { Self.plain($0) == given }) { return .otherWord }
        return accepted.contains { let word = Self.plain($0); return word.count >= 5 && Self.isOneSlipApart(Array(given), Array(word)) } ? .almost : .wrong
    }

    /// Capitals, accents, spaces, hyphens and apostrophes do not matter.
    static func plain(_ text: String) -> String {
        String(text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US")).lowercased().filter { $0.isLetter })
    }

    /// One letter changed, added or left out, or two neighbours swapped.
    static func isOneSlipApart(_ a: [Character], _ b: [Character]) -> Bool {
        guard a != b, abs(a.count - b.count) <= 1 else { return false }
        let same = zip(a, b).prefix { $0 == $1 }.count
        let (restA, restB) = (a.dropFirst(same), b.dropFirst(same))
        if a.count == b.count {
            if restA.dropFirst().elementsEqual(restB.dropFirst()) { return true }
            let (x, y) = (Array(restA.prefix(2)), Array(restB.prefix(2)))
            return x.count == 2 && x[0] == y[1] && x[1] == y[0] && restA.dropFirst(2).elementsEqual(restB.dropFirst(2))
        }
        return a.count > b.count ? restA.dropFirst().elementsEqual(restB) : restB.dropFirst().elementsEqual(restA)
    }
}
