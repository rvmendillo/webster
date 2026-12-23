import Foundation

/// The Level test: up to 60 quick questions.
///
/// Most ask "Do you know this word?". Some words are made up, to see how often "I know it" is said too easily. After some
/// of the claims the meaning is asked. Each word is about as hard as the level is likely to be, where an answer says the most.
public struct LevelTest: Sendable {
    public enum Item: Equatable, Sendable {
        case word(WordID)
        case madeUp(String)
        /// Asks for the meaning of the word that was just claimed.
        case check(WordID)
    }

    public static let longest = 60, shortest = 36
    static let fewestMadeUp = 6, mostMadeUp = 12, fewestChecks = 4, mostChecks = 12
    /// The test ends early when the range is this narrow (half its width, as a share of the dictionary).
    static let narrow = 0.032
    /// A right answer by luck: one in four, but most people who do not know choose "I don't know".
    public static let luck = 0.3

    public private(set) var model: LevelModel
    public private(set) var item: Item?
    public private(set) var asked = 0
    public private(set) var madeUpClaimed = 0, madeUpAsked = 0, checksPassed = 0, checksAsked = 0
    private let picker: WordPicker
    private let canCheck: @Sendable (WordID) -> Bool
    private var madeUpWords: [String]
    private var seen: Set<WordID>
    private var random: SeededGenerator

    /// `excluding`: words that were taught or asked before. `canCheck`: whether a question about the meaning can be made.
    public init(model: LevelModel, picker: WordPicker, excluding: Set<WordID> = [], canCheck: @escaping @Sendable (WordID) -> Bool, seed: UInt64) {
        self.model = model
        self.picker = picker
        self.canCheck = canCheck
        seen = excluding
        random = SeededGenerator(seed: seed)
        madeUpWords = picker.lexicon.madeUpWords().shuffled(using: &random)
        item = nextItem()
    }

    public var isOver: Bool { item == nil }

    /// Answers the current item: "I know it", or a right answer to a check. Returns what it says about the level.
    @discardableResult
    public mutating func answer(_ yes: Bool) -> Evidence? {
        guard let item else { return nil }
        asked += 1
        let evidence: Evidence
        var claimed: WordID?
        switch item {
        case .word(let id):
            evidence = .claim(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), known: yes)
            claimed = yes ? id : nil
        case .madeUp:
            evidence = .madeUp(claimed: yes)
            madeUpAsked += 1
            madeUpClaimed += yes ? 1 : 0
        case .check(let id):
            evidence = .question(difficulty: picker.lexicon.difficulty(id), field: picker.lexicon.field(id), right: yes, luck: Self.luck, claimed: true)
            checksAsked += 1
            checksPassed += yes ? 1 : 0
        }
        model.add(evidence)
        self.item = nextItem(after: claimed)
        return evidence
    }

    private mutating func nextItem(after claimed: WordID? = nil) -> Item? {
        guard asked < Self.longest else { return nil }
        let left = Self.longest - asked
        if let claimed, checksAsked < Self.mostChecks, canCheck(claimed) {
            // checks are spread over the test, and more are made when made-up words were claimed
            let wanted = min(1, 0.22 + 0.5 * Double(madeUpClaimed) / Double(max(1, madeUpAsked)))
            if Double.random(in: 0..<1, using: &random) < wanted || left <= Self.fewestChecks - checksAsked { return .check(claimed) }
        }
        let enough = madeUpAsked >= Self.fewestMadeUp && checksAsked >= min(Self.fewestChecks, asked / 10)
        if asked >= Self.shortest, enough, model.level().margin <= Self.narrow { return nil }
        let dueMadeUp = Double(asked) / Double(Self.shortest) * Double(Self.fewestMadeUp) > Double(madeUpAsked) + 0.5
        let doubt = madeUpClaimed > 0 && madeUpAsked < Self.mostMadeUp && Double.random(in: 0..<1, using: &random) < 0.12
        if asked >= 3, dueMadeUp && Double.random(in: 0..<1, using: &random) < 0.5 || doubt, let word = madeUpWords.popLast() { return .madeUp(word) }
        let target = model.likelyAbility(&random)
        let seen = seen
        guard let id = picker.word(near: target, &random, where: { !seen.contains($0) }) else { return nil }
        self.seen.insert(id)
        return .word(id)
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
