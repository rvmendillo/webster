import Foundation

/// The Level test.
///
/// First come pages of words, on which the user taps those they know. Some words are made up, to see how easily "I know it" is said. The
/// words of a page are as hard as the level is likely to be, where an answer says the most. The Short test ends there. The Full test goes on
/// to ask what some of the tapped words mean, the hardest first, because there "I know it" is least sure.
public struct LevelTest: Sendable {
    public enum Length: String, CaseIterable, Identifiable, Sendable {
        case short, full

        public var id: String { rawValue }
        public var title: String { self == .short ? "Short" : "Full" }
        public var summary: String {
            self == .short ? "Tap the words you know. About 2 minutes." : "The same, then \(LevelTest.checks) questions about meaning. About 5 minutes, and a little more exact."
        }
    }

    public struct Entry: Equatable, Sendable {
        public let text: String
        /// Nil for a made-up word.
        public let word: WordID?
    }

    public enum Step: Equatable, Sendable {
        case page([Entry])
        /// Asks for the meaning of a word that was tapped.
        case check(WordID)
    }

    public static let size = 12, madeUp = 2, pages = 8, checks = 20
    /// A right answer by luck: one in four, but most people who do not know choose "I don't know".
    static let luck = 0.3

    public private(set) var model: LevelModel
    /// What is on the screen. Nil when the test is over.
    public private(set) var step: Step?
    public private(set) var pagesDone = 0, checksDone = 0, checksPassed = 0
    public private(set) var madeUpClaimed = 0, madeUpAsked = 0
    /// Words whose meaning is still to be asked.
    public private(set) var waiting: [WordID] = []
    private var claimed: [WordID] = []
    private let length: Length
    private let picker: WordPicker
    private let canCheck: @Sendable (WordID) -> Bool
    private var madeUpWords: [String]
    private var seen: Set<WordID>
    private var random: SeededGenerator

    /// `excluding`: words that were taught or asked before. `canCheck`: whether a question about the meaning can be made.
    public init(model: LevelModel, picker: WordPicker, length: Length, excluding: Set<WordID> = [], canCheck: @escaping @Sendable (WordID) -> Bool, seed: UInt64) {
        (self.model, self.picker, self.length, self.canCheck, seen) = (model, picker, length, canCheck, excluding)
        random = SeededGenerator(seed: seed)
        madeUpWords = picker.lexicon.madeUpWords().shuffled(using: &random)
        step = nextPage()
    }

    /// Answers a page. `known`: the places of the words that were tapped.
    public mutating func answer(known: Set<Int>) {
        guard case .page(let entries) = step else { return }
        for (place, entry) in entries.enumerated() {
            let isKnown = known.contains(place)
            if let id = entry.word {
                model.add(.claim(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), known: isKnown))
                if isKnown { claimed.append(id) }
            } else {
                model.add(.madeUp(claimed: isKnown))
                madeUpAsked += 1
                madeUpClaimed += isKnown ? 1 : 0
            }
        }
        pagesDone += 1
        step = nextPage()
        if step == nil, length == .full { askMeanings() }
    }

    /// Goes on with questions about meaning. After a Short test, this makes it a Full one.
    public mutating func askMeanings() {
        guard step == nil, checksDone == 0 else { return }
        waiting = Array(claimed.sorted { (picker.lexicon.difficulty($0), $0) > (picker.lexicon.difficulty($1), $1) }.lazy.filter(canCheck).prefix(Self.checks))
        step = waiting.first.map(Step.check)
    }

    /// Answers a question about meaning.
    public mutating func answer(right: Bool) {
        guard case .check(let id) = step else { return }
        model.add(.question(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), right: right, luck: Self.luck, claimed: true))
        checksDone += 1
        checksPassed += right ? 1 : 0
        waiting.removeFirst()
        step = waiting.first.map(Step.check)
    }

    private mutating func nextPage() -> Step? {
        guard pagesDone < Self.pages else { return nil }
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
