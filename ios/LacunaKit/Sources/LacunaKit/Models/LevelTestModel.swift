import Foundation
import Observation

/// The Level test on the screen.
@Observable @MainActor
public final class LevelTestModel {
    public enum Screen {
        case preparing
        /// "Do you know this word?" The word may be made up.
        case claim(String)
        case check(QuestionModel)
        case result(LevelResult)
    }

    public private(set) var screen = Screen.preparing
    public private(set) var asked = 0
    @ObservationIgnored private let app: AppModel
    @ObservationIgnored private var test: LevelTest?
    @ObservationIgnored private var shown = Date.distantPast
    @ObservationIgnored private var before: Funnel?

    public init(app: AppModel) { self.app = app }

    /// The share of the longest test that is done.
    public var progress: Double { Double(asked) / Double(LevelTest.longest) }

    /// Starts from what is known already, so a second test makes the first one sharper.
    public func start() async {
        let (learner, maker, seed) = (app.learner, app.maker, app.services.seed())
        let (test, funnel) = await Task.detached {
            let lexicon = learner.lexicon
            let canCheck: @Sendable (WordID) -> Bool = { id in
                var random = SeededGenerator(seed: seed)
                return maker.make(.meaning, for: id, &random) != nil
            }
            let test = LevelTest(model: learner.model, picker: WordPicker(lexicon), excluding: Set(learner.records.keys).union(learner.cards.keys), canCheck: canCheck, seed: seed)
            return (test, learner.funnel())
        }.value
        (self.test, before) = (test, funnel)
        show()
    }

    /// "I know it" or "I don't know it".
    public func claim(_ known: Bool) {
        guard case .claim(let word) = screen, let item = test?.item else { return }
        let isMadeUp = if case .madeUp = item { true } else { false }
        // about a made-up word, "I don't know it" is the right answer
        let answer = Answer(word: word, kind: isMadeUp ? .madeUp : .claim, isRight: isMadeUp ? !known : known, seconds: max(0, app.now.timeIntervalSince(shown)), date: app.now, place: .levelTest)
        take(known, answer)
        show()
    }

    /// Goes on after a check of the meaning.
    public func next() { show() }

    private func take(_ yes: Bool, _ answer: Answer) {
        test?.answer(yes)
        asked += 1
        app.add(answer)
    }

    private func show() {
        shown = app.now
        switch test?.item {
        case .word(let id): screen = .claim(app.lexicon.text(id))
        case .madeUp(let word): screen = .claim(word)
        case .check(let id):
            var random = SeededGenerator(seed: UInt64(id))
            guard let question = app.maker.make(.meaning, for: id, &random) else { return finish() }
            screen = .check(QuestionModel(question, now: app.services.now) { [weak self] outcomes in
                guard let self, let outcome = outcomes.first else { return }
                take(outcome.isRight, Answer(word: app.lexicon.text(id), kind: .meaning, isRight: outcome.isRight, wasHard: outcome.wasHard, seconds: outcome.seconds, date: app.now, place: .levelTest))
            })
        case nil: finish()
        }
    }

    private func finish() {
        guard let test, let before else { return }
        let level = app.learner.level, after = app.learner.funnel(), total = Double(max(1, level.total))
        app.add(TestResult(test: Test.level.rawValue, date: app.now, seconds: 0, right: about(level.known), asked: level.total, low: level.low / total, high: level.high / total))
        screen = .result(LevelResult(level: level, before: before, after: after, madeUpClaimed: test.madeUpClaimed, madeUpAsked: test.madeUpAsked, checksPassed: test.checksPassed, checksAsked: test.checksAsked))
    }
}

/// What the Level test found.
public struct LevelResult: Sendable {
    public let level: Level
    /// The list before and after the test.
    public let before: Funnel, after: Funnel
    public let madeUpClaimed: Int, madeUpAsked: Int, checksPassed: Int, checksAsked: Int

    public var headline: String { "You know about \(number(about(level.known))) of \(number(level.total)) word families." }
    public var range: String { "Nine times out of ten the true number is between \(number(about(level.low))) and \(number(about(level.high)))." }

    /// How far the user's own word can be trusted.
    public var honesty: String {
        if madeUpClaimed == 0 { return "You claimed none of the \(madeUpAsked) made-up words." }
        return "You said that you know \(madeUpClaimed) of the \(madeUpAsked) made-up words. So Lacuna counts “I know it” for less, and checks more words before it takes them off your list."
    }

    public var gaps: String {
        let gone = before.left - after.left
        return "\(number(after.left)) are left to check or learn" + (gone > 0 ? ", \(number(gone)) fewer than before." : ".")
    }
}
