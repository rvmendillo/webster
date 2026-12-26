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

    /// Before a test, everything answered so far fades to the weight of a few answers. An app that is opened later comes to the same.
    func testOldAnswersFadeBeforeATest() {
        var random = SeededGenerator(seed: 5)
        func answers(_ count: Int, limit: Double) -> [Evidence] {
            (0..<count).map { _ in
                let difficulty = (Double.random(in: -4...5, using: &random) * 10).rounded() / 10
                return question(difficulty, difficulty < limit, field: 3)
            }
        }
        let old = answers(600, limit: 0), new = answers(40, limit: 2)
        var faded = LevelModel(bank: Words.bank, evidence: old)
        let before = faded.level()
        faded.fade()
        let after = faded.level()
        XCTAssertEqual(after.ability, before.ability, accuracy: 0.8, "still the same person")
        XCTAssertGreaterThan(after.margin, before.margin, "but less is taken for certain")
        XCTAssertEqual(after.answers, 600)
        faded.fade()
        XCTAssertEqual(faded.level().known, after.known, accuracy: 1, "a second time changes nothing")
        for e in new { faded.add(e) }
        let opened = LevelModel(bank: Words.bank, older: old, evidence: new)
        XCTAssertEqual(opened.answers, faded.answers)
        XCTAssertEqual(opened.level().known, faded.level().known, accuracy: 0.01 * Double(Words.bank.total))
        XCTAssertGreaterThan(opened.level().known, LevelModel(bank: Words.bank, evidence: old + new).level().known, "someone who learned a lot is seen to have")
    }

    func testLikelyAbilitiesFollowTheAnswers() {
        var random = SeededGenerator(seed: 1), model = LevelModel(bank: Words.bank)
        for _ in 0..<12 { model.add(question(2, true)); model.add(question(4.5, false)) }
        let drawn = (0..<100).map { _ in model.likelyAbility(&random) }
        XCTAssertGreaterThan(drawn.sorted()[5], 0, "nearly always between the words that were known and those that were not")
        XCTAssertGreaterThan(Set(drawn).count, 5)
    }

    // MARK: the test

    private func take(seed: UInt64, _ length: LevelTest.Length = .short, claimsMadeUp: Bool = false, goesOn: Bool = false, right: ((WordID) -> Bool)? = nil, _ knows: (WordID) -> Bool) -> LevelTest {
        var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, kind: { id, kinds in id % 5 == 0 ? nil : kinds[0] }, sentence: Words.maker.sentence, seed: seed), seen = Set<WordID>()
        while true {
            if test.step == nil, goesOn { test.goOn() }
            guard let step = test.step else { break }
            switch step {
            case .page(let entries):
                XCTAssertEqual(entries.count, length.size)
                XCTAssertEqual(entries.count { $0.word == nil }, length.madeUp)
                XCTAssertEqual(entries.count { $0.sentence != nil }, length == .sentences ? length.size : 0)
                for entry in entries {
                    guard let id = entry.word else { continue }
                    XCTAssertTrue(seen.insert(id).inserted, "no word twice")
                    XCTAssertEqual(entry.text, lexicon.text(id))
                }
                test.answer(right: true) // not a question
                test.answer(known: Set(entries.indices.filter { entries[$0].word.map(knows) ?? claimsMadeUp }))
            case .question(let id, let kind):
                XCTAssertFalse(id % 5 == 0, "only words that can be asked")
                if test.checks.asked < test.checksPlanned { // a word that was said to be known
                    XCTAssertTrue(seen.contains(id) && knows(id))
                    XCTAssertEqual(kind, .meaning)
                    test.answer(right: right?(id) ?? true)
                    continue
                }
                XCTAssertTrue(seen.insert(id).inserted, "no word twice")
                XCTAssertEqual(kind, LevelTest.mix[test.asked % LevelTest.mix.count][0])
                test.answer(known: [0]) // not a page
                if let right { test.answer(right: right(id)) } else { test.answer(right: knows(id)) }
            }
        }
        XCTAssertEqual(test.pagesDone, length.pages)
        XCTAssertEqual(test.madeUpAsked, length.pages * length.madeUp)
        // nothing is asked after the end
        let answers = test.model.answers
        test.answer(known: [0])
        test.answer(right: true)
        test.goOn()
        if goesOn || length == .full { XCTAssertEqual(test.model.answers, answers) }
        return test
    }

    func testTheTestFindsTheLevel() {
        for (seed, limit) in [(1, -6.0), (2, -1.0), (3, 1.0), (4, 3.0)] as [(UInt64, Double)] {
            for length in LevelTest.Length.allCases {
                let test = take(seed: seed, length) { Words.lexicon.difficulty($0) < limit }
                let truth = lexicon.ids.filter { lexicon.isHead($0) && lexicon.difficulty($0) < limit }.count
                XCTAssertEqual(test.level.known, Double(truth), accuracy: 0.08 * Double(Words.bank.total), "nobody knows words up to a line and none beyond it, so the fit is loose: \(limit) \(length)")
                if length == .short || length == .sentences { XCTAssertEqual(test.asked, 0) } else { XCTAssertTrue(length.fewest...length.most ~= test.asked, "\(test.asked)") }
            }
        }
    }

    /// Half of the questions are about words in sentences, and the words get as hard as the person can take.
    func testTheQuestionsFollowThePerson() {
        var hardest: [Double] = []
        for limit in [-3.0, 2.5] {
            var asked: [WordID] = []
            let test = take(seed: 11, .full, right: { asked.append($0); return Words.lexicon.difficulty($0) < limit }) { Words.lexicon.difficulty($0) < limit }
            XCTAssertEqual(test.inSentences.asked, test.asked / 2)
            XCTAssertEqual(test.right, asked.count { lexicon.difficulty($0) < limit })
            XCTAssertEqual(test.progress, Double(test.asked) / Double(LevelTest.Length.full.most))
            let late = asked.suffix(20).map(lexicon.difficulty).sorted()
            XCTAssertEqual(late[10], limit, accuracy: 1.2, "close to the edge of what is known")
            hardest.append(late[10])
        }
        XCTAssertLessThan(hardest[0], hardest[1])
    }

    /// Every set takes part: old and rare words are asked too.
    func testEveryWordCanBeDrawn() {
        XCTAssertEqual(Words.bank.total, lexicon.ids.count { lexicon.isHead($0) })
        XCTAssertEqual(WordPicker(lexicon, offensive: true).words.count, Words.bank.total)
        var sets = Set<Tier>()
        for seed in 1...3 as ClosedRange<UInt64> { _ = take(seed: seed, .full, right: { sets.insert(Words.lexicon.tier($0)); return $0 % 2 == 0 }) { Words.lexicon.difficulty($0) < 2.5 } }
        XCTAssertEqual(sets, Set(Tier.allCases))
    }

    /// Someone with a thousand answers behind them takes the test. Right answers must raise the level where they can see it.
    /// Right answers one after another lead to the hardest words and to the top, whatever was answered before. One mistake is enough to miss 100.
    func testEverythingRightMeansEveryWord() {
        let limit = Words.lexicon.ids.lazy.filter { Words.lexicon.isHead($0) }.map(Words.lexicon.difficulty).sorted()[Words.bank.total * 95 / 100]
        for old in [0, 600] {
            let history = Words.picker.words.shuffled(using: &Self.random).prefix(old).map { question(lexicon.difficulty($0), lexicon.difficulty($0) < -1) }
            for mistake in [nil, 30] as [Int?] {
                var test = LevelTest(model: LevelModel(bank: Words.bank, evidence: history), picker: Words.picker, length: .full, kind: { _, kinds in kinds[0] }, seed: 3), hardest = 0.0, levels: [Double] = []
                while let step = test.step {
                    switch step {
                    case .page(let entries): test.answer(known: Set(entries.indices.filter { entries[$0].word != nil }))
                    case .question(let id, _):
                        hardest = max(hardest, lexicon.difficulty(id))
                        test.answer(right: test.asked != mistake)
                        levels.append(test.level.known)
                    }
                }
                XCTAssertGreaterThan(hardest, limit, "among the hardest words of all")
                XCTAssertGreaterThan(test.level.known, 0.97 * Double(Words.bank.total))
                XCTAssertEqual(test.isPerfect, mistake == nil)
                XCTAssertGreaterThan(levels[9] - levels[0], 0.05 * Double(Words.bank.total) * (old == 0 ? 0.2 : 1), "ten right answers can be seen")
            }
        }
    }

    private nonisolated(unsafe) static var random = SeededGenerator(seed: 8)

    func testALongHistoryDoesNotHoldTheLevelBack() {
        var random = SeededGenerator(seed: 6)
        let history = LevelModel(bank: Words.bank, evidence: (0..<1000).map { _ in
            let difficulty = Double.random(in: -3...4, using: &random)
            return question(difficulty, difficulty < 0)
        })
        for right in [true, false] {
            var test = LevelTest(model: history, picker: Words.picker, length: .full, kind: { _, kinds in kinds[0] }, seed: 12)
            while case .page(let entries) = test.step { test.answer(known: Set(entries.indices.filter { entries[$0].word.map { lexicon.difficulty($0) < 0 } ?? false })) }
            let start = test.level
            var shown = [start.exactGrade]
            for _ in 0..<10 {
                test.answer(right: right)
                shown.append(test.level.exactGrade)
            }
            let moved = 100 * (test.level.known - start.known) / Double(start.total)
            if right { XCTAssertGreaterThan(moved, 3, "\(shown)") } else { XCTAssertLessThan(moved, -3, "\(shown)") }
            XCTAssertGreaterThanOrEqual(Set(shown).count, 9, "nearly every answer can be seen: \(shown)")
        }
    }

    // MARK: words in sentences

    func testSentencesToShow() throws {
        let maker = Words.maker
        let sentence = try XCTUnwrap(maker.sentence(for: Words.id("obdurate")))
        XCTAssertTrue(sentence.word.lowercased().hasPrefix("obdura"), sentence.word)
        XCTAssertTrue(sentence.before.count + sentence.after.count > 15 && !sentence.credit.isEmpty)
        XCTAssertNil(lexicon.ids.lazy.filter { Words.lexicon.examples(of: $0).isEmpty }.first.flatMap(maker.sentence))
        var random = SeededGenerator(seed: 2), found = 0
        for id in Words.picker.sample(1500, &random) {
            guard let shown = maker.sentence(for: id) else { continue }
            found += 1
            XCTAssertTrue(lexicon.examples(of: id).contains { $0.text == shown.before + shown.word + shown.after && $0.text.unicodeScalars.count <= 110 })
            if shown.plain != nil { XCTAssertEqual(shown.word, shown.word.lowercased()) }
        }
        XCTAssertGreaterThan(found, 600, "enough words have one")
        let made = LevelTest.Sentence(before: "He was an ", word: "obdurate", after: " man.", credit: "", plain: .adjective).with("plindrous")
        XCTAssertEqual(made.before + made.word + made.after, "He was a plindrous man.")
        XCTAssertEqual(["plindrous", "indemulate", "sluddle"].map(LevelTest.Sentence.look), [.adjective, .verb, .noun])
        func isUse(_ before: String, _ word: String, _ after: String, of text: String) -> Bool {
            let start = before.unicodeScalars.count
            return QuestionMaker.isUse(Example(id: 1, word: 1, sense: nil, text: before + word + after, range: start..<start + word.unicodeScalars.count, form: nil, origin: .book, credit: nil, fit: 0, wrong: []), of: text)
        }
        XCTAssertTrue(isUse("He was an ", "obdurate", " man.", of: "obdurate"))
        XCTAssertTrue(isUse("", "Glaciers", " move.", of: "glacier"))
        XCTAssertTrue(isUse("It ended. \"", "Glaciers", " move.\"", of: "glacier"))
        XCTAssertTrue(isUse("A ", "Tibetan", " monk.", of: "Tibetan"))
        XCTAssertFalse(isUse("", "HOCUS", ". To cheat.", of: "hocus"), "a heading")
        XCTAssertFalse(isUse("Mr. ", "Therian", " Bostwick had been our teacher.", of: "therian"), "a name")
        XCTAssertFalse(isUse("He told ", "Amias", " himself.", of: "amias"), "a name")
        XCTAssertFalse(isUse("He believes that the \"", "jumbies", ",\" or evil spirits, will not come.", of: "jumby"), "explained")
        XCTAssertFalse(isUse("They are united into a web, or ", "syncytium", ".", of: "syncytium"), "explained")
        XCTAssertFalse(isUse("This state is called ", "etiolation", ".", of: "etiolation"), "explained")
        XCTAssertFalse(isUse("Some are ", "polymorphic", " (many-formed).", of: "polymorphic"), "explained")
    }

    /// Questions about words that were said to be known show who said it too often.
    func testTheChecksAfterTheSentences() {
        let length = LevelTest.Length.sentences
        let honest = take(seed: 4, length, right: { _ in true }) { _ in true }, boaster = take(seed: 4, length, right: { _ in false }) { _ in true }
        XCTAssertEqual(honest.checks, .init(right: length.checks, asked: length.checks))
        XCTAssertEqual(boaster.checks, .init(right: 0, asked: length.checks))
        XCTAssertLessThan(boaster.level.known, honest.level.known - 0.15 * Double(Words.bank.total))
        XCTAssertFalse(honest.isPerfect, "only questions up to the hardest words can show that")
        let modest = take(seed: 4, length) { _ in false }
        XCTAssertEqual(modest.checks.asked, 0, "nothing was said to be known")
        XCTAssertLessThan(modest.level.known, 0.1 * Double(Words.bank.total))
        // and on to the questions
        let more = take(seed: 4, length, goesOn: true, right: { Words.lexicon.difficulty($0) < 0 }) { Words.lexicon.difficulty($0) < 0 }
        XCTAssertTrue(LevelTest.Length.full.fewest...LevelTest.Length.full.most ~= more.asked)
        XCTAssertEqual(more.checks.asked, length.checks)
        // one wrong check is a mistake like any other
        for wrong in [nil, 3] as [Int?] {
            var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, kind: { _, kinds in kinds[0] }, sentence: Words.maker.sentence, seed: 5)
            while let step = test.step {
                if case .page(let entries) = step { test.answer(known: Set(entries.indices.filter { entries[$0].word != nil })) } else { test.answer(right: test.checks.asked != wrong) }
            }
            test.goOn()
            while test.step != nil { test.answer(right: true) }
            XCTAssertEqual(test.isPerfect, wrong == nil)
        }
        // without any sentence the pages are left out
        XCTAssertNil(LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, kind: { _, kinds in kinds[0] }, seed: 1).step)
        // claimed words that cannot be asked
        var mute = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: length, kind: { _, _ in nil }, sentence: Words.maker.sentence, seed: 1)
        while case .page(let entries) = mute.step { mute.answer(known: Set(entries.indices)) }
        XCTAssertNil(mute.step)
        XCTAssertEqual([mute.checksPlanned, mute.checks.asked], [0, 0])
    }

    func testAQuickTestCanGoOn() {
        let quick = take(seed: 7) { Words.lexicon.difficulty($0) < 0 }
        let full = take(seed: 7, goesOn: true, right: { _ in false }) { Words.lexicon.difficulty($0) < 0 }
        XCTAssertGreaterThanOrEqual(full.asked, LevelTest.Length.short.fewest)
        XCTAssertEqual(full.right, 0)
        XCTAssertLessThan(full.level.known, quick.level.known)
        for length in LevelTest.Length.allCases { XCTAssertFalse(length.title.isEmpty || length.summary.isEmpty || length.id.isEmpty) }
        let nothing = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: .full, kind: { _, _ in nil }, seed: 1)
        var end = nothing
        for _ in 0..<2 { end.answer(known: []) }
        XCTAssertNil(end.step, "no word can be asked")
    }

    func testNobodyKnowsEverything() {
        let nothing = take(seed: 4) { _ in false }, all = take(seed: 5) { _ in true }
        let boaster = take(seed: 6, claimsMadeUp: true) { _ in true }, caught = take(seed: 6, .full, claimsMadeUp: true, right: { _ in false }) { _ in true }
        let total = Double(Words.bank.total)
        XCTAssertLessThan(nothing.level.known, 0.05 * total)
        XCTAssertGreaterThan(all.level.known, 0.85 * total)
        XCTAssertLessThan(all.level.grade, 100, "an estimate is no proof")
        XCTAssertEqual([Level.grade(5, of: 5), Level.grade(0, of: 5), Level.grade(1, of: 0)], [99, 0, 99])
        XCTAssertEqual(boaster.madeUpClaimed, boaster.madeUpAsked)
        XCTAssertLessThan(boaster.level.known, 0.6 * all.level.known, "saying yes to everything does not help")
        XCTAssertGreaterThan(boaster.level.margin, all.level.margin, "and says little")
        XCTAssertLessThan(caught.level.known, boaster.level.known)
    }

    func testTheNextPageComesFast() {
        var test = LevelTest(model: LevelModel(bank: Words.bank), picker: Words.picker, length: .short, kind: { _, kinds in kinds[0] }, seed: 9)
        let start = Date()
        for _ in 0..<5 { test.answer(known: [0, 3, 5]) }
        XCTAssertLessThan(Date().timeIntervalSince(start) / 5, 0.1 * slowness)
    }

    func testAnEmptyDictionaryEndsTheTest() {
        let test = LevelTest(model: LevelModel(bank: Words.bank), picker: WordPicker(lexicon, tiers: []), length: .full, kind: { _, kinds in kinds[0] }, seed: 1)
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
            XCTAssertTrue(lexicon.isHead(id) && !lexicon.isOffensive(id))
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
