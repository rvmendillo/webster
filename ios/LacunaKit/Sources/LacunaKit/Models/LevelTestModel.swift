import Foundation
import Observation

/// The Level test on the screen.
@Observable @MainActor
public final class LevelTestModel {
    public enum Screen {
        /// The choice between the lengths.
        case setup
        case preparing
        /// "Tap the words you know." Some are made up.
        case page([String])
        /// "Tap the words you don't know." One of them is made up.
        case sentences([LevelTest.Sentence])
        case question(QuestionModel)
        case result(LevelResult)
    }

    public var length = LevelTest.Length.full
    public private(set) var screen = Screen.setup
    /// The places of the words that were tapped on this page.
    public private(set) var tapped: Set<Int> = []
    @ObservationIgnored private let app: AppModel
    private var test: LevelTest?
    @ObservationIgnored private var shown = Date.distantPast
    @ObservationIgnored private var began = Date.distantPast
    @ObservationIgnored private var before: Funnel?

    public init(app: AppModel) { self.app = app }

    /// "Page 3 of 8".
    public var place: String {
        guard let test else { return "" }
        if case .question = test.step { return isChecking ? "Question \(test.checks.asked + 1) of \(test.checksPlanned)" : "Question \(test.asked + 1)" }
        return "Page \(min(test.pages, test.pagesDone + 1)) of \(test.pages)"
    }

    /// The questions after pages of sentences, about words that were said to be known.
    private var isChecking: Bool { test.map { $0.checks.asked < $0.checksPlanned } ?? false }

    /// The level so far, while questions are asked: it moves with every answer, and its range gets narrower.
    public var level: Level? { test.flatMap { $0.asked + $0.checks.asked > 0 ? $0.level : nil } }

    /// What the last answer did: "+1.8", and from three right answers in a row "4 in a row: harder words now".
    public var momentum: String? {
        guard let test, test.asked > 1 || isChecking && test.checks.asked > 0 else { return nil }
        let points = (test.change * 10).rounded() / 10, move = points == 0 ? nil : (points > 0 ? "+" : "−") + String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), abs(points))
        let row = test.streak >= 3 ? "\(test.streak) in a row: harder words now" : nil
        let parts = [move, row].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The share of the pages, or of the questions, that is done.
    public var progress: Double {
        guard let test else { return 0 }
        if case .question = test.step, !isChecking { return test.progress }
        return Double(test.pagesDone + test.checks.asked) / Double(test.pages + test.length.checks)
    }

    /// A Quick test, or one in sentences, can go on with questions.
    public var canGoOn: Bool { test?.canGoOn ?? false }

    /// Begins where the person is likely to be, and measures anew from there.
    public func start() async {
        (screen, began) = (.preparing, app.now)
        let (learner, maker, seed, length) = (app.learner, app.maker, app.services.seed(), length)
        (test, before) = await Task.detached {
            let kind: @Sendable (WordID, [Kind]) -> Kind? = { id, kinds in
                kinds.first {
                    var random = SeededGenerator(seed: UInt64(id))
                    return maker.make($0, for: id, &random) != nil
                }
            }
            let known = Set(learner.records.keys).union(learner.cards.keys)
            return (LevelTest(model: learner.model, picker: WordPicker(learner.lexicon, offensive: learner.settings.includesOffensive), length: length, excluding: known, kind: kind,
                              sentence: maker.sentence, seed: seed), learner.funnel())
        }.value
        await show()
    }

    private var isInSentences: Bool { if case .sentences = screen { true } else { false } }

    /// What to do on a page.
    public var pageTask: String { isInSentences ? "Tap the words you don't know" : "Tap the words you know" }

    /// The button below a page: it says what goes with it.
    public var pageButton: String {
        if isInSentences { return tapped.isEmpty ? "I know all of these" : "I know the rest" }
        return tapped.isEmpty ? "I know none of these" : "I know \(tapped.count == 1 ? "this one" : "these \(tapped.count)")"
    }

    /// Marks a word as known, or in a sentence as not known, or takes the mark back.
    public func tap(_ place: Int) {
        guard case .page(let entries) = test?.step, entries.indices.contains(place) else { return }
        if tapped.remove(place) == nil { tapped.insert(place) }
    }

    /// The page is done: the words that were not tapped are not known, or in sentences known.
    public func finishPage() async {
        guard case .page(let entries) = test?.step else { return }
        let seconds = max(0, app.now.timeIntervalSince(shown)) / Double(entries.count), known = entries[0].sentence == nil ? tapped : Set(entries.indices).subtracting(tapped)
        app.add(entries.enumerated().map { place, entry in
            let isKnown = known.contains(place)
            // about a made-up word, "I don't know it" is the right answer
            return Answer(word: entry.text, kind: entry.word == nil ? .madeUp : .claim, isRight: entry.word == nil ? !isKnown : isKnown, seconds: seconds, date: app.now, place: .levelTest)
        })
        test?.answer(known: known)
        await show()
    }

    /// Goes on after a question.
    public func next() async { await show() }

    /// Makes a Quick test more exact with questions.
    public func goOn() async {
        length = .full
        test?.goOn()
        await show()
    }

    private func show() async {
        (shown, tapped) = (app.now, [])
        switch test?.step {
        case .page(let entries):
            let sentences = entries.compactMap(\.sentence)
            screen = sentences.isEmpty ? .page(entries.map(\.text)) : .sentences(sentences)
        case .question(let id, let kind):
            var random = SeededGenerator(seed: UInt64(id))
            guard let question = app.maker.make(kind, for: id, &random) else { return await finish() }
            screen = .question(QuestionModel(question, now: app.services.now) { [weak self] outcomes in
                guard let self, let outcome = outcomes.first else { return }
                app.add(Answer(word: app.lexicon.text(id), kind: kind, isRight: outcome.isRight, wasHard: outcome.wasHard, seconds: outcome.seconds, date: app.now, place: .levelTest))
                test?.answer(right: outcome.isRight)
            })
        case nil: await finish()
        }
    }

    private func finish() async {
        guard let test, let before else { return }
        screen = .preparing
        app.measured(test.model, isPerfect: test.isPerfect)
        let learner = app.learner, level = learner.level, total = Double(max(1, level.total))
        let (after, comparison) = await Task.detached { (learner.funnel(), Comparison(level, lexicon: learner.lexicon)) }.value
        app.add(TestResult(test: Test.level.rawValue, date: app.now, seconds: app.now.timeIntervalSince(began), right: test.isPerfect ? level.total : min(level.total - 1, about(level.known)), asked: level.total, low: level.low / total, high: level.high / total))
        screen = .result(LevelResult(level: level, comparison: comparison, before: before, after: after, madeUpClaimed: test.madeUpClaimed, madeUpAsked: test.madeUpAsked,
                                     alone: test.alone, inSentences: test.inSentences, checks: test.checks, isPerfect: test.isPerfect))
    }
}

/// What the Level test found.
public struct LevelResult: Sendable {
    public let level: Level
    public let comparison: Comparison
    /// The list before and after the test.
    public let before: Funnel, after: Funnel
    public let madeUpClaimed: Int, madeUpAsked: Int, alone: Learner.Score, inSentences: Learner.Score
    /// Questions about words on the pages that were said to be known.
    public var checks = Learner.Score()
    /// Not one mistake, up to the hardest words.
    public let isPerfect: Bool

    public var headline: String { "Level \(isPerfect ? 100 : level.grade) of 100" }
    public var size: String {
        if isPerfect { return "You got everything right, up to the hardest words there are. As far as a test can tell, you know all \(number(level.total)) word families." }
        return "You know about \(number(about(level.known))) of all \(number(level.total)) word families."
    }
    public var range: String { "Nine times out of ten the true number is between \(number(about(level.low))) and \(number(about(level.high)))." }
    /// What 100 means.
    public static let top = "The scale counts every word, old and rare ones too. Level 100 means that you know them all: a Complete or Deep test without one mistake, or proof of every word."

    /// Why a test with only right answers is not level 100.
    public var missedTop: String? {
        guard !isPerfect, alone.asked + inSentences.asked > 0, alone.right == alone.asked, inSentences.right == inSentences.asked else { return nil }
        return madeUpClaimed > 0 ? "Every question was right, but you said you know a made-up word on the first pages, so it is not 100." : "Every question was right, but there were words on the first pages that you did not know, so it is not 100."
    }

    /// How well words were understood alone and in sentences. Nil when no questions were asked.
    public var comprehension: String? {
        guard alone.asked + inSentences.asked > 0 else {
            return checks.asked > 0 ? "Questions about words you said you know: \(checks.right) of \(checks.asked) right. They were about the words that could most easily go either way." : nil
        }
        return "Words alone: \(alone.right) of \(alone.asked) right. Words in a sentence: \(inSentences.right) of \(inSentences.asked) right. The questions stay as hard as your level, so about half right is normal."
    }

    /// How far the user's own word can be trusted.
    public var honesty: String {
        if madeUpClaimed == 0 { return "You said you know none of the \(madeUpAsked) made-up words." }
        return "You said you know \(madeUpClaimed) of the \(madeUpAsked) made-up words. So Lacuna counts “I know it” for less, and checks more words before it takes them off your list."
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
