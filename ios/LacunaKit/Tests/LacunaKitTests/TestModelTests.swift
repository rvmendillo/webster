import XCTest
@testable import LacunaKit

/// The sixteen tests, from the choice of words to the result.
@MainActor final class TestModelTests: XCTestCase {
    private func levelled(_ world: World, limit: Double = 0) throws -> AppModel {
        let app = try world.open()
        var random = SeededGenerator(seed: 8)
        app.add(stride(from: limit - 4, through: limit + 4, by: 0.2).compactMap { difficulty in
            Words.picker.word(near: difficulty, &random, where: { _ in true }).map { answer(app.lexicon.text($0), .meaning, app.lexicon.difficulty($0) < limit, world.now, .levelTest) }
        })
        return app
    }

    /// Takes a test to its end. `right`: whether the question at this place is answered right.
    private func take(_ model: TestModel, _ world: World, right: (Int) -> Bool = { _ in true }) async {
        await model.start()
        while let question = model.question {
            world.wait(3)
            question.answer(right: right(model.number))
            model.next()
        }
    }

    func testEveryTestOfQuestions() async throws {
        for test in Test.allCases where test.kind != nil && test != .passage {
            let world = World(self), app = try levelled(world), model = TestModel(test, app: app)
            XCTAssertEqual(model.length, 10)
            let before = app.learner.scores[test.kind!]?.asked ?? 0
            await take(model, world) { $0 % 5 != 0 }
            let result = try XCTUnwrap(model.result, "\(test)")
            XCTAssertEqual([result.right, result.asked, result.missed.count], [8, 10, 2], "\(test)")
            XCTAssertEqual(result.share, 0.8)
            XCTAssertNil(result.conclusion)
            XCTAssertGreaterThan(result.seconds, 0)
            XCTAssertEqual(app.results.first?.kindOfTest, test)
            XCTAssertEqual(app.results.first?.wording, "8 of 10")
            XCTAssertEqual(app.learner.scores[test.kind!]!.asked - before, 10)
            XCTAssertEqual(model.count, 10)
        }
    }

    func testPassages() async throws {
        for words in TestModel.Words.allCases where words != .learning {
            let world = World(self), app = try levelled(world), model = TestModel(.passage, app: app)
            model.words = words
            model.length = 3
            await take(model, world)
            let result = try XCTUnwrap(model.result, "\(words)")
            XCTAssertGreaterThanOrEqual(result.asked, 3)
            XCTAssertEqual(result.right, result.asked)
        }
    }

    func testTheAudit() async throws {
        let world = World(self), app = try levelled(world), model = TestModel(.audit, app: app)
        await take(model, world) { $0 % 2 == 0 }
        let result = try XCTUnwrap(model.result), saved = try XCTUnwrap(app.results.first)
        XCTAssertEqual(result.asked, 50)
        XCTAssertTrue(result.conclusion?.hasPrefix("You know about ") ?? false)
        XCTAssertLessThan(try XCTUnwrap(saved.low), 0.4, "guessing is taken off")
        XCTAssertTrue(saved.wording.contains(" to "))
        XCTAssertEqual(saved.title, "Dictionary Audit")
    }

    func testAFieldTest() async throws {
        let world = World(self), app = try levelled(world), model = TestModel(.field, app: app), subjects = model.subjects()
        XCTAssertGreaterThanOrEqual(subjects.count, 14)
        XCTAssertEqual(subjects.map(\.name), subjects.map(\.name).sorted())
        let food = try XCTUnwrap(subjects.first { $0.name.hasPrefix("Food") })
        XCTAssertTrue(food.share > 0 && food.share < 1 && food.words >= Learner.fewestWordsOfSubject)
        model.field = food.id
        await take(model, world)
        let result = try XCTUnwrap(model.result), saved = try XCTUnwrap(app.results.first)
        XCTAssertEqual(result.asked, 20)
        XCTAssertTrue(result.conclusion?.contains(food.name.lowercased()) ?? false)
        XCTAssertEqual(saved.subject, food.name)
        XCTAssertEqual(saved.title, "Field test: \(food.name)")
        XCTAssertGreaterThan(app.learner.level.offsets[food.id] ?? 0, 0, "the subject has a level of its own")
        XCTAssertTrue(app.learner.level.answers > 40)
    }

    func testWhichWordsAreAsked() async throws {
        let world = World(self), app = try levelled(world)
        for id in app.learner.gaps().prefix(30) { app.teach(id) }
        let learning = Set(app.learner.cards.keys), gaps = Set(app.learner.gaps().prefix(100))
        for (words, allowed) in [(TestModel.Words.learning, learning), (.gaps, gaps)] {
            let model = TestModel(.meaning, app: app)
            model.words = words
            await model.start()
            while let question = model.question {
                XCTAssertTrue(allowed.contains(question.question.word), "\(words)")
                question.giveUp()
                model.next()
            }
            XCTAssertEqual(model.result?.asked, 10)
        }
        let all = TestModel(.reverse, app: app)
        all.words = .all
        await take(all, world)
        XCTAssertEqual(all.result?.asked, 10)
        for words in TestModel.Words.allCases { XCTAssertFalse(words.title.isEmpty || words.id.isEmpty) }
    }

    func testNothingToAsk() async throws {
        let model = TestModel(.meaning, app: try World(self).open())
        model.words = .learning
        await model.start()
        guard case .nothing(let why) = model.screen else { return XCTFail() }
        XCTAssertTrue(why.contains("learning"))
        let passage = TestModel(.passage, app: try World(self).open())
        passage.words = .learning
        await passage.start()
        guard case .nothing = passage.screen else { return XCTFail() }
        XCTAssertEqual(TestModel.questions(.level, words: .all, count: 5, field: nil, maker: Words.maker, learner: makeLearner(), seed: 1), [], "it has a model of its own")
        let old = TestModel(.audit, app: try World(self).open())
        old.words = .all
        XCTAssertEqual(TestModel.questions(.field, words: .all, count: 5, field: 999, maker: Words.maker, learner: makeLearner(), seed: 1), [])
    }
}

/// The Level test and Quick Sort on the screen.
@MainActor final class SortingModelTests: XCTestCase {
    private func page(_ model: LevelTestModel) -> [String]? { if case .page(let words) = model.screen { words } else { nil } }

    private func result(_ model: LevelTestModel) -> LevelResult? { if case .result(let result) = model.screen { result } else { nil } }

    /// Taps every word up to this difficulty, and, if careless, the made-up ones.
    private func takePages(_ model: LevelTestModel, _ world: World, limit: Double = 0, careless: Bool = false) async {
        while let words = page(model) {
            for (place, word) in words.enumerated() where Words.lexicon.number(of: word).map({ Words.lexicon.difficulty($0) < limit }) ?? careless { model.tap(place) }
            world.wait(24)
            await model.finishPage()
        }
    }

    func testTheShortTest() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        XCTAssertEqual(model.length, .short)
        XCTAssertEqual([model.place, "\(model.progress)", "\(model.canGoOn)"], ["", "0.0", "false"])
        await model.start()
        XCTAssertEqual(model.place, "Page 1 of 8")
        model.tap(3)
        model.tap(3)
        model.tap(99)
        XCTAssertEqual(model.tapped, [], "a second tap takes the mark back")
        await takePages(model, world)
        let result = try XCTUnwrap(result(model))
        XCTAssertEqual(app.learner.level.answers, LevelTest.pages * LevelTest.size)
        XCTAssertEqual(result.level.known, app.learner.level.known, accuracy: 0.02 * Double(result.level.total))
        XCTAssertLessThan(result.after.left, result.before.left)
        XCTAssertTrue(result.headline.contains(" of ") && result.range.contains("Nine times out of ten"))
        XCTAssertEqual(result.honesty, "You tapped none of the 16 made-up words.")
        XCTAssertTrue(result.gaps.contains("fewer than before"))
        XCTAssertGreaterThan(result.comparison.common, 4000)
        XCTAssertEqual(app.results.first?.kindOfTest, .level)
        XCTAssertTrue(app.results.first?.wording.hasSuffix(" words") ?? false)
        XCTAssertEqual(try app.store.answers().first?.seconds, 2, "the time of a page is shared by its words")

        // and on to the questions about meaning
        XCTAssertTrue(model.canGoOn)
        await model.goOn()
        XCTAssertEqual(model.place, "Question 1 of 20")
        var asked = 0
        while case .check(let question) = model.screen {
            question.answer(right: asked % 4 != 0)
            asked += 1
            if asked == 10 { XCTAssertEqual(model.progress, 0.5) }
            await model.next()
        }
        XCTAssertEqual(asked, LevelTest.checks)
        let full = try XCTUnwrap(self.result(model))
        XCTAssertTrue(full.honesty.hasSuffix("You knew the meaning of 15 of the 20 words that were asked."), full.honesty)
        XCTAssertFalse(model.canGoOn)
        XCTAssertLessThan(full.level.known, result.level.known)
        await model.finishPage()
        model.tap(0)
        XCTAssertEqual(app.results.count, 2)
    }

    func testTappingTooFreely() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        await model.start()
        await takePages(model, world, limit: 99, careless: true)
        let result = try XCTUnwrap(result(model))
        XCTAssertTrue(result.honesty.contains("You tapped 16 of the 16 made-up words"), result.honesty)
        XCTAssertGreaterThan(app.learner.level.falseClaims, 0.4)
        let nothing = LevelResult(level: result.level, comparison: result.comparison, before: result.after, after: result.after, madeUpClaimed: 0, madeUpAsked: 0, checksPassed: 0, checksAsked: 0)
        XCTAssertTrue(nothing.gaps.hasSuffix("check or learn."))
    }

    func testASecondTestAsksOtherWords() async throws {
        let world = World(self), app = try world.open(), first = LevelTestModel(app: app)
        await first.start()
        await takePages(first, world)
        let margin = app.learner.level.margin, seen = Set(app.learner.records.keys), second = LevelTestModel(app: app)
        second.length = .full
        await second.start()
        while let words = page(second) {
            XCTAssertTrue(seen.isDisjoint(with: words.compactMap(Words.lexicon.number)))
            for (place, word) in words.enumerated() where Words.lexicon.number(of: word).map({ Words.lexicon.difficulty($0) < 0 }) ?? false { second.tap(place) }
            await second.finishPage()
        }
        while case .check(let question) = second.screen {
            question.answer(right: true)
            await second.next()
        }
        XCTAssertNotNil(result(second))
        XCTAssertLessThan(app.learner.level.margin, margin, "more answers, a narrower range")
    }

    func testQuickSort() async throws {
        let world = World(self), app = try world.open(), model = QuickSortModel(app: app)
        XCTAssertFalse(model.canUndo)
        await model.start()
        XCTAssertEqual(model.count, 54, "fifty words and four made-up ones")
        var claimed = 0
        while case .word(let word) = model.screen {
            world.wait(2)
            let id = Words.lexicon.number(of: word)
            model.sort(known: id.map { $0 % 3 != 0 } ?? (claimed == 0))
            if id == nil { claimed += 1 }
        }
        guard case .result(let outcome) = model.screen else { return XCTFail() }
        XCTAssertEqual([outcome.known + outcome.unknown, outcome.madeUpClaimed, outcome.madeUpAsked, outcome.gaps.count], [50, 1, 4, outcome.unknown])
        XCTAssertTrue(outcome.gaps.allSatisfy { app.learner.isCertainGap($0) })
        XCTAssertEqual(app.results.first?.wording, "\(outcome.known) of 50 known")
        model.sort(known: true)
        XCTAssertEqual(model.done, 54)
    }

    func testUndoAndStop() async throws {
        let world = World(self), app = try world.open(), model = QuickSortModel(app: app)
        await model.start()
        guard case .word(let first) = model.screen else { return XCTFail() }
        model.sort(known: true)
        XCTAssertEqual(app.learner.records.count, 1)
        model.undo()
        XCTAssertEqual(app.learner.records.count, 0)
        XCTAssertEqual(model.screen, .word(first))
        XCTAssertEqual(try app.store.answers(), [], "nothing is left in the file")
        model.undo()
        model.stop()
        guard case .result(let outcome) = model.screen else { return XCTFail() }
        XCTAssertEqual(outcome.known, 0)
        XCTAssertEqual(app.results, [], "nothing was sorted")
    }
}
