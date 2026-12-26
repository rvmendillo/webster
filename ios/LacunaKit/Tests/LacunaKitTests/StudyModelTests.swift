import XCTest
@testable import LacunaKit

/// One question on the screen.
@MainActor final class QuestionModelTests: XCTestCase {
    private var time = day(0)
    private var outcomes: [QuestionModel.Outcome] = []

    private func model(_ question: Question) -> QuestionModel { QuestionModel(question, now: { self.time }) { self.outcomes = $0 } }

    private func make(_ kind: Kind, _ word: String = "obdurate") throws -> QuestionModel {
        var random = SeededGenerator(seed: 1)
        return model(try XCTUnwrap(Words.maker.make(kind, for: Words.id(word), &random)))
    }

    func testChoosing() async throws {
        let right = try make(.meaning)
        XCTAssertEqual(right.verdict, "")
        right.choose(99)
        XCTAssertFalse(right.isAnswered)
        time += 5
        right.answer(right: true)
        XCTAssertEqual(right.state, .answered(isRight: true))
        XCTAssertEqual(right.verdict, "Right")
        XCTAssertEqual(outcomes, [.init(word: Words.id("obdurate"), isRight: true, wasHard: false, seconds: 5)])
        let chosen = right.chosen
        right.choose(0)
        right.giveUp()
        XCTAssertEqual(right.chosen, chosen, "an answer is final")
        let wrong = try make(.meaning)
        wrong.answer(right: false)
        XCTAssertEqual(wrong.verdict, "Not this one")
        let honest = try make(.meaning)
        honest.giveUp()
        XCTAssertEqual(honest.verdict, "Now you know")
        XCTAssertEqual(outcomes.map(\.isRight), [false])
        honest.submit()
        honest.place(0)
        honest.check()
        honest.select(gap: 0)
        XCTAssertFalse(honest.isRight(gap: 0))
    }

    func testTimeAwayDoesNotCount() async throws {
        let one = try make(.meaning)
        time += 4
        one.pause()
        time += 1000
        one.pause()
        one.resume()
        one.resume()
        time += 3
        one.answer(right: true)
        XCTAssertEqual(outcomes[0].seconds, 7)
        one.resume()
        let slow = try make(.meaning)
        time += Kind.meaning.slowAfter + 1
        slow.answer(right: true)
        XCTAssertTrue(outcomes[0].wasHard, "a slow right answer was a hard one")
    }

    func testWriting() async throws {
        let one = try make(.recall)
        guard case .typed(let task) = one.question.body else { return XCTFail() }
        one.submit()
        XCTAssertEqual(one.state, .asking, "nothing was written")
        one.typed = "Obdurat"
        one.submit()
        XCTAssertEqual(one.state, .secondTry("Almost. One letter is not right yet."))
        one.typed = "OBDURATE "
        one.submit()
        XCTAssertEqual(one.state, .answered(isRight: true))
        XCTAssertTrue(outcomes[0].wasHard, "a second try counts for less")
        let other = try make(.recall)
        other.typed = try XCTUnwrap(task.alsoFit.first)
        other.submit()
        guard case .secondTry(let help) = other.state else { return XCTFail("\(other.state)") }
        XCTAssertTrue(help.contains("“o”") && help.contains("8 letters"), help)
        other.submit()
        XCTAssertEqual(other.state, .answered(isRight: false), "one second try, not more")
        XCTAssertEqual(other.verdict, "It is “obdurate”")
        let wrong = try make(.recall)
        wrong.typed = "house"
        wrong.submit()
        XCTAssertEqual(wrong.state, .answered(isRight: false))
        wrong.submit()
    }

    func testMarkingWhatWasWritten() async {
        func mark(_ text: String, _ accepted: [String], _ alsoFit: [String] = []) -> TypedMark {
            Question.Typed(definition: "", part: .noun, spoken: nil, firstLetter: "", length: 0, accepted: accepted, alsoFit: alsoFit, note: "").mark(text)
        }
        XCTAssertEqual(mark("Cafe", ["café"]), .right)
        XCTAssertEqual(mark("lamp post", ["lamp-post"]), .right)
        XCTAssertEqual(mark("", ["a"]), .wrong)
        XCTAssertEqual(mark("rihgt", ["right"]), .almost, "two letters swapped")
        XCTAssertEqual(mark("rigt", ["right"]), .almost)
        XCTAssertEqual(mark("rightt", ["right"]), .almost)
        XCTAssertEqual(mark("roght", ["right"]), .almost)
        XCTAssertEqual(mark("cot", ["cat"]), .wrong, "in a short word one letter makes another word")
        XCTAssertEqual(mark("rgiht", ["right"]), .almost)
        XCTAssertEqual(mark("thgir", ["right"]), .wrong)
        XCTAssertEqual(mark("stubborn", ["obdurate"], ["stubborn"]), .otherWord)
        XCTAssertFalse(Question.Typed.isOneSlipApart(Array("abcd"), Array("abcd")))
        XCTAssertFalse(Question.Typed.isOneSlipApart(Array("abcdef"), Array("abcd")))
    }

    func testAPassage() async throws {
        var random = SeededGenerator(seed: 2)
        let question = try XCTUnwrap(Words.maker.passage(5, &random)), one = model(question)
        guard case .passage(let task) = question.body else { return XCTFail() }
        XCTAssertEqual(one.gap, 0)
        XCTAssertFalse(one.isPassageFull)
        // a word that is used twice moves
        one.place(0)
        XCTAssertEqual(one.gap, 1)
        one.place(0)
        XCTAssertEqual(one.placed.prefix(2), [nil, 0])
        XCTAssertEqual(one.gap, 0)
        one.select(gap: 1)
        XCTAssertEqual(one.placed[1], nil)
        one.select(gap: 99)
        one.place(999)
        one.choose(0)
        time += 60
        one.answer(right: true)
        XCTAssertEqual(one.verdict, "All \(task.answers.count) right")
        XCTAssertEqual(outcomes.count, task.answers.count, "each gap is an answer about its word")
        XCTAssertEqual(outcomes[0].seconds, 60 / Double(task.answers.count), accuracy: 1e-9)
        XCTAssertNil(one.gap)
        one.check()
        let empty = model(question)
        empty.giveUp()
        XCTAssertEqual(empty.verdict, "0 of \(task.answers.count) right")
        XCTAssertFalse(empty.isRight(gap: 0))
        let full = model(question)
        for gap in task.answers.indices {
            full.select(gap: gap)
            full.place(gap)
        }
        XCTAssertTrue(full.isPassageFull)
    }
}

/// A session from the first question to the summary.
@MainActor final class SessionModelTests: XCTestCase {
    private func study(_ world: World, _ words: [String], bar: Bar = .meaning) throws -> (AppModel, SessionModel) {
        let app = try world.open()
        var settings = app.settings
        settings.bar = bar
        app.change(settings)
        app.study(words.map { Words.id($0) })
        return (app, SessionModel(app: app))
    }

    func testAWordThatIsKnownAndOneThatIsNot() async throws {
        let world = World(self), (app, session) = try study(world, ["obdurate", "glacier"])
        XCTAssertEqual(session.reason, "New word: do you know it already?")
        XCTAssertEqual(session.stepsLeft, 2)
        // the first is known: two right answers of different kinds
        var kinds = Set<Kind>()
        try XCTUnwrap(session.question).answer(right: true)
        kinds.insert(session.question!.question.kind)
        world.wait(6)
        session.next()
        // the second is not
        XCTAssertEqual(session.question?.question.word, Words.id("glacier"))
        session.question?.giveUp()
        session.next()
        XCTAssertEqual(session.lesson?.word.text, "glacier")
        XCTAssertEqual(session.reason, "Lesson")
        XCTAssertNil(app.learner.cards[Words.id("glacier")])
        session.next()
        XCTAssertNotNil(app.learner.cards[Words.id("glacier")], "the lesson was read")
        XCTAssertEqual(session.question?.question.word, Words.id("obdurate"))
        session.question?.answer(right: true)
        kinds.insert(session.question!.question.kind)
        XCTAssertEqual(kinds.count, 2)
        XCTAssertEqual(app.learner.status(of: Words.id("obdurate")), .known)
        session.next()
        XCTAssertEqual(session.reason, "Once more, after the lesson")
        session.question?.answer(right: true)
        XCTAssertGreaterThan(session.progress, 0.9)
        world.wait(100)
        session.next()
        let summary = try XCTUnwrap(session.summary)
        XCTAssertEqual([summary.right, summary.wrong, summary.minutes, summary.waiting], [3, 1, 2, 0])
        XCTAssertEqual(summary.found, [Words.id("obdurate")])
        XCTAssertEqual(summary.taught, [Words.id("glacier")])
        XCTAssertNil(app.session)
        XCTAssertEqual(session.progress, 1)
        XCTAssertEqual(session.stepsLeft, 0)
        XCTAssertEqual(session.reason, "Lesson")
        session.skipWord()
        session.next()
    }

    /// "Study it now" on a word's page inside an open session: the chosen word first, then the rest, and nothing counts for the wrong word.
    func testAWordChosenInsideASession() async throws {
        let world = World(self), (app, outer) = try study(world, ["obdurate", "glacier"])
        app.study([Words.id("house")])
        XCTAssertEqual(app.session?.steps, [.check("house"), .check("obdurate"), .check("glacier")])
        app.study([])
        XCTAssertEqual(app.session?.steps.count, 3, "choosing nothing changes nothing")
        let inner = SessionModel(app: app)
        XCTAssertEqual(inner.question?.question.word, Words.id("house"))
        // back to the screen underneath, which still asks the old word
        let old = try XCTUnwrap(outer.question), word = old.question.word
        XCTAssertEqual(word, Words.id("obdurate"))
        old.answer(right: true)
        XCTAssertEqual(app.learner.records[word]?.right, 1, "the answer is kept")
        XCTAssertEqual(app.session?.current, .check("house"), "but the chosen word is still to come")
        outer.next()
        XCTAssertEqual(outer.question?.question.word, Words.id("house"))
        // a lesson that was on the screen when the order changed is not taken for another one
        outer.question?.giveUp()
        outer.next()
        XCTAssertEqual(outer.lesson?.word.text, "house")
        app.study([Words.id("glacier")])
        outer.next()
        XCTAssertNil(app.learner.cards[Words.id("house")])
        XCTAssertEqual(outer.question?.question.word, Words.id("glacier"))
        outer.skipWord()
        XCTAssertEqual(outer.lesson?.word.text, "house", "it comes back")
        XCTAssertEqual(app.session?.steps.contains(.check("obdurate")), true, "and so does the rest")
    }

    func testTheSameQuestionAfterARestart() async throws {
        let world = World(self), (_, session) = try study(world, ["obdurate", "glacier"])
        let first = session.question?.question
        XCTAssertEqual(SessionModel(app: try world.open()).question?.question, first)
        session.question?.answer(right: false)
        let again = SessionModel(app: try world.open())
        XCTAssertEqual(again.lesson?.word.text, "obdurate", "the answer was kept")
    }

    func testLeavingAWordOut() async throws {
        let world = World(self), (app, session) = try study(world, ["obdurate", "glacier"])
        session.skipWord()
        XCTAssertEqual(app.learner.status(of: Words.id("obdurate")), .skipped)
        XCTAssertEqual(session.question?.question.word, Words.id("glacier"))
        session.skipWord()
        XCTAssertNotNil(session.summary)
    }

    func testWordsThatAreGoneAreLeftOut() async throws {
        let world = World(self), store = try ProgressStore(url: world.file), app = try world.open()
        app.study([Words.id("obdurate")])
        let json = try store.database.first("SELECT value FROM setting WHERE key = 'session'") { $0.text(0) }!
        try store.database.run("UPDATE setting SET value = ?", .text(json.replacingOccurrences(of: "obdurate", with: "qwxz")))
        XCTAssertNotNil(SessionModel(app: try world.open()).summary)
    }

    func testReviewsAndChecks() async throws {
        let world = World(self), app = try world.open()
        app.teach(Words.id("glacier"))
        world.now = day(3)
        app.startSession(minutes: 1)
        let session = SessionModel(app: app)
        XCTAssertEqual(session.reason, "Due today")
        session.question?.answer(right: true)
        XCTAssertGreaterThan(app.learner.cards[Words.id("glacier")]!.due, day(4))
        app.endSession()
        app.change { _ in XCTFail("there is no session") }
    }

    func testAWordThatIsProbablyKnownIsCheckedNowAndThen() async throws {
        let world = World(self), app = try world.open()
        var random = SeededGenerator(seed: 8)
        app.add(stride(from: -2.0, through: 6, by: 0.2).compactMap { Words.picker.word(near: $0, &random, where: { _ in true }).map { answer(app.lexicon.text($0), .meaning, app.lexicon.difficulty($0) < 2, day(0), .levelTest) } })
        app.startSession(minutes: 15)
        let checks = app.session!.steps.count { $0.place == .assumedCheck }
        XCTAssertEqual(checks, Learner.checksPerSession)
        app.change { session in for step in session.steps where step.place != .assumedCheck { session.drop(step.word) } }
        let session = SessionModel(app: app)
        XCTAssertEqual(session.reason, "Checking a word you probably know")
        session.question?.answer(right: true)
        session.next()
        XCTAssertEqual(session.stepsLeft, checks - 1)
    }

    func testASessionThatEndsSomewhereElse() async throws {
        let world = World(self), app = try world.open()
        app.teach(Words.id("glacier"))
        app.study([Words.id("glacier")])
        let session = SessionModel(app: app)
        session.question?.answer(right: true)
        _ = SessionModel(app: app) // no step is left, so this one ends it
        XCTAssertNil(app.session)
        XCTAssertNil(session.summary, "the answer is still on the screen")
        session.next()
        XCTAssertEqual(session.summary?.right, 0)
        session.next()
        XCTAssertNotNil(session.summary)
    }

    func testNotNowTheSound() async throws {
        let world = World(self), (app, session) = try study(world, ["obdurate"], bar: .everything)
        app.add([.meaning, .rightUse, .recall].map { answer("obdurate", $0, true, day(0)) })
        session.next()
        XCTAssertEqual(session.question?.question.kind, .dictation)
        session.cannotListen()
        XCTAssertNotNil(session.summary, "only its Dictation was left, so the word waits for another day")
        XCTAssertNotEqual(app.learner.status(of: Words.id("obdurate")), .known)
        // a taught word is asked in another way
        app.teach(Words.id("obdurate"))
        app.study([Words.id("obdurate")])
        let next = SessionModel(app: app)
        XCTAssertEqual(next.question?.question.kind, .dictation)
        next.cannotListen()
        XCTAssertNotNil(next.question)
        XCTAssertNotEqual(next.question?.question.kind, .dictation)
    }
}
