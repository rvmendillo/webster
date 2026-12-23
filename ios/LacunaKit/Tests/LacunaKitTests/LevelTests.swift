import XCTest
@testable import LacunaKit

final class LevelTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }

    private func question(_ difficulty: Double, _ right: Bool, field: Int = 0) -> Evidence { .question(difficulty: difficulty, field: field, right: right, luck: 0.3, claimed: false) }

    func testRightAnswersRaiseTheLevel() {
        let model = LevelModel(bank: Words.bank), start = model.level()
        XCTAssertEqual(start.answers, 0)
        XCTAssertEqual(start.total, Words.bank.total)
        var up = model, down = model
        for difficulty in stride(from: -1.0, through: 3, by: 0.5) {
            up.add(question(difficulty, true))
            down.add(question(difficulty, false))
        }
        XCTAssertGreaterThan(up.level().known, start.known)
        XCTAssertLessThan(down.level().known, start.known)
        XCTAssertLessThan(up.level().margin, start.margin, "answers narrow the range")
        for level in [start, up.level(), down.level()] {
            XCTAssertTrue(0 <= level.low && level.low <= level.known && level.known <= level.high && level.high <= Double(level.total))
        }
    }

    func testTheChanceFallsWithDifficulty() {
        let level = LevelModel(bank: Words.bank, evidence: [question(0, true), question(1, true), question(3, false)]).level()
        let chances = stride(from: -12.0, through: 9, by: 0.25).map { level.chance(difficulty: $0, field: 0) }
        XCTAssertEqual(chances, chances.sorted(by: >))
        XCTAssertGreaterThan(chances[0], 0.99)
        XCTAssertLessThan(chances.last!, 0.05)
        XCTAssertGreaterThan(level.chance(of: Words.id("house"), in: lexicon), level.chance(of: Words.id("obdurate"), in: lexicon))
    }

    func testClaimingMadeUpWordsLowersTheResult() {
        var honest = LevelModel(bank: Words.bank), careless = honest
        for difficulty in stride(from: -1.0, through: 3, by: 0.4) {
            honest.add(.claim(difficulty: difficulty, field: 0, known: true))
            careless.add(.claim(difficulty: difficulty, field: 0, known: true))
        }
        for _ in 0..<6 {
            honest.add(.madeUp(claimed: false))
            careless.add(.madeUp(claimed: true))
        }
        XCTAssertGreaterThan(honest.level().known, careless.level().known + 3000)
        XCTAssertGreaterThan(careless.level().falseClaims, 0.4)
        XCTAssertLessThan(honest.level().falseClaims, 0.1)
        // a claim that was checked at once counts for more
        var checked = honest, failed = honest
        checked.add(.question(difficulty: 2, field: 0, right: true, luck: 0.3, claimed: true))
        failed.add(.question(difficulty: 2, field: 0, right: false, luck: 0.3, claimed: true))
        XCTAssertGreaterThan(checked.level().known, failed.level().known)
    }

    func testASubjectHasItsOwnLevel() {
        let evidence = (0..<14).map { question(2.5, true, field: 1) + question(2.5, $0 % 3 == 0, field: 2) }.flatMap { $0 }
        let level = LevelModel(bank: Words.bank, evidence: evidence).level()
        XCTAssertGreaterThan(level.offsets[1] ?? 0, 0.2)
        XCTAssertLessThan(level.offsets[2] ?? 0, 0)
        XCTAssertGreaterThan(level.chance(difficulty: 2.5, field: 1), level.chance(difficulty: 2.5, field: 5))
        // the same subject, had its answers been those of the other one
        let turned = LevelModel(bank: Words.bank, evidence: (0..<14).map { question(2.5, true, field: 2) + question(2.5, $0 % 3 == 0, field: 1) }.flatMap { $0 }).level()
        XCTAssertGreaterThan(level.share(ofField: 1, in: Words.bank), turned.share(ofField: 1, in: Words.bank))
    }

    func testManyAnswersAreCountedFastAndTheSame() {
        var random = SeededGenerator(seed: 3), one = LevelModel(bank: Words.bank), evidence: [Evidence] = []
        for _ in 0..<300 {
            let difficulty = Double.random(in: -3...4, using: &random)
            let e: Evidence = Bool.random(using: &random) ? question(difficulty, difficulty < 1, field: Int.random(in: 0..<5, using: &random)) : .claim(difficulty: difficulty, field: 3, known: difficulty < 1.2)
            evidence.append(e)
            one.add(e)
        }
        let all = LevelModel(bank: Words.bank, evidence: evidence)
        XCTAssertEqual(all.answers, one.answers)
        XCTAssertEqual(all.level().known, one.level().known, accuracy: 250, "rounding the difficulty changes next to nothing")
        let start = Date()
        _ = LevelModel(bank: Words.bank, evidence: (0..<20).flatMap { _ in evidence }).level()
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testLikelyAbilitiesFollowTheAnswers() {
        var random = SeededGenerator(seed: 1), model = LevelModel(bank: Words.bank)
        for _ in 0..<12 { model.add(question(2, true)); model.add(question(4.5, false)) }
        let drawn = (0..<100).map { _ in model.likelyAbility(&random) }
        XCTAssertGreaterThan(drawn.sorted()[5], 0, "nearly always between the words that were known and those that were not")
        XCTAssertGreaterThan(Set(drawn).count, 5)
    }

    // MARK: the test

    private func take(seed: UInt64, _ length: LevelTest.Length = .short, claimsMadeUp: Bool = false, checksRight: Bool = true, _ knows: (WordID) -> Bool) -> LevelTest {
        var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, canCheck: { $0 % 5 != 0 }, seed: seed), seen = Set<WordID>(), tapped = Set<WordID>()
        var last = Double.infinity
        while let step = test.step {
            switch step {
            case .page(let entries):
                XCTAssertEqual(entries.count, LevelTest.size)
                XCTAssertEqual(entries.count { $0.word == nil }, LevelTest.madeUp)
                let known = Set(entries.indices.filter { entries[$0].word.map(knows) ?? claimsMadeUp })
                for (i, entry) in entries.enumerated() {
                    guard let id = entry.word else { continue }
                    XCTAssertTrue(seen.insert(id).inserted, "no word twice")
                    XCTAssertEqual(entry.text, lexicon.text(id))
                    if known.contains(i) { tapped.insert(id) }
                }
                test.answer(known: known)
            case .check(let id):
                XCTAssertTrue(tapped.contains(id) && id % 5 != 0, "only words that were tapped, and that can be asked")
                XCTAssertLessThanOrEqual(lexicon.difficulty(id), last, "the hardest first")
                last = lexicon.difficulty(id)
                test.answer(right: checksRight)
            }
        }
        XCTAssertEqual(test.pagesDone, LevelTest.pages)
        XCTAssertEqual(test.madeUpAsked, LevelTest.pages * LevelTest.madeUp)
        // nothing is asked after the end
        let answers = test.model.answers
        test.answer(known: [0])
        test.answer(right: true)
        XCTAssertEqual(test.model.answers, answers)
        return test
    }

    func testTheTestFindsTheLevel() {
        for (seed, limit) in [(1, -6.0), (2, -1.0), (3, 1.0), (4, 3.0)] as [(UInt64, Double)] {
            for length in LevelTest.Length.allCases {
                let test = take(seed: seed, length) { Words.lexicon.difficulty($0) < limit }
                let truth = (1...lexicon.count).filter { lexicon.isHead($0) && lexicon.tier($0) == .core && lexicon.difficulty($0) < limit }.count
                XCTAssertEqual(test.model.level().known, Double(truth), accuracy: 0.06 * Double(Words.bank.total), "\(limit) \(length)")
                XCTAssertEqual(test.checksDone, length == .full ? LevelTest.checks : 0)
                XCTAssertEqual(test.checksPassed, test.checksDone)
            }
        }
    }

    func testAShortTestCanGoOn() {
        var test = take(seed: 7) { Words.lexicon.difficulty($0) < 0 }
        let before = test.model.level()
        test.askMeanings()
        XCTAssertEqual(test.waiting.count, LevelTest.checks)
        while case .check = test.step { test.answer(right: false) }
        XCTAssertLessThan(test.model.level().known, before.known, "none of the tapped words was really known")
        XCTAssertEqual(test.checksPassed, 0)
        test.askMeanings()
        XCTAssertNil(test.step, "only once")
        for length in LevelTest.Length.allCases { XCTAssertFalse(length.title.isEmpty || length.summary.isEmpty || length.id.isEmpty) }
    }

    func testNobodyKnowsEverything() {
        let nothing = take(seed: 4) { _ in false }, all = take(seed: 5) { _ in true }
        let boaster = take(seed: 6, claimsMadeUp: true) { _ in true }, caught = take(seed: 6, .full, claimsMadeUp: true, checksRight: false) { _ in true }
        let total = Double(Words.bank.total)
        XCTAssertLessThan(nothing.model.level().known, 0.05 * total)
        XCTAssertGreaterThan(all.model.level().known, 0.9 * total)
        XCTAssertEqual(boaster.madeUpClaimed, boaster.madeUpAsked)
        XCTAssertLessThan(boaster.model.level().known, 0.6 * all.model.level().known, "saying yes to everything does not help")
        XCTAssertGreaterThan(boaster.model.level().margin, all.model.level().margin, "and says little")
        XCTAssertLessThan(caught.model.level().known, boaster.model.level().known)
        XCTAssertEqual(nothing.checksDone, 0)
    }

    func testTheNextPageComesFast() {
        var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: .short, canCheck: { _ in true }, seed: 9)
        let start = Date()
        for _ in 0..<5 { test.answer(known: [0, 3, 5]) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 5, 0.1 * slowness)
    }

    func testAnEmptyDictionaryEndsTheTest() {
        let test = LevelTest(model: LevelModel(bank: Words.bank), picker: WordPicker(lexicon, tiers: []), length: .full, canCheck: { _ in true }, seed: 1)
        XCTAssertNil(test.step)
    }

    func testFieldTest() {
        let level = LevelModel(bank: Words.bank).level(), picker = WordPicker(lexicon, field: 2)
        let words = FieldTest.words(level: level, picker: picker, excluding: [Words.id("bread")], canAsk: { _ in true }, seed: 1)
        XCTAssertEqual(words.count, FieldTest.length)
        XCTAssertEqual(Set(words).count, words.count)
        XCTAssertTrue(words.allSatisfy { lexicon.field($0) == 2 && lexicon.hasKnownField($0) && $0 != Words.id("bread") })
        let difficulties = words.map(lexicon.difficulty)
        XCTAssertGreaterThan(difficulties.max()! - difficulties.min()!, 3, "from easy to hard")
        XCTAssertEqual(FieldTest.words(level: level, picker: picker, excluding: [], canAsk: { _ in false }, seed: 1), [])
    }

    func testAuditScore() {
        let score = Audit.score(right: 30, wrong: 0, asked: 50)
        XCTAssertEqual(score.share, 0.6, accuracy: 1e-9)
        XCTAssertTrue(score.low > 0.47 && score.low < 0.5 && score.high > 0.69 && score.high < 0.72, "\(score)")
        XCTAssertEqual(Audit.score(right: 30, wrong: 15, asked: 50).share, 0.5, accuracy: 1e-9, "guessing is taken off")
        XCTAssertGreaterThan(Audit.score(right: 35, wrong: 15, asked: 50).high - Audit.score(right: 35, wrong: 15, asked: 50).low, score.high - score.low)
        XCTAssertEqual(Audit.score(right: 5, wrong: 45, asked: 50).share, 0)
        XCTAssertEqual(Audit.score(right: 50, wrong: 0, asked: 50).high, 1)
        XCTAssertEqual(Audit.score(right: 0, wrong: 0, asked: 0), Audit.Score(share: 0, low: 0, high: 1))
    }

    // MARK: choosing words

    func testPickingWords() {
        var random = SeededGenerator(seed: 1)
        for difficulty in [-13.0, -2, 0, 3, 99] {
            let id = Words.picker.word(near: difficulty, &random, where: { _ in true })!
            XCTAssertTrue(lexicon.isHead(id) && lexicon.tier(id) == .core && !lexicon.isOffensive(id))
            if abs(difficulty) < 5 { XCTAssertEqual(lexicon.difficulty(id), difficulty, accuracy: 0.1) }
        }
        XCTAssertEqual(Words.picker.word(near: 0, &random, where: { $0 == Words.id("obdurate") }), Words.id("obdurate"), "the search widens")
        XCTAssertNil(Words.picker.word(near: 0, &random, where: { _ in false }))
        let sample = Words.picker.sample(200, &random)
        XCTAssertEqual(Set(sample).count, 200)
        XCTAssertEqual(WordPicker(lexicon, tiers: []).sample(5, &random), [])
        let few = WordPicker(lexicon, field: 8)
        XCTAssertEqual(few.sample(100, &random, where: { $0 % 2 == 0 }).filter { $0 % 2 == 1 }, [])
        XCTAssertGreaterThan(WordPicker(lexicon, offensive: true).words.count, Words.picker.words.count)
    }

    func testTheThresholdRisesWhenChecksFail() {
        var threshold = AssumedThreshold()
        XCTAssertEqual(threshold.value, 0.95)
        for i in 0..<60 { threshold.add(i % 20 != 0) }
        XCTAssertEqual(threshold.value, 0.95, "one miss in twenty is what 95% means")
        for i in 0..<30 { threshold.add(i % 4 != 0) }
        XCTAssertEqual(threshold.value, 0.97)
        for i in 0..<400 { threshold.add(i % 3 != 0) }
        XCTAssertEqual(threshold.value, 0.99, "the last step")
        XCTAssertEqual(AssumedThreshold.chance(ofAtLeast: 0, in: 10, rate: 0.1), 1)
        XCTAssertEqual(AssumedThreshold.chance(ofAtLeast: 1, in: 10, rate: 0.1), 1 - pow(0.9, 10), accuracy: 1e-12)
    }

    func testRandomnessCanBeRepeated() throws {
        var a = SeededGenerator(seed: 5), b = SeededGenerator(seed: 5), c = SeededGenerator(seed: 6)
        let first = (0..<5).map { _ in a.next() }
        XCTAssertEqual(first, (0..<5).map { _ in b.next() })
        XCTAssertNotEqual(first, (0..<5).map { _ in c.next() })
        var copy = try JSONDecoder().decode(SeededGenerator.self, from: JSONEncoder().encode(a))
        XCTAssertEqual(copy.next(), a.next())
    }
}

private func + (a: Evidence, b: Evidence) -> [Evidence] { [a, b] }

/// Unoptimised code with coverage counters is slower than what ships.
let slowness: Double = {
    #if DEBUG
    12
    #else
    1
    #endif
}()
