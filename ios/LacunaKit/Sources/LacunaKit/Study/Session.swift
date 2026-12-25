import Foundation

/// A study session: the steps that are left. It is saved after every step, so it goes on where it stopped.
public struct Session: Codable, Equatable, Sendable {
    /// Words are named by spelling, so that a session survives an update of the word database.
    public enum Step: Codable, Equatable, Sendable {
        /// A word that is due.
        case review(String)
        /// A new word, asked before it is taught.
        case check(String)
        case lesson(String)
        /// A word asked again after its lesson.
        case retest(String)
        /// A word that was taken off the list without proof.
        case assumedCheck(String)

        public var word: String {
            switch self {
            case .review(let w), .check(let w), .lesson(let w), .retest(let w), .assumedCheck(let w): w
            }
        }
    }

    /// How many other steps come before a word is asked again.
    static let distance = 3
    /// After this many mistakes in one session a word waits for another day.
    static let mostMistakes = 3

    public private(set) var steps: [Step]
    public private(set) var done = 0
    public private(set) var right = 0
    public private(set) var wrong = 0
    /// Words found to be known, and words taught, in this session.
    public private(set) var found: [String] = []
    public private(set) var taught: [String] = []
    public let started: Date
    public let seed: UInt64
    /// The user cannot listen now: no Dictation in this session.
    public private(set) var isSilent = false
    private var mistakes: [String: Int] = [:]

    /// `isCertain`: new words that need no check, because the user said or showed that they do not know them.
    public init(plan: Plan, lexicon: Lexicon, isCertain: (WordID) -> Bool, started: Date, seed: UInt64) {
        steps = Self.steps(plan, lexicon, isCertain)
        self.started = started
        self.seed = seed
    }

    private static func steps(_ plan: Plan, _ lexicon: Lexicon, _ isCertain: (WordID) -> Bool) -> [Step] {
        plan.reviews.map { .review(lexicon.text($0)) } + plan.new.map { isCertain($0) ? .lesson(lexicon.text($0)) : .check(lexicon.text($0)) } + plan.checks.map { .assumedCheck(lexicon.text($0)) }
    }

    /// Words that the user chose while this session was open come first, and then the rest goes on. A word that waited in the rest moves.
    public mutating func putFirst(_ plan: Plan, lexicon: Lexicon, isCertain: (WordID) -> Bool) {
        let chosen = Self.steps(plan, lexicon, isCertain), words = Set(chosen.map(\.word))
        steps = chosen + steps.filter { !words.contains($0.word) }
        for word in words { mistakes[word] = nil } // asked for, so it does not wait for another day
    }

    public var current: Step? { steps.first }
    public var isOver: Bool { steps.isEmpty }
    /// From 0 to 1. It never goes back by much: a mistake adds steps at the end, not in the count.
    public var progress: Double { done + steps.count == 0 ? 1 : Double(done) / Double(done + steps.count) }

    /// The lesson on screen was read. The word is asked again a little later.
    public mutating func readLesson() {
        guard case .lesson(let word) = steps.first else { return }
        advance()
        if !taught.contains(word) { taught.append(word) }
        insert(.retest(word), after: Self.distance)
    }

    /// The question on screen was answered. `isProven`: the word needs no more checks.
    public mutating func answer(right isRight: Bool, isProven: Bool) {
        guard let step = steps.first, !step.isLesson else { return }
        let word = step.word
        advance()
        if isRight {
            right += 1
            guard case .check = step else { return }
            if isProven { found.append(word) } else { insert(.check(word), after: Self.distance) }
        } else {
            wrong += 1
            mistakes[word, default: 0] += 1
            if mistakes[word, default: 0] < Self.mostMistakes { steps.insert(.lesson(word), at: 0) }
        }
    }

    /// The user cannot listen now. The word on the screen is asked in another way.
    public mutating func beSilent() { isSilent = true }

    /// Leaves out a word: the user skipped it, or it is not in the word database any more.
    public mutating func drop(_ word: String) { steps.removeAll { $0.word == word } }

    private mutating func advance() {
        steps.removeFirst()
        done += 1
    }

    private mutating func insert(_ step: Step, after others: Int) { steps.insert(step, at: min(others, steps.count)) }
}

extension Session.Step {
    var isLesson: Bool { if case .lesson = self { true } else { false } }

    var place: Answer.Place {
        switch self {
        case .review: .review
        case .check: .check
        case .retest, .lesson: .retest
        case .assumedCheck: .assumedCheck
        }
    }
}

extension Learner {
    /// The skill a question should ask for: the one of the bar that is least proven. `silent`: no Dictation.
    public func neededSkill(_ id: WordID, silent: Bool = false) -> Skill {
        let skills = WordRecord.skills(settings.bar, hasContext: lexicon.hasContext(id)).filter { !silent || $0 != .dictation }
        guard let record = records[id] else { return skills[0] }
        if let missing = skills.first(where: { record.passed[$0] == nil }) { return missing }
        let open = skills.filter { !record.held.contains($0) }
        return (open.isEmpty ? skills : open).min { (record.passed[$0] ?? .distantPast) < (record.passed[$1] ?? .distantPast) } ?? skills[0]
    }

    /// Kinds of question for the next step, the best first: of the needed skill, and not the same as last time.
    public func kinds(for id: WordID, silent: Bool = false, _ random: inout some RandomNumberGenerator) -> [Kind] {
        let record = records[id] ?? WordRecord()
        // the two that work for nearly every word come first; the others bring variety
        var order: [Kind] = switch neededSkill(id, silent: silent) {
        case .meaning: [.meaning, .reverse].shuffled(using: &random)
        case .context: [.fillTheGap, .rightUse, .whichMeaning].shuffled(using: &random)
        case .recall: [.recall]
        case .dictation: [.dictation]
        }
        if order.contains(.meaning), Double.random(in: 0..<1, using: &random) < 0.35 { order.insert(contentsOf: [.synonym, .opposite, .oddOneOut].shuffled(using: &random), at: 0) }
        if order.contains(.meaning) { order += [.synonym, .opposite, .oddOneOut, .fillTheGap, .rightUse, .recall].filter { !order.contains($0) } }
        // a kind that was right already proves nothing new, and the last kind would only test memory of the question
        return order.filter { !record.rightKinds.contains($0) && $0 != record.lastKind } + order.filter { record.rightKinds.contains($0) || $0 == record.lastKind }
    }
}
