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

/// The game on the screen.
@MainActor final class PairsModelTests: XCTestCase {
    func testAGame() async throws {
        let world = World(self), app = try world.open(), model = PairsModel(app: app)
        await model.start()
        XCTAssertEqual(model.screen, .playing)
        XCTAssertEqual([model.words.count, model.meanings.count, Set(model.words.map(\.word)).count], [6, 6, 6])
        XCTAssertEqual(Set(model.words.map(\.word)), Set(model.meanings.map(\.word)))
        let (a, b) = (model.words[0], model.words[1])
        func meaning(of card: PairsModel.Card) -> PairsModel.Card { model.meanings.first { $0.word == card.word }! }
        model.tap(a)
        model.tap(a)
        XCTAssertNil(model.chosen, "a second tap takes it back")
        model.tap(a)
        model.tap(b)
        XCTAssertEqual(model.chosen, b, "another word instead")
        model.tap(meaning(of: a))
        XCTAssertEqual([model.misses, model.wrong.count, model.found.count], [1, 2, 0])
        world.wait(30)
        for card in model.words {
            model.tap(meaning(of: card))
            model.tap(card)
            model.tap(card)
        }
        guard case .result(let outcome) = model.screen else { return XCTFail() }
        XCTAssertEqual([outcome.seconds, Double(outcome.misses)], [30, 1])
        XCTAssertEqual(Set(outcome.missed), [a.word, b.word])
        XCTAssertTrue(outcome.isBest)
        XCTAssertEqual([app.bestPairs, 30], [30, 30])
        XCTAssertEqual(app.results.first?.wording, "30 seconds")
        XCTAssertEqual(app.learner.level.answers, 0, "a game says nothing about the level")

        model.again()
        XCTAssertEqual(model.screen, .preparing)
        await model.start()
        model.tap(model.meanings[0])
        model.pair(model.words[0], model.meanings.first { $0.word == model.words[0].word }!)
        XCTAssertEqual([model.misses, model.found.count], [0, 1], "a card that is dragged does not count with the chosen one")
        model.pair(model.words[0], model.words[1])
        world.wait(40)
        for card in model.words { model.tap(card); model.tap(meaning(of: card)) }
        guard case .result(let second) = model.screen else { return XCTFail() }
        XCTAssertEqual(second.best, 30)
        XCTAssertFalse(second.isBest)
        model.tap(a)
        XCTAssertNil(model.chosen, "the game is over")
    }

    func testMeaningsCannotBeTakenForOneAnother() throws {
        let learner = makeLearner()
        for seed in 1...40 as ClosedRange<UInt64> {
            let pairs = PairsModel.pairs(learner, Words.maker, seed: seed)
            XCTAssertEqual(pairs.count, PairsModel.size)
            for (i, one) in pairs.enumerated() { for other in pairs.dropFirst(i + 1) { XCTAssertFalse(Words.maker.areClose(one.word, other.word)) } }
        }
    }

    /// What is still to be checked must not be shown with its meaning.
    func testOnlyWordsThatNeedNoCheck() async throws {
        let app = try World(self).open()
        app.add(Words.picker.words.enumerated().filter { $0.offset % 900 == 0 }.map { answer(Words.lexicon.text($0.element), .meaning, Words.lexicon.difficulty($0.element) < 1, day(0)) })
        app.teach(Words.id("obdurate"))
        for seed in 1...20 as ClosedRange<UInt64> {
            let pairs = PairsModel.pairs(app.learner, Words.maker, seed: seed)
            XCTAssertEqual(pairs.count, PairsModel.size)
            XCTAssertTrue(pairs.allSatisfy { app.learner.cards[$0.word] != nil || app.learner.status(of: $0.word).isDone })
            XCTAssertTrue(pairs.contains { $0.word == Words.id("obdurate") })
        }
    }

    func testNothingToPlayWith() async throws {
        let app = try World(self).open()
        var settings = Settings()
        settings.tiers = []
        app.change(settings)
        let model = PairsModel(app: app)
        await model.start()
        XCTAssertEqual(model.screen, .nothing)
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

    private func answerQuestions(_ model: LevelTestModel, _ isRight: (Int) -> Bool) async -> [Kind] {
        var kinds: [Kind] = []
        while case .question(let question) = model.screen {
            question.answer(right: isRight(kinds.count))
            kinds.append(question.question.kind)
            await model.next()
        }
        return kinds
    }

    func testTheQuickTest() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        XCTAssertEqual(model.length, .full, "the comprehensive one, unless the user wants it quick")
        model.length = .short
        XCTAssertEqual([model.place, "\(model.progress)", "\(model.canGoOn)"], ["", "0.0", "false"])
        await model.start()
        XCTAssertEqual(model.place, "Page 1 of 8")
        XCTAssertNil(model.level, "nothing to show yet")
        XCTAssertEqual([model.pageTask, model.pageButton], ["Tap the words you know", "I know none of these"])
        model.tap(3)
        XCTAssertEqual(model.pageButton, "I know this one")
        model.tap(4)
        XCTAssertEqual(model.pageButton, "I know these 2")
        model.tap(4)
        model.tap(3)
        model.tap(99)
        XCTAssertEqual(model.tapped, [], "a second tap takes the mark back")
        await takePages(model, world)
        let result = try XCTUnwrap(result(model))
        XCTAssertEqual(app.learner.level.answers, 8 * LevelTest.size)
        XCTAssertEqual(result.level.known, app.learner.level.known, accuracy: 0.02 * Double(result.level.total))
        XCTAssertLessThan(result.after.left, result.before.left)
        XCTAssertEqual(result.headline, "Level \(result.level.grade) of 100")
        XCTAssertTrue(result.size.contains("of all 83,") && result.range.contains("Nine times out of ten"), result.size)
        XCTAssertNil(result.comprehension)
        XCTAssertEqual(result.honesty, "You said you know none of the 16 made-up words.")
        XCTAssertTrue(result.gaps.contains("fewer than before"))
        XCTAssertGreaterThan(result.comparison.common, 4000)
        XCTAssertEqual(app.results.first?.kindOfTest, .level)
        XCTAssertTrue(app.results.first?.wording.hasSuffix(" words") ?? false)
        XCTAssertEqual(try app.store.answers().first?.seconds, 2, "the time of a page is shared by its words")

        // and on to the questions
        XCTAssertTrue(model.canGoOn)
        await model.goOn()
        XCTAssertEqual(model.place, "Question 1")
        let asked = await answerQuestions(model) { $0 % 4 == 0 }
        XCTAssertTrue(LevelTest.Length.full.fewest...LevelTest.Length.full.most ~= asked.count)
        let full = try XCTUnwrap(self.result(model))
        XCTAssertFalse(model.canGoOn)
        XCTAssertLessThan(full.level.known, result.level.known)
        await model.finishPage()
        model.tap(0)
        XCTAssertEqual(app.results.count, 2)
    }

    func testTheTestInSentences() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        model.length = .sentences
        await model.start()
        XCTAssertEqual(model.place, "Page 1 of 9")
        XCTAssertEqual([model.pageTask, model.pageButton], ["Tap the words you don't know", "I know all of these"])
        XCTAssertEqual(model.progress, 0)
        model.tap(0)
        XCTAssertEqual(model.pageButton, "I know the rest")
        model.tap(0)
        var claims = 0
        while case .sentences(let sentences) = model.screen {
            XCTAssertEqual(sentences.count, 6)
            for (place, sentence) in sentences.enumerated() {
                let id = Words.lexicon.lookUp(sentence.word)
                if id.map({ Words.lexicon.difficulty(Words.lexicon.head($0)) < -1 }) ?? false { claims += 1 } else { model.tap(place) }
            }
            world.wait(12)
            await model.finishPage()
        }
        XCTAssertEqual([model.place, "\(model.progress)"], ["Question 1 of 10", "\(9.0 / 19)"])
        XCTAssertNil(model.level)
        XCTAssertNil(model.momentum)
        var asked = 0, moves = 0
        while case .question(let question) = model.screen {
            XCTAssertNotEqual(question.question.kind, .fillTheGap, "its sentence was just seen")
            world.wait(4)
            question.answer(right: asked != 3)
            asked += 1
            XCTAssertNotNil(model.level)
            moves += model.momentum == nil ? 0 : 1
            await model.next()
        }
        XCTAssertEqual(asked, 10)
        XCTAssertGreaterThan(moves, 0, "right answers only confirm what was said, but the wrong one can be seen to move the level")
        let result = try XCTUnwrap(result(model))
        XCTAssertGreaterThan(claims, 10)
        XCTAssertEqual(result.checks, .init(right: 9, asked: 10))
        XCTAssertTrue(result.comprehension?.contains("9 of 10 right") ?? false)
        XCTAssertNil(result.missedTop)
        XCTAssertEqual(result.honesty, "You said you know none of the 9 made-up words.")
        XCTAssertEqual(try app.store.answers().filter { $0.kind == .claim }.count, 45)
        // the ten questions belong to the pages, also when the app is opened again
        let again = try world.open().learner.level
        XCTAssertEqual(again.known, result.level.known, accuracy: 0.02 * Double(Words.bank.total))
        XCTAssertEqual(again.margin, result.level.margin, accuracy: 0.01)
        XCTAssertTrue(model.canGoOn)
        await model.goOn()
        XCTAssertEqual(model.place, "Question 1")
        XCTAssertFalse(model.canGoOn)
    }

    func testTheCompleteTest() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        await model.start()
        XCTAssertEqual(model.place, "Page 1 of 2")
        await takePages(model, world, limit: 1)
        XCTAssertEqual([model.place, "\(model.progress)"], ["Question 1", "0.0"])
        guard case .question(let first) = model.screen else { return XCTFail() }
        first.answer(right: true)
        let level = try XCTUnwrap(model.level), margin = level.margin
        await model.next()
        XCTAssertGreaterThan(model.progress, 0)
        XCTAssertNil(model.momentum)
        let kinds = await answerQuestions(model) { $0 % 2 == 0 }
        XCTAssertGreaterThan(kinds.count { $0 == .fillTheGap }, 8, "in sentences")
        XCTAssertGreaterThan(Set(kinds).count, 3, "\(kinds)")
        let result = try XCTUnwrap(result(model))
        XCTAssertLessThan(result.level.margin, margin, "each answer makes it more exact")
        XCTAssertEqual(result.alone.asked + result.inSentences.asked, kinds.count + 1)
        XCTAssertTrue(result.comprehension?.contains("Words in a sentence: \(result.inSentences.right) of \(result.inSentences.asked)") ?? false)
        XCTAssertEqual(app.learner.level.known, result.level.known)
        XCTAssertEqual(try world.open().learner.level.known, result.level.known, accuracy: 0.03 * Double(result.level.total), "opened again, the answers say the same")
        XCTAssertEqual(app.learner.testedFamilies, kinds.count + 1)
        XCTAssertFalse(LevelResult.top.isEmpty)
        XCTAssertNil(result.missedTop)
        func why(_ madeUp: Int) -> String? {
            LevelResult(level: result.level, comparison: result.comparison, before: result.before, after: result.after, madeUpClaimed: madeUp, madeUpAsked: 4, alone: .init(right: 20, asked: 20), inSentences: .init(right: 20, asked: 20), isPerfect: false).missedTop
        }
        XCTAssertTrue(why(0)?.contains("did not know") ?? false)
        XCTAssertTrue(why(1)?.contains("made-up") ?? false)
    }

    func testTappingTooFreely() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        model.length = .short
        await model.start()
        await takePages(model, world, limit: 99, careless: true)
        let result = try XCTUnwrap(result(model))
        XCTAssertTrue(result.honesty.contains("You said you know 16 of the 16 made-up words"), result.honesty)
        XCTAssertGreaterThan(app.learner.level.falseClaims, 0.4)
        let nothing = LevelResult(level: result.level, comparison: result.comparison, before: result.after, after: result.after, madeUpClaimed: 0, madeUpAsked: 0, alone: .init(), inSentences: .init(), isPerfect: false)
        XCTAssertTrue(nothing.gaps.hasSuffix("check or learn."))
    }

    func testASecondTestAsksOtherWords() async throws {
        let world = World(self), app = try world.open(), first = LevelTestModel(app: app)
        first.length = .short
        await first.start()
        await takePages(first, world)
        let seen = Set(app.learner.records.keys), second = LevelTestModel(app: app)
        second.length = .full
        await second.start()
        while let words = page(second) {
            XCTAssertTrue(seen.isDisjoint(with: words.compactMap(Words.lexicon.number)))
            for (place, word) in words.enumerated() where Words.lexicon.number(of: word).map({ Words.lexicon.difficulty($0) < 0 }) ?? false { second.tap(place) }
            await second.finishPage()
        }
        // the same person: what was tapped and what is answered fit together
        while case .question(let question) = second.screen {
            question.answer(right: Words.lexicon.difficulty(question.question.word) < 0)
            await second.next()
        }
        XCTAssertNotNil(result(second))
        XCTAssertLessThan(app.learner.level.margin, 0.06, "as exact as the first test, though it measured anew")
    }

    /// The level that a test finds is the level of the app, however much was answered before, and it stays when the app is opened again.
    /// Everything right means every word: 100, also when the app is opened again, until the first mistake.
    func testAPerfectTestIsLevelOneHundred() async throws {
        let world = World(self), app = try world.open(), model = LevelTestModel(app: app)
        await model.start()
        while let words = page(model) {
            for (place, word) in words.enumerated() where Words.lexicon.number(of: word) != nil { model.tap(place) }
            await model.finishPage()
        }
        world.wait(60)
        _ = await answerQuestions(model) { _ in true }
        XCTAssertTrue(model.momentum?.hasSuffix(" in a row: harder words now") ?? false, model.momentum ?? "")
        let result = try XCTUnwrap(result(model))
        XCTAssertEqual(result.headline, "Level 100 of 100")
        XCTAssertTrue(result.size.contains("you know all 83,284 word families"), result.size)
        XCTAssertEqual(app.learner.grade(app.now), 100)
        XCTAssertEqual(try world.open().learner.grade(app.now), 100, "opened again")
        world.wait(60)
        app.add(answer("obdurate", .meaning, false, app.now))
        XCTAssertLessThan(app.learner.grade(app.now), 100)
        XCTAssertLessThan(try world.open().learner.grade(app.now), 100)
    }

    /// A Quick test counts by its pages. Another test that was only begun must not take them away when the app is opened again.
    func testATestThatWasLeftDoesNotSpoilTheOneBefore() async throws {
        let world = World(self), app = try world.open(), quick = LevelTestModel(app: app)
        quick.length = .short
        await quick.start()
        world.wait(5)
        await takePages(quick, world, limit: -3)
        let before = try world.open().learner.level.known
        XCTAssertEqual(before, app.learner.level.known, accuracy: 0.02 * Double(Words.bank.total))
        world.wait(3600)
        let left = LevelTestModel(app: app)
        await left.start()
        world.wait(5)
        await takePages(left, world, limit: -3)
        guard case .question(let question) = left.screen else { return XCTFail() }
        question.answer(right: Words.lexicon.difficulty(question.question.word) < -3)
        let live = app.learner.level, again = try world.open().learner.level
        XCTAssertEqual(again.known, live.known, accuracy: 0.03 * Double(Words.bank.total), "opened again, the same")
        XCTAssertLessThan(again.margin, 1.5 * live.margin)
    }

    func testATestAfterManyAnswers() async throws {
        let world = World(self), app = try world.open()
        var random = SeededGenerator(seed: 3)
        app.add(Words.picker.sample(600, &random).map { answer(Words.lexicon.text($0), .meaning, Words.lexicon.difficulty($0) < -1, world.now) })
        XCTAssertNil(try app.store.lastLevelTest())
        let old = app.learner.level, edition = app.learner.edition, start = world.now, model = LevelTestModel(app: app)
        world.wait(60)
        await model.start()
        await takePages(model, world, limit: 1.5)
        while case .question(let question) = model.screen {
            world.wait(5)
            question.answer(right: Words.lexicon.difficulty(question.question.word) < 1.5)
            await model.next()
        }
        let result = try XCTUnwrap(result(model)), total = Double(old.total)
        XCTAssertGreaterThan(app.learner.edition, edition)
        XCTAssertGreaterThan(result.level.known, old.known + 0.1 * total, "from \(old.exactGrade) to \(result.level.exactGrade)")
        XCTAssertEqual(try XCTUnwrap(app.store.lastLevelTest()).start.timeIntervalSince(start), 60, accuracy: 0.01)
        XCTAssertEqual(try world.open().learner.level.known, result.level.known, accuracy: 0.03 * total, "opened again, the answers say the same")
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
