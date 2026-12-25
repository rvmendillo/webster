import Foundation
import Observation

/// One question on the screen, from the moment it is asked to the moment it is answered.
@Observable @MainActor
public final class QuestionModel {
    public enum State: Equatable {
        case asking
        /// The answer was nearly right, or a word with the same meaning. One more try.
        case secondTry(String)
        case answered(isRight: Bool)
    }

    /// What was made of the question: one entry, or one for each gap of a passage.
    public struct Outcome: Equatable, Sendable {
        public let word: WordID
        public let isRight: Bool
        public let wasHard: Bool
        public let seconds: Double
    }

    public let question: Question
    public private(set) var state = State.asking
    /// The option that was picked.
    public private(set) var chosen: Int?
    /// What was written so far.
    public var typed = ""
    /// For each gap of a passage, the place in the word list of the word that was put there.
    public private(set) var placed: [Int?]
    /// The gap that the next word goes into.
    public private(set) var gap: Int?
    private let now: () -> Date
    private let finish: ([Outcome]) -> Void
    private var since: Date?
    private var spent = 0.0

    init(_ question: Question, now: @escaping () -> Date, finish: @escaping ([Outcome]) -> Void) {
        self.question = question
        self.now = now
        self.finish = finish
        since = now()
        if case .passage(let task) = question.body {
            placed = Array(repeating: nil, count: task.answers.count)
            gap = 0
        } else {
            placed = []
        }
    }

    public var isAnswered: Bool { if case .answered = state { true } else { false } }

    // MARK: time

    /// The app went to the background: that time does not count.
    public func pause() {
        spent += since.map { max(0, now().timeIntervalSince($0)) } ?? 0
        since = nil
    }

    public func resume() { if since == nil, !isAnswered { since = now() } }

    // MARK: answers

    public func choose(_ option: Int) {
        guard case .choice(let choice) = question.body, !isAnswered, choice.options.indices.contains(option) else { return }
        chosen = option
        end([(question.word, option == choice.answer)])
    }

    /// "I don't know": honest, and better than a guess.
    public func giveUp() {
        guard !isAnswered else { return }
        if case .passage = question.body { check() } else { end([(question.word, false)]) }
    }

    /// Marks what was written.
    public func submit() {
        guard case .typed(let task) = question.body, !isAnswered, !Question.Typed.plain(typed).isEmpty else { return }
        let isSecond = state != .asking
        switch task.mark(typed) {
        case .right: end([(question.word, true)], hard: isSecond)
        case .almost where !isSecond: state = .secondTry("Almost. One letter is not right yet.")
        case .otherWord where !isSecond: state = .secondTry("That fits too, but another word is meant. It starts with “\(task.firstLetter)” and has \(count(task.length, "letter")).")
        default: end([(question.word, false)])
        }
    }

    /// Chooses the gap that the next word goes into, and takes back the word that is in it.
    public func select(gap: Int) {
        guard placed.indices.contains(gap), !isAnswered else { return }
        placed[gap] = nil
        self.gap = gap
    }

    /// Puts a word of the list into the chosen gap. A word that is already used moves.
    public func place(_ word: Int) {
        guard case .passage(let task) = question.body, !isAnswered, task.bank.indices.contains(word), let gap else { return }
        for i in placed.indices where placed[i] == word { placed[i] = nil }
        placed[gap] = word
        self.gap = placed.indices.first { placed[$0] == nil }
    }

    public var isPassageFull: Bool { !placed.isEmpty && placed.allSatisfy { $0 != nil } }

    /// Whether the word in a gap is the right one.
    public func isRight(gap: Int) -> Bool {
        guard case .passage(let task) = question.body, let word = placed[gap] else { return false }
        return task.bank[word] == task.answers[gap]
    }

    /// Marks the passage. An empty gap counts as "I don't know".
    public func check() {
        guard case .passage(let task) = question.body, !isAnswered else { return }
        gap = nil
        end(task.words.indices.map { (task.words[$0], isRight(gap: $0)) })
    }

    private func end(_ results: [(word: WordID, isRight: Bool)], hard: Bool = false) {
        pause()
        let isSlow = spent > question.kind.slowAfter, each = spent / Double(results.count)
        state = .answered(isRight: results.allSatisfy(\.isRight))
        finish(results.map { Outcome(word: $0.word, isRight: $0.isRight, wasHard: $0.isRight && (hard || isSlow), seconds: each) })
    }

    // MARK: words on the screen

    /// The line above the answer: "Right", or what would have been right.
    public var verdict: String {
        guard case .answered(let isRight) = state else { return "" }
        if case .passage(let task) = question.body {
            let right = placed.indices.count { self.isRight(gap: $0) }
            return right == task.answers.count ? "All \(right) right" : "\(right) of \(task.answers.count) right"
        }
        if isRight { return "Right" }
        guard case .typed(let task) = question.body else { return chosen == nil ? "Now you know" : "Not this one" }
        return "It is “\(task.accepted[0])”"
    }
}
