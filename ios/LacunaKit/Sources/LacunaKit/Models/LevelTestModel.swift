import Foundation
import Observation

/// The Level test on the screen.
@Observable @MainActor
public final class LevelTestModel {
    public enum Screen {
        /// The choice between the Short and the Full test.
        case setup
        case preparing
        /// "Tap the words you know." Some are made up.
        case page([String])
        case check(QuestionModel)
        case result(LevelResult)
    }

    public var length = LevelTest.Length.short
    public private(set) var screen = Screen.setup
    /// The places of the words that were tapped on this page.
    public private(set) var tapped: Set<Int> = []
    @ObservationIgnored private let app: AppModel
    private var test: LevelTest?
    @ObservationIgnored private var shown = Date.distantPast
    @ObservationIgnored private var before: Funnel?

    public init(app: AppModel) { self.app = app }

    /// "Page 3 of 8".
    public var place: String {
        guard let test else { return "" }
        if case .check = test.step { return "Question \(test.checksDone + 1) of \(test.checksDone + test.waiting.count)" }
        return "Page \(min(LevelTest.pages, test.pagesDone + 1)) of \(LevelTest.pages)"
    }

    /// The share of the pages, or of the questions about meaning, that is done.
    public var progress: Double {
        guard let test else { return 0 }
        if case .check = test.step { return Double(test.checksDone) / Double(test.checksDone + test.waiting.count) }
        return Double(test.pagesDone) / Double(LevelTest.pages)
    }

    /// A Short test can go on with questions about meaning.
    public var canGoOn: Bool { test.map { $0.step == nil && $0.checksDone == 0 } ?? false }

    /// Starts from what is known already, so a second test makes the first one sharper.
    public func start() async {
        screen = .preparing
        let (learner, maker, seed, length) = (app.learner, app.maker, app.services.seed(), length)
        (test, before) = await Task.detached {
            let canCheck: @Sendable (WordID) -> Bool = { id in
                var random = SeededGenerator(seed: UInt64(id))
                return maker.make(.meaning, for: id, &random) != nil
            }
            let known = Set(learner.records.keys).union(learner.cards.keys)
            return (LevelTest(model: learner.model, picker: WordPicker(learner.lexicon), length: length, excluding: known, canCheck: canCheck, seed: seed), learner.funnel())
        }.value
        await show()
    }

    /// Marks a word as known, or takes the mark back.
    public func tap(_ place: Int) {
        guard case .page(let words) = screen, words.indices.contains(place) else { return }
        if tapped.remove(place) == nil { tapped.insert(place) }
    }

    /// The page is done: the words that were not tapped are not known.
    public func finishPage() async {
        guard case .page(let entries) = test?.step else { return }
        let seconds = max(0, app.now.timeIntervalSince(shown)) / Double(entries.count), known = tapped
        app.add(entries.enumerated().map { place, entry in
            let isKnown = known.contains(place)
            // about a made-up word, "I don't know it" is the right answer
            return Answer(word: entry.text, kind: entry.word == nil ? .madeUp : .claim, isRight: entry.word == nil ? !isKnown : isKnown, seconds: seconds, date: app.now, place: .levelTest)
        })
        test?.answer(known: known)
        await show()
    }

    /// Goes on after a question about meaning.
    public func next() async { await show() }

    /// Makes a Short test more exact with questions about the words that were tapped.
    public func goOn() async {
        length = .full
        test?.askMeanings()
        await show()
    }

    private func show() async {
        (shown, tapped) = (app.now, [])
        switch test?.step {
        case .page(let entries): screen = .page(entries.map(\.text))
        case .check(let id):
            var random = SeededGenerator(seed: UInt64(id))
            guard let question = app.maker.make(.meaning, for: id, &random) else { return await finish() }
            screen = .check(QuestionModel(question, now: app.services.now) { [weak self] outcomes in
                guard let self, let outcome = outcomes.first else { return }
                app.add(Answer(word: app.lexicon.text(id), kind: .meaning, isRight: outcome.isRight, wasHard: outcome.wasHard, seconds: outcome.seconds, date: app.now, place: .levelTest))
                test?.answer(right: outcome.isRight)
            })
        case nil: await finish()
        }
    }

    private func finish() async {
        guard let test, let before else { return }
        screen = .preparing
        let learner = app.learner, level = learner.level, total = Double(max(1, level.total))
        let (after, comparison) = await Task.detached { (learner.funnel(), Comparison(level, lexicon: learner.lexicon)) }.value
        app.add(TestResult(test: Test.level.rawValue, date: app.now, seconds: 0, right: about(level.known), asked: level.total, low: level.low / total, high: level.high / total))
        screen = .result(LevelResult(level: level, comparison: comparison, before: before, after: after, madeUpClaimed: test.madeUpClaimed, madeUpAsked: test.madeUpAsked,
                                     checksPassed: test.checksPassed, checksAsked: test.checksDone))
    }
}

/// What the Level test found.
public struct LevelResult: Sendable {
    public let level: Level
    public let comparison: Comparison
    /// The list before and after the test.
    public let before: Funnel, after: Funnel
    public let madeUpClaimed: Int, madeUpAsked: Int, checksPassed: Int, checksAsked: Int

    public var headline: String { "You know about \(number(about(level.known))) of \(number(level.total)) word families." }
    public var range: String { "Nine times out of ten the true number is between \(number(about(level.low))) and \(number(about(level.high)))." }

    /// How far the user's own word can be trusted.
    public var honesty: String {
        let checks = checksAsked == 0 ? "" : " You knew the meaning of \(checksPassed) of the \(checksAsked) words that were asked."
        if madeUpClaimed == 0 { return "You tapped none of the \(madeUpAsked) made-up words." + checks }
        return "You tapped \(madeUpClaimed) of the \(madeUpAsked) made-up words. So Lacuna counts “I know it” for less, and checks more words before it takes them off your list." + checks
    }

    public var gaps: String {
        let gone = before.left - after.left
        return "\(number(after.left)) are left to check or learn" + (gone > 0 ? ", \(number(gone)) fewer than before." : ".")
    }
}

extension Comparison {
    /// "Your vocabulary has the size that learners at level C2 have."
    public var headline: String { "Your vocabulary has the size that learners at level \(level.label) have: about \(number(about(common))) of the \(number(Self.commonest)) most common words." }

    /// What no list of words can tell.
    public static let limits = "This compares the size of a vocabulary only. The exams also test reading, listening, writing and speaking."
}

extension Comparison.Row {
    /// "98% of the 3,000 most common words", or the level.
    public var wording: String {
        switch exam.measure {
        case .words(let size): "You know \(percent(share ?? 0)) of the \(number(size)) most common words."
        case .level(let level): "Level \(level.label)."
        case .natives: ""
        }
    }
}

extension Comparison.Natives {
    /// "You know more words than about 63 of 100 (55 to 70)."
    public var wording: String { "You know more words than about \(below) of 100" + (low < high ? " (\(low) to \(high))." : ".") }
}
