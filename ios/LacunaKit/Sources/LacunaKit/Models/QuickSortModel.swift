import Foundation
import Observation

/// Quick Sort: one word after another, with a tap for each.
@Observable @MainActor
public final class QuickSortModel {
    nonisolated public static let length = 50
    /// One in so many words is made up.
    nonisolated static let madeUpEvery = 12

    public enum Screen: Equatable {
        case preparing
        case word(String)
        case result(Outcome)
    }

    public struct Outcome: Equatable, Sendable {
        public let known: Int, unknown: Int
        public let madeUpClaimed: Int, madeUpAsked: Int
        /// Words the user does not know: gaps.
        public let gaps: [WordID]
    }

    public private(set) var screen = Screen.preparing
    public private(set) var done = 0
    public private(set) var count = 0
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var words: [(text: String, isReal: Bool)] = []
    @ObservationIgnored private var sorted: [(answer: Answer, before: Learner)] = []
    @ObservationIgnored private var shown = Date.distantPast

    public init(app: AppModel) { self.app = app }

    public var canUndo: Bool { done > 0 }

    /// Takes the most common words that nothing is known about, and hides some made-up ones among them.
    public func start() async {
        let (learner, seed) = (app.learner, app.services.seed())
        words = await Task.detached {
            var random = SeededGenerator(seed: seed)
            let lexicon = learner.lexicon
            var words = learner.unsorted(limit: Self.length).map { (text: lexicon.text($0), isReal: true) }
            for word in lexicon.madeUpWords().shuffled(using: &random).prefix(words.count / Self.madeUpEvery) {
                words.insert((word, false), at: Int.random(in: 1...words.count, using: &random))
            }
            return words
        }.value
        count = words.count
        show()
    }

    public func sort(known: Bool) {
        guard done < words.count else { return }
        let (word, isReal) = words[done]
        let answer = Answer(word: word, kind: isReal ? .claim : .madeUp, isRight: isReal ? known : !known, seconds: max(0, app.now.timeIntervalSince(shown)), date: app.now, place: .quickSort)
        sorted.append((answer, app.learner))
        app.add(answer)
        done += 1
        show()
    }

    /// Brings the last word back.
    public func undo() {
        guard let last = sorted.popLast() else { return }
        app.undo(last.answer, to: last.before)
        done -= 1
        show()
    }

    /// Ends before all words were sorted.
    public func stop() {
        let real = sorted.map(\.answer).filter { $0.kind == .claim }, madeUp = sorted.map(\.answer).filter { $0.kind == .madeUp }
        let known = real.count { $0.isRight }
        if !sorted.isEmpty {
            app.add(TestResult(test: Test.quickSort.rawValue, date: app.now, seconds: sorted.reduce(0) { $0 + $1.answer.seconds }, right: known, asked: real.count))
        }
        screen = .result(Outcome(known: known, unknown: real.count - known, madeUpClaimed: madeUp.count { !$0.isRight }, madeUpAsked: madeUp.count,
                                 gaps: real.filter { !$0.isRight }.compactMap { app.lexicon.number(of: $0.word) }))
    }

    private func show() {
        shown = app.now
        if done < words.count { screen = .word(words[done].text) } else { stop() }
    }
}
