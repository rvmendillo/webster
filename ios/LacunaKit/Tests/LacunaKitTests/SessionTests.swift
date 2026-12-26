import XCTest
@testable import LacunaKit

/// The steps of a session, the plan of a day, and the forecast.
final class SessionTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }

    private func session(reviews: [String] = [], new: [String] = [], checks: [String] = [], certain: [String] = []) -> Session {
        Session(plan: Plan(reviews: reviews.map { Words.id($0) }, new: new.map { Words.id($0) }, checks: checks.map { Words.id($0) }, waiting: 0, seconds: 60), lexicon: lexicon,
                isCertain: { certain.map { Words.id($0) }.contains($0) }, started: day(0), seed: 1)
    }

    func testANewWordIsCheckedFirst() {
        let one = session(reviews: ["glacier"], new: ["obdurate", "house"], checks: ["ice"], certain: ["house"])
        XCTAssertEqual(one.steps, [.review("glacier"), .check("obdurate"), .lesson("house"), .assumedCheck("ice")])
        XCTAssertEqual(one.steps.map(\.word), ["glacier", "obdurate", "house", "ice"])
        XCTAssertEqual(one.steps.map(\.place), [.review, .check, .retest, .assumedCheck])
        XCTAssertEqual(Session.Step.retest("a").word, "a")
        XCTAssertEqual(Session.Step.retest("a").place, .retest)
        XCTAssertEqual(one.progress, 0)
        XCTAssertFalse(one.isOver)
    }

    func testAKnownWordNeedsTwoProofs() {
        var one = session(new: ["obdurate", "glacier", "house", "ice", "stone"])
        one.answer(right: true, isProven: false)
        XCTAssertEqual(one.steps[Session.distance], .check("obdurate"), "it comes back after three others")
        for _ in 0..<Session.distance { one.answer(right: true, isProven: true) }
        XCTAssertEqual(one.current, .check("obdurate"))
        one.answer(right: true, isProven: true)
        XCTAssertEqual(one.found, ["glacier", "house", "ice", "obdurate"])
        XCTAssertEqual(one.right, 5)
        XCTAssertEqual(one.steps, [.check("stone")])
        XCTAssertEqual(one.progress, 5.0 / 6, accuracy: 1e-9)
    }

    func testAMistakeBringsALessonAndAnotherQuestion() {
        var one = session(reviews: ["glacier"], checks: ["ice"])
        one.answer(right: false, isProven: false)
        XCTAssertEqual(one.current, .lesson("glacier"))
        one.answer(right: true, isProven: true)
        XCTAssertEqual(one.current, .lesson("glacier"), "a lesson is read, not answered")
        one.readLesson()
        XCTAssertEqual(one.steps, [.assumedCheck("ice"), .retest("glacier")])
        XCTAssertEqual(one.taught, ["glacier"])
        one.readLesson()
        XCTAssertEqual(one.steps.count, 2, "this step is no lesson")
        one.answer(right: true, isProven: true)
        // the third mistake with one word is the last in a session
        for mistake in 1...2 {
            one.answer(right: false, isProven: false)
            XCTAssertEqual(one.isOver, mistake == 2)
            one.readLesson()
        }
        XCTAssertEqual(one.wrong, 3)
        XCTAssertEqual(one.taught, ["glacier"], "counted once")
        XCTAssertTrue(one.isOver)
        XCTAssertEqual(one.progress, 1)
        XCTAssertNil(one.current)
        one.answer(right: true, isProven: true)
        XCTAssertEqual(one.right, 1, "nothing to answer")
        XCTAssertEqual(session().progress, 1)
    }

    func testLeavingAWordOutAndSavingASession() throws {
        var one = session(reviews: ["glacier"], new: ["obdurate"])
        one.drop("glacier")
        one.beSilent()
        XCTAssertEqual(one.steps, [.check("obdurate")])
        one.answer(right: false, isProven: false)
        let copy = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(one))
        XCTAssertEqual(copy, one)
        XCTAssertTrue(copy.isSilent)
    }

    // MARK: which question

    func testTheQuestionFitsTheSkillThatIsMissing() {
        var random = SeededGenerator(seed: 1)
        let id = Words.id("obdurate"), settings = { (bar: Bar) in var s = Settings(); s.bar = bar; return s }
        let passed = [answer("obdurate", .meaning, true, day(0)), answer("obdurate", .rightUse, true, day(1)), answer("obdurate", .recall, true, day(2))]
        func skill(_ count: Int, silent: Bool = false) -> Skill { makeLearner(Array(passed.prefix(count)), settings: settings(.everything)).neededSkill(id, silent: silent) }
        XCTAssertEqual([skill(0), skill(1), skill(2), skill(3)], [.meaning, .context, .recall, .dictation])
        XCTAssertEqual(skill(3, silent: true), .meaning, "the one that was passed first is the next to prove again")
        let learner = makeLearner(passed, settings: settings(.everything))
        XCTAssertEqual(learner.kinds(for: id, &random), [.dictation])
        XCTAssertTrue(makeLearner().kinds(for: id, &random).contains(.meaning))
        // every skill was passed long ago: what was held is left alone until all are held
        let held = passed + [answer("obdurate", .dictation, true, day(3)), answer("obdurate", .meaning, true, day(40))]
        XCTAssertEqual(makeLearner(held, settings: settings(.everything)).neededSkill(id), .context)
        // the kinds that were right already and the last one come at the end
        let again = makeLearner([answer("obdurate", .meaning, true, day(0))])
        for _ in 0..<20 {
            let kinds = again.kinds(for: id, &random)
            XCTAssertEqual(kinds.last, .meaning)
            XCTAssertEqual(Set(kinds).count, kinds.count)
        }
        let all = makeLearner([.meaning, .reverse].map { answer("obdurate", $0, true, day(0)) } + [.meaning, .reverse].map { answer("obdurate", $0, true, day(30)) })
        XCTAssertEqual(all.neededSkill(id), .meaning)
    }

    func testThreeRightAnswersProveAWordThatCanBeAskedInOneWayOnly() {
        let two = (0..<2).map { _ in answer("obdurate", .reverse, true, day(0)) }
        XCTAssertEqual(makeLearner(two).status(of: Words.id("obdurate")), .checking)
        XCTAssertEqual(makeLearner(two + [answer("obdurate", .reverse, true, day(0))]).status(of: Words.id("obdurate")), .known)
    }

    // MARK: the plan of a day

    private func cards(_ words: some Sequence<WordID>, due: Date = day(0)) -> [Card] {
        words.map { Card(word: lexicon.text($0), memory: Memory(stability: 3, difficulty: 5), last: day(-3), due: due, taught: day(-3)) }
    }

    func testThePlanFitsTheMinutes() {
        let learner = makeLearner([answer("obdurate", .meaning, true, day(-9), .levelTest), answer("glacier", .meaning, true, day(-9), .levelTest)])
        for minutes in [5, 15, 60] {
            let plan = learner.plan(day(0), minutes: minutes, seed: 1)
            XCTAssertEqual(plan.seconds / 60, Double(minutes), accuracy: 1.2)
            XCTAssertEqual(plan.minutes, Int((plan.seconds / 60).rounded()))
            XCTAssertFalse(plan.isEmpty)
            XCTAssertEqual(plan.new, Array(learner.gaps().prefix(plan.new.count)), "the most useful gaps")
        }
        XCTAssertEqual(learner.plan(day(0), seed: 1).minutes, 15, "the minutes of the settings")
        XCTAssertEqual(Plan(reviews: [], new: [], checks: [], waiting: 0, seconds: 0).minutes, 1)
        XCTAssertTrue(Plan(reviews: [], new: [], checks: [], waiting: 0, seconds: 0).isEmpty)
    }

    func testReviewsComeBeforeNewWords() {
        let many = makeLearner(cards: cards(lexicon.ids.lazy.filter { self.lexicon.isHead($0) && self.lexicon.tier($0) == .core && !self.lexicon.isOffensive($0) }.prefix(400)))
        let plan = many.plan(day(0), minutes: 10, seed: 1)
        XCTAssertEqual(plan.new, [])
        XCTAssertEqual(plan.reviews.count + plan.waiting, 400)
        XCTAssertGreaterThan(plan.waiting, 300)
        let few = makeLearner(cards: cards([Words.id("glacier")])).plan(day(0), minutes: 10, seed: 1)
        XCTAssertEqual(few.reviews, [Words.id("glacier")])
        XCTAssertGreaterThan(few.new.count, 5)
        XCTAssertEqual(few.waiting, 0)
    }

    func testThePaceFollowsThePerson() {
        var pace = Pace()
        let first = pace.question
        for _ in 0..<Pace.kept { pace.add(answer("house", .meaning, true, day(0), seconds: 20)) }
        XCTAssertEqual(pace.question, 22.5)
        XCTAssertGreaterThan(pace.question, first)
        let typing = pace.typing
        pace.add(answer("house", .passage, true, day(0), seconds: 80))
        pace.add(answer("house", .claim, true, day(0), seconds: 1))
        pace.add(answer("house", .recall, true, day(0), seconds: 0.1))
        XCTAssertEqual(pace.question, 22.5)
        XCTAssertEqual(pace.typing, typing, "neither a slip nor a passage")
        for _ in 0..<30 { pace.add(answer("house", .recall, true, day(0), seconds: 500)) }
        XCTAssertEqual(pace.typing, 92.5, "a phone left on the table counts for 90 seconds at most")
        XCTAssertGreaterThan(pace.review(0.8), pace.review(0.95))
        XCTAssertLessThan(pace.newWord(chance: 0.9, isCertain: false, proofs: 2), pace.newWord(chance: 0.1, isCertain: false, proofs: 2))
        XCTAssertEqual(pace.newWord(chance: 0.1, isCertain: true, proofs: 2), pace.lesson + pace.question)
    }

    // MARK: the forecast

    private func input(words: Double = 3000, unknown: Double = 1500, minutes: Double = 15, regularity: Double = 1, planned: [Int: Double] = [:]) -> Forecast.Input {
        .init(words: words, unknown: unknown, doubt: 0.1, minutes: minutes, regularity: regularity, planned: planned, pace: Pace(), retention: 0.9)
    }

    func testTheForecastIsARange() throws {
        let one = Forecast(input()), early = try XCTUnwrap(one.early), likely = try XCTUnwrap(one.likely), late = try XCTUnwrap(one.late)
        XCTAssertTrue(WordRecord.proofDays < early && early <= likely && likely < late)
        XCTAssertGreaterThan(one.wordsPerDay, 5)
        let more = try XCTUnwrap(Forecast(input(minutes: 30)).likely)
        XCTAssertLessThan(more, likely, "more minutes, sooner")
        XCTAssertGreaterThan(try XCTUnwrap(Forecast(input(regularity: 0.5)).likely), likely)
        XCTAssertGreaterThan(try XCTUnwrap(Forecast(input(planned: [0: 2000, 5: 300, 40_000: 1])).likely), likely, "old reviews take time")
        XCTAssertEqual(Forecast(input(words: 0, unknown: 0)).likely, 0)
        XCTAssertNil(Forecast(input(words: 200_000, unknown: 190_000, minutes: 1)).likely)
    }

    func testAWordComesBackLessAndLessOften() {
        let returns = Forecast.returns(0.9), gaps = zip(returns.dropFirst(), returns).map(-)
        XCTAssertEqual(returns[0], 1)
        XCTAssertEqual(gaps, gaps.sorted())
        XCTAssertGreaterThan(Forecast.returns(0.95).count, returns.count)
    }

    func testTheForecastOfALearner() {
        let days = (0..<10).map { answer("house", .meaning, true, day(-$0)) }
        let steady = makeLearner(days, cards: cards([Words.id("glacier")])).forecast(day(0), minutes: 30), rare = makeLearner([days[9]]).forecast(day(0), minutes: 30)
        XCTAssertGreaterThan(steady.wordsPerDay, rare.wordsPerDay, "days without study count")
        XCTAssertTrue(makeLearner().isForecastEarly)
        XCTAssertFalse(makeLearner(days).isForecastEarly)
    }

    /// Chosen words come first, once, and the rest of the session stays.
    func testChosenWordsComeFirst() {
        func plan(_ reviews: [String], _ new: [String]) -> Plan { Plan(reviews: reviews.map { Words.id($0) }, new: new.map { Words.id($0) }, checks: [], waiting: 0, seconds: 0) }
        var one = Session(plan: plan(["glacier"], ["obdurate", "stone"]), lexicon: Words.lexicon, isCertain: { _ in false }, started: day(0), seed: 1)
        one.answer(right: true, isProven: false)
        one.putFirst(plan([], ["house", "stone"]), lexicon: Words.lexicon, isCertain: { $0 == Words.id("house") })
        XCTAssertEqual(one.steps, [.lesson("house"), .check("stone"), .check("obdurate")])
        XCTAssertEqual([one.done, one.right], [1, 1], "what was done still counts")
    }
}
