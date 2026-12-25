import Foundation

/// The Level test.
///
/// It draws from every word family there is, old and rare ones too. First come pages of words, on which the user taps those they know. Some
/// words are made up, to see how easily "I know it" is said. The Quick test ends after eight pages. The Complete test has two, only to find
/// where to begin, and then asks real questions one at a time: what a word means, which word fits a sentence. After each answer the level is
/// worked out again, and the next word is as hard as the level is likely to be, where an answer says the most. It ends when the level is
/// known well enough.
public struct LevelTest: Sendable {
    public enum Length: String, CaseIterable, Identifiable, Sendable {
        case full, deep, short

        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .full: "Complete"
            case .deep: "Deep"
            case .short: "Quick"
            }
        }
        public var summary: String {
            switch self {
            case .full: "Real questions, one at a time. Each answer decides the next one. About 10 minutes."
            case .deep: "The same with up to \(most) questions, for a narrower range. About 25 minutes."
            case .short: "Only tap the words you know. About 2 minutes."
            }
        }
        public var pages: Int { self == .short ? 8 : 2 }
        /// The test asks at least and at most so many questions, and stops between them when the range is narrow enough.
        public var fewest: Int { self == .deep ? 80 : 40 }
        public var most: Int { self == .deep ? 150 : 70 }
        /// The range to each side at which the questions stop, as a share of the dictionary.
        var goal: Double { self == .deep ? 0.035 : 0.045 }
    }

    public struct Entry: Equatable, Sendable {
        public let text: String
        /// Nil for a made-up word.
        public let word: WordID?
    }

    public enum Step: Equatable, Sendable {
        case page([Entry])
        case question(WordID, Kind)
    }

    public static let size = 12, madeUp = 2
    /// Half of the questions are about the word alone and half about a sentence. A word that cannot be asked one way is asked another way.
    static let mix: [[Kind]] = [[.meaning], [.fillTheGap], [.reverse], [.fillTheGap], [.synonym, .opposite], [.fillTheGap]]
    /// What was known before the questions counts no more than so many answers.
    static let startAnswers = 4.0
    /// How much harder the next word gets after three right answers in a row.
    static let climb = 0.4
    static let kinds: [Kind] = [.meaning, .reverse, .synonym, .opposite, .fillTheGap]

    public private(set) var model: LevelModel
    /// The level after the last answer.
    public private(set) var level: Level
    /// What is on the screen. Nil when the test is over.
    public private(set) var step: Step?
    public private(set) var pagesDone = 0
    public private(set) var madeUpClaimed = 0, madeUpAsked = 0
    /// Right answers and all answers, to words alone and to words in a sentence.
    public private(set) var alone = Learner.Score(), inSentences = Learner.Score()
    public var asked: Int { alone.asked + inSentences.asked }
    public var right: Int { alone.right + inSentences.right }
    public let pages: Int
    public let length: Length
    private var asksQuestions: Bool
    private var hasUntapped = false
    /// Right answers in a row up to now, and the hardest word among them.
    public private(set) var streak = 0
    private var hardest = -Double.infinity
    /// By how many points of 100 the last answer moved the level.
    public private(set) var change = 0.0
    private let picker: WordPicker
    private let kind: @Sendable (WordID, [Kind]) -> Kind?
    private var madeUpWords: [String]
    private var seen: Set<WordID>
    private var random: SeededGenerator

    /// `model`: what is known about the person. It only says where to begin. `excluding`: words that were taught or asked before. `kind`: the first of these kinds in which a word can be asked.
    public init(model: LevelModel, picker: WordPicker, length: Length, excluding: Set<WordID> = [], kind: @escaping @Sendable (WordID, [Kind]) -> Kind?, seed: UInt64) {
        var begin = model
        begin.fade()
        (self.model, self.picker, self.kind, seen) = (begin, picker, kind, excluding)
        (level, self.length, pages, asksQuestions) = (begin.level(), length, length.pages, length != .short)
        random = SeededGenerator(seed: seed)
        madeUpWords = picker.lexicon.madeUpWords().shuffled(using: &random)
        // not with "??": its right side is a closure, and Swift 6.4.3 does not let one change `self` in an init that sets constants
        step = nextPage()
        if step == nil { step = nextQuestion() }
    }

    /// Answers a page. `known`: the places of the words that were tapped.
    public mutating func answer(known: Set<Int>) {
        guard case .page(let entries) = step else { return }
        for (place, entry) in entries.enumerated() {
            let isKnown = known.contains(place)
            if let id = entry.word {
                model.add(.claim(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), known: isKnown))
                if !isKnown { hasUntapped = true }
            } else {
                model.add(.madeUp(claimed: isKnown))
                madeUpAsked += 1
                madeUpClaimed += isKnown ? 1 : 0
            }
        }
        pagesDone += 1
        level = model.level()
        step = nextPage() ?? nextQuestion()
    }

    /// Goes on with questions. After a Quick test, this makes it a Complete one.
    public mutating func goOn() {
        guard step == nil, !asksQuestions else { return }
        asksQuestions = true
        step = nextQuestion()
    }

    /// Answers a question.
    public mutating func answer(right: Bool) {
        guard case .question(let id, let kind) = step else { return }
        model.add(.question(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), right: right, luck: kind.luck, claimed: false))
        (streak, hardest) = right ? (streak + 1, max(hardest, picker.lexicon.difficulty(id))) : (0, -.infinity)
        if kind.skill == .context {
            inSentences.asked += 1
            inSentences.right += right ? 1 : 0
        } else {
            alone.asked += 1
            alone.right += right ? 1 : 0
        }
        let before = level.known
        level = model.level()
        change = asked == 1 ? 0 : 100 * (level.known - before) / Double(max(1, level.total)) // the first one also leaves the pages behind
        step = nextQuestion()
    }

    /// The share of the questions that is done, if all are needed. The test often ends earlier.
    public var progress: Double { Double(asked) / Double(length.most) }

    /// Everything was right: each question up to the hardest words there are, and each real word on the pages was known, but no made-up
    /// one. As far as a test can tell, this person knows every word.
    public var isPerfect: Bool { step == nil && asked >= length.fewest && right == asked && !hasUntapped && madeUpClaimed == 0 }

    private mutating func nextQuestion() -> Step? {
        guard asksQuestions, asked < length.most, asked < length.fewest || level.margin > length.goal else { return nil }
        // the pages, and everything before the test, only say where to begin: the questions make the level
        if asked == 0 { model.fade(to: Self.startAnswers) }
        let first = Self.mix[asked % Self.mix.count], kinds = first + Self.kinds.filter { !first.contains($0) }
        for _ in 0..<50 {
            let seen = seen
            guard let id = picker.word(near: nextDifficulty(), &random, where: { !seen.contains($0) }) else { return nil }
            self.seen.insert(id)
            if let kind = kind(id, kinds) { return .question(id, kind) }
        }
        return nil
    }

    /// As hard as the level is likely to be. After three right answers in a row each next word is harder than all of those, up to the
    /// hardest words there are, so nobody gets everything right without having met them.
    private mutating func nextDifficulty() -> Double {
        let likely = model.likelyAbility(&random)
        return streak < 3 ? likely : max(likely, hardest + Self.climb)
    }

    private mutating func nextPage() -> Step? {
        guard pagesDone < pages else { return nil }
        var entries: [Entry] = []
        for _ in 0..<Self.size - Self.madeUp {
            let seen = seen
            guard let id = picker.word(near: model.likelyAbility(&random), &random, where: { !seen.contains($0) }) else { break }
            self.seen.insert(id)
            entries.append(Entry(text: picker.lexicon.text(id), word: id))
        }
        guard !entries.isEmpty else { return nil }
        entries += (0..<Self.madeUp).compactMap { _ in madeUpWords.popLast().map { Entry(text: $0, word: nil) } }
        return .page(entries.shuffled(using: &random))
    }
}

/// The Field test: 20 words of one subject, each asked by its meaning.
public struct FieldTest: Sendable {
    public static let length = 20

    /// Words from easy to hard around the person's level in this subject.
    public static func words(level: Level, picker: WordPicker, excluding: Set<WordID>, canAsk: (WordID) -> Bool, seed: UInt64) -> [WordID] {
        var random = SeededGenerator(seed: seed), chosen = Set<WordID>(), out: [WordID] = []
        for i in 0..<length {
            let place = (Double(i) + 0.5) / Double(length) * 5 - 2.5 // from 2.5 below the level to 2.5 above
            guard let id = picker.word(near: level.ability + place, &random, where: { !excluding.contains($0) && !chosen.contains($0) && canAsk($0) }) else { break }
            chosen.insert(id)
            out.append(id)
        }
        return out.shuffled(using: &random)
    }
}

/// The Dictionary Audit: 50 words drawn evenly from the whole dictionary.
public struct Audit: Sendable {
    public static let length = 50

    /// A share with the range that holds the truth nine times out of ten.
    public struct Score: Equatable, Sendable {
        public let share: Double, low: Double, high: Double
    }

    /// Wrong answers take away what lucky guesses add: with four options, a third of a point each.
    public static func score(right: Int, wrong: Int, asked: Int, options: Int = 4) -> Score {
        let z = 1.645, n = Double(asked), lost = Double(wrong) / Double(options - 1)
        guard asked > 0 else { return Score(share: 0, low: 0, high: 1) }
        let share = max(0, (Double(right) - lost) / n)
        // Agresti and Coull's interval, wider by what guessing adds
        let size = n + z * z, middle = (max(0, Double(right) - lost) + z * z / 2) / size
        let half = z * ((middle * (1 - middle) + lost / n * Double(options) / Double(options - 1)) / size).squareRoot()
        return Score(share: share, low: max(0, middle - half), high: min(1, middle + half))
    }
}
