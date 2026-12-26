import XCTest
@testable import LacunaKit

/// From the first question about a word to "mastered", and what the lists show on the way.
final class LearnerTests: XCTestCase {
    private var lexicon: Lexicon { Words.lexicon }
    private let word = "obdurate"
    private var id: WordID { Words.id(word) }

    private func settings(_ change: (inout Settings) -> Void) -> Settings {
        var settings = Settings()
        change(&settings)
        return settings
    }

    /// Someone who knows words up to this difficulty.
    private func level(_ limit: Double, date: Date = day(-1)) -> [Answer] {
        var random = SeededGenerator(seed: 8)
        return stride(from: limit - 3, through: limit + 3, by: 0.2).compactMap { difficulty in
            Words.picker.word(near: difficulty, &random, where: { $0 != id }).map { answer(lexicon.text($0), .meaning, lexicon.difficulty($0) < limit, date, .levelTest) }
        }
    }

    // MARK: a word that was known

    func testTwoRightAnswersOfDifferentKindsProveAWord() {
        var learner = makeLearner()
        XCTAssertEqual(learner.status(of: id), .new)
        _ = learner.add(answer(word, .meaning, true, day(0)))
        XCTAssertEqual(learner.status(of: id), .checking)
        _ = learner.add(answer(word, .meaning, true, day(0)))
        XCTAssertEqual(learner.status(of: id), .checking, "the same kind twice proves nothing new")
        _ = learner.add(answer(word, .reverse, true, day(0)))
        XCTAssertEqual(learner.status(of: id), .known)
        XCTAssertTrue(learner.status(of: id).isDone)
    }

    func testAClaimAndARightAnswerProveAWord() {
        var learner = makeLearner()
        _ = learner.add(answer(word, .claim, true, day(0), .quickSort))
        XCTAssertEqual(learner.status(of: id), .checking)
        _ = learner.add(answer(word, .reverse, true, day(0)))
        XCTAssertEqual(learner.status(of: id), .known)
    }

    func testNothingIsAssumedWhenEveryWordIsChecked() {
        let strict = settings { $0.checksEveryWord = true }, answers = level(4), easy = lexicon.ids.first { lexicon.isHead($0) && !lexicon.isOffensive($0) && lexicon.difficulty($0) < -5 }!
        let usual = makeLearner(answers)
        var learner = makeLearner(answers, settings: strict)
        XCTAssertEqual(usual.status(of: easy), .assumed)
        XCTAssertEqual(learner.status(of: easy), .new)
        let funnel = learner.funnel()
        XCTAssertEqual([funnel[.assumed], funnel[.claimed]], [0, 0])
        XCTAssertGreaterThan(funnel.left, usual.funnel().left)
        XCTAssertTrue(learner.plan(day(0), minutes: 15, seed: 1).checks.isEmpty)
        // the likely gaps still come first
        XCTAssertLessThan(learner.belief(learner.gaps()[0]), 0.95)
        let text = lexicon.text(easy)
        _ = learner.add(answer(text, .claim, true, day(0), .quickSort))
        _ = learner.add(answer(text, .meaning, true, day(0)))
        XCTAssertEqual(learner.status(of: easy), .checking, "saying so proves nothing")
        _ = learner.add(answer(text, .reverse, true, day(0)))
        XCTAssertEqual(learner.status(of: easy), .known)
    }

    func testAMistakeMakesAGap() {
        var learner = makeLearner()
        _ = learner.add(answer(word, .meaning, true, day(0)))
        _ = learner.add(answer(word, .reverse, false, day(0)))
        XCTAssertEqual(learner.status(of: id), .new)
        XCTAssertTrue(learner.isCertainGap(id))
        XCTAssertLessThan(learner.belief(id), 0.05)
        _ = learner.add(answer(word, .meaning, true, day(1)))
        _ = learner.add(answer(word, .reverse, true, day(1)))
        XCTAssertNotEqual(learner.status(of: id), .known, "a word that was missed once has to be learned")
        XCTAssertTrue(makeLearner([answer(word, .claim, false, day(0))]).isCertainGap(id))
        XCTAssertFalse(makeLearner().isCertainGap(id))
    }

    func testWordPartsSayNothingAboutTheWord() {
        let learner = makeLearner([answer("photograph", .wordParts, true, day(0)), answer("photograph", .wordParts, false, day(0))])
        XCTAssertFalse(learner.isCertainGap(Words.id("photograph")))
        XCTAssertEqual(learner.scores[.wordParts], Learner.Score(right: 1, asked: 2))
        XCTAssertEqual(learner.scores[.wordParts]?.share, 0.5)
        XCTAssertEqual(Learner.Score().share, 0)
    }

    // MARK: a word that was taught

    func testAWordIsMasteredThreeWeeksLater() {
        var learner = makeLearner()
        _ = learner.add(answer(word, .meaning, false, day(0), .check))
        XCTAssertEqual(learner.teach(id, at: day(0)).count, 1)
        XCTAssertEqual(learner.teach(id, at: day(0)), [], "a word is taught once")
        XCTAssertEqual(learner.status(of: id), .learning)
        XCTAssertEqual(learner.due(day(0)), [])
        XCTAssertEqual(learner.due(day(1)), [id], "it returns the next day")
        let changes = learner.add(answer(word, .meaning, true, day(0, hour: 13), .retest))
        XCTAssertEqual(changes.count, 2, "the answer and the schedule")
        var date = day(0), reviews = 0
        while learner.status(of: id) == .learning, reviews < 20 {
            date = utc.day(0, after: learner.cards[id]!.due).addingTimeInterval(12 * 3600)
            _ = learner.add(answer(word, reviews % 2 == 0 ? .reverse : .meaning, true, date, .review))
            reviews += 1
        }
        XCTAssertEqual(learner.status(of: id), .mastered)
        XCTAssertGreaterThanOrEqual(utc.days(from: day(0), to: date), 21)
        XCTAssertLessThanOrEqual(reviews, 6)
        // one mistake, and it has to be proven again
        _ = learner.add(answer(word, .reverse, false, date, .review))
        XCTAssertEqual(learner.status(of: id), .learning)
        let next = utc.days(from: date, to: learner.cards[id]!.due)
        XCTAssertTrue((1..<21).contains(next), "it returns sooner than a word that is mastered: \(next)")
    }

    func testTwentyDaysAreNotEnough() {
        let answers = [answer(word, .meaning, true, day(1, hour: 23.9)), answer(word, .reverse, true, day(21, hour: 0.1))]
        let card = Card(word: word, memory: Memory(stability: 5, difficulty: 5), last: day(21), due: day(40), taught: day(0))
        XCTAssertEqual(makeLearner(answers, cards: [card]).status(of: id), .learning)
        XCTAssertEqual(makeLearner(answers + [answer(word, .meaning, true, day(22, hour: 0.1))], cards: [card]).status(of: id), .mastered)
    }

    func testTheBarDecidesWhatMasteredMeans() {
        let kinds: [(Kind, Bar)] = [(.meaning, .meaning), (.rightUse, .context), (.recall, .everything), (.dictation, .everything)]
        let answers = kinds.flatMap { [answer(word, $0.0, true, day(0)), answer(word, $0.0, true, day(30))] }
        let card = Card(word: word, memory: Memory(stability: 30, difficulty: 5), last: day(30), due: day(60), taught: day(0))
        for (count, bars) in [(2, [Bar.meaning]), (4, [.meaning, .context]), (6, [.meaning, .context]), (8, [.meaning, .context, .everything])] {
            for bar in Bar.allCases {
                let learner = makeLearner(Array(answers.prefix(count)), cards: [card], settings: settings { $0.bar = bar })
                XCTAssertEqual(learner.status(of: id) == .mastered, bars.contains(bar), "\(count) \(bar)")
            }
        }
        XCTAssertTrue(lexicon.hasContext(id))
        XCTAssertEqual(WordRecord.skills(.everything, hasContext: false), [.meaning, .recall, .dictation], "a word without a sentence is excused")
        for bar in Bar.allCases { XCTAssertFalse(bar.title.isEmpty || bar.explanation.isEmpty) }
        for skill in Skill.allCases { XCTAssertFalse(skill.title.isEmpty || skill.kinds.isEmpty) }
    }

    func testTheLevelLearnsOnlyFromKnowledgeThatWasBroughtAlong() {
        var learner = makeLearner()
        _ = learner.add(answer(word, .claim, true, day(0)))
        XCTAssertEqual(learner.level.answers, 1)
        _ = learner.add(answer(word, .claim, true, day(0)))
        XCTAssertEqual(learner.level.answers, 1, "only the first claim")
        _ = learner.add(answer(word, .meaning, false, day(0)))
        XCTAssertEqual(learner.level.answers, 2)
        _ = learner.teach(id, at: day(0))
        _ = learner.add(answer(word, .reverse, true, day(0)))
        XCTAssertEqual(learner.level.answers, 2, "nothing after a lesson")
        _ = learner.add(answer("glorp", .madeUp, false, day(0)))
        XCTAssertEqual(learner.level.answers, 3)
        _ = learner.add(answer("glacier", .recall, true, day(0)))
        XCTAssertEqual(learner.level.answers, 3, "spelling is another skill")
    }

    // MARK: lists

    func testKnownWordsLeaveTheList() {
        let learner = makeLearner(level(2))
        let house = Words.id("house")
        XCTAssertEqual(learner.status(of: house), .assumed)
        XCTAssertEqual(makeLearner().status(of: house), .new, "without a level nothing is assumed")
        let funnel = learner.funnel(), empty = makeLearner().funnel()
        XCTAssertEqual(empty[.new], empty.families)
        XCTAssertGreaterThan(funnel.words, funnel.families)
        XCTAssertGreaterThan(funnel[.assumed], 1000)
        XCTAssertLessThan(funnel.left, empty.left)
        XCTAssertEqual(funnel.counts.values.reduce(0, +), funnel.families)
        XCTAssertEqual(funnel.alreadyKnown, funnel[.known] + funnel[.claimed] + funnel[.assumed])
        XCTAssertEqual(funnel.proven, funnel[.known] + funnel[.mastered])
        // a claim about a word near the level is believed
        let nearly = learner.lexicon.ids.first { learner.isStudied($0) && learner.belief($0) < 0.94 && learner.belief($0) > 0.85 }!
        var sure = learner
        _ = sure.add(answer(lexicon.text(nearly), .claim, true, day(0), .quickSort))
        XCTAssertEqual(sure.status(of: nearly), .claimed)
        for status in Status.allCases { XCTAssertFalse(status.title.isEmpty) }
    }

    func testTheMostUsefulGapComesFirst() {
        let gaps = makeLearner(level(1)).gaps(), learner = makeLearner(level(1))
        XCTAssertGreaterThan(gaps.count, 10_000)
        let first = gaps.prefix(500), later = gaps.dropFirst(gaps.count / 2).prefix(500)
        XCTAssertGreaterThan(first.map(lexicon.frequency).reduce(0, +), later.map(lexicon.frequency).reduce(0, +))
        XCTAssertTrue(first.allSatisfy { !learner.status(of: $0).isDone && lexicon.isHead($0) && !lexicon.isOffensive($0) })
    }

    func testSetsAndDerivedWords() {
        XCTAssertEqual(makeLearner().funnel().words, lexicon.count, "every word, unless the user takes a set away")
        let core = makeLearner(settings: settings { $0.tiers = [.core] })
        XCTAssertEqual(core.funnel().words, lexicon.counts[.core]!.words)
        let old = lexicon.ids.first { lexicon.tier($0) == .old && lexicon.isHead($0) && !lexicon.isOffensive($0) }!
        XCTAssertFalse(core.isStudied(old))
        XCTAssertTrue(makeLearner(settings: settings { $0.tiers = [.old] }).isStudied(old))
        let derived = Words.id("obdurately")
        XCTAssertFalse(core.isStudied(derived))
        XCTAssertEqual(core.studied(for: derived), id)
        let all = makeLearner(settings: settings { $0.includesDerived = true })
        XCTAssertTrue(all.isStudied(derived))
        XCTAssertEqual(all.studied(for: derived), derived)
        let offensive = lexicon.ids.first { lexicon.isOffensive($0) && lexicon.isHead($0) && lexicon.tier($0) == .core }!
        XCTAssertFalse(core.isStudied(offensive))
        XCTAssertTrue(makeLearner(settings: settings { $0.includesOffensive = true }).isStudied(offensive))
    }

    func testSkippingAWord() {
        var learner = makeLearner()
        XCTAssertEqual(learner.skip(id, true), [.mark(word, .skipped)])
        XCTAssertEqual(learner.status(of: id), .skipped)
        XCTAssertFalse(learner.gaps().contains(id))
        XCTAssertEqual(learner.skip(id, false), [.mark(word, nil)])
        XCTAssertEqual(learner.status(of: id), .new)
        XCTAssertEqual(makeLearner(marks: [word: .skipped, "no such word": .skipped]).skipped, [id])
    }

    func testWordsToSortAndToCheck() {
        let learner = makeLearner(level(2)), unsorted = learner.unsorted(limit: 30)
        XCTAssertEqual(unsorted.count, 30)
        XCTAssertTrue(unsorted.allSatisfy { learner.status(of: $0) == .new && learner.records[$0] == nil })
        XCTAssertEqual(unsorted, unsorted.sorted(), "the most common first")
        var random = SeededGenerator(seed: 1)
        let unproven = learner.unproven(5, &random)
        XCTAssertEqual(unproven.count, 5)
        XCTAssertTrue(unproven.allSatisfy { learner.status(of: $0) == .assumed })
        XCTAssertLessThan(unproven.map(learner.belief).max()!, 0.995, "those that are least certain")
        XCTAssertEqual(makeLearner().unproven(5, &random), [])
    }

    func testFailedChecksRaiseTheThreshold() {
        var learner = makeLearner(level(2)), random = SeededGenerator(seed: 2)
        let before = learner.funnel()[.assumed]
        for i in 0..<30 {
            for id in learner.unproven(1, &random) { _ = learner.add(answer(lexicon.text(id), .meaning, i % 3 != 0, day(0), .assumedCheck)) }
        }
        XCTAssertGreaterThan(learner.threshold.value, 0.95)
        XCTAssertLessThan(learner.funnel()[.assumed], before)
    }

    func testDueWordsAndTheClock() {
        let words = ["obdurate", "glacier", "house"]
        let cards = words.enumerated().map { Card(word: $0.element, memory: Memory(stability: Double(2 + 10 * $0.offset), difficulty: 5), last: day(0), due: day(5 + $0.offset * 3), taught: day(0)) }
        let learner = makeLearner(cards: cards + [Card(word: "no such word", memory: Memory(stability: 1, difficulty: 5), last: day(0), due: day(0), taught: day(0))])
        XCTAssertEqual(learner.cards.count, 3)
        XCTAssertEqual(learner.due(day(4)), [])
        XCTAssertEqual(learner.due(day(5, hour: 1)), [Words.id("obdurate")], "from midnight of its day")
        XCTAssertEqual(learner.due(day(30)).map(lexicon.text), words, "the most endangered first")
        XCTAssertEqual(makeLearner(cards: cards, marks: ["glacier": .skipped]).due(day(30)).count, 2)
        // the clock of the phone went back
        var back = learner
        _ = back.add(answer("obdurate", .meaning, true, day(-10)))
        XCTAssertGreaterThan(back.cards[Words.id("obdurate")]!.due, day(-10))
        XCTAssertEqual(back.studied(for: Words.id("obdurate")), id)
    }

    func testAStreakIsDaysInARow() {
        let days = [0, 1, 2, 5, 6]
        let learner = makeLearner(days.map { answer("house", .meaning, true, day($0)) })
        XCTAssertEqual(learner.streak(day(6)), 2)
        XCTAssertEqual(learner.streak(day(7)), 2, "today is not over")
        XCTAssertEqual(learner.streak(day(8)), 0)
        XCTAssertEqual(learner.streak(day(2)), 3)
        XCTAssertEqual(learner.days.count, 5)
    }

    func testTheEstimateFollowsWhatWasLearned() {
        var learner = makeLearner(level(1))
        let before = learner.known(day(0)), gaps = learner.gaps().prefix(40)
        XCTAssertTrue(before.low <= before.known && before.known <= before.high && before.high <= Double(before.total))
        XCTAssertEqual(before.share, before.known / Double(before.total))
        for id in gaps { _ = learner.teach(id, at: day(0)) }
        let after = learner.known(day(0))
        XCTAssertGreaterThan(after.known, before.known + 0.8 * gaps.reduce(0) { $0 + 1 - learner.level.chance(of: $1, in: learner.lexicon) } - 0.5)
        XCTAssertGreaterThan(after.known, before.known)
        XCTAssertLessThan(learner.known(day(400)).known, after.known, "what is not reviewed fades")
        let note = learner.note(day(0))
        XCTAssertEqual(note.learning, 40)
        XCTAssertEqual(note.mastered, 0)
        XCTAssertEqual(note.day, utc.startOfDay(for: day(0)))
        XCTAssertEqual(note.id, note.day)
        XCTAssertEqual(note.known, after.known)
    }

    func testReplayGivesTheSameLearner() {
        var learner = makeLearner(), random = SeededGenerator(seed: 77), answers: [Answer] = [], cards: [String: Card] = [:]
        func keep(_ changes: [Change]) {
            for change in changes {
                if case .answer(let a) = change { answers.append(a) }
                if case .card(let c) = change { cards[c.word] = c }
            }
        }
        for n in 0..<120 {
            let id = Words.picker.word(near: Double.random(in: -2...4, using: &random), &random, where: { _ in true })!, right = Bool.random(using: &random)
            let kind = [Kind.meaning, .reverse, .claim, .fillTheGap, .recall].randomElement(using: &random)!
            keep(learner.add(answer(lexicon.text(id), kind, right, day(n / 10, hour: Double(n % 10)))))
            if !right, kind != .claim { keep(learner.teach(id, at: day(n / 10, hour: Double(n % 10) + 0.5))) }
        }
        let again = makeLearner(answers, cards: Array(cards.values))
        XCTAssertEqual(again.records, learner.records)
        XCTAssertEqual(again.cards, learner.cards)
        XCTAssertEqual(again.days, learner.days)
        XCTAssertEqual(again.scores, learner.scores)
        XCTAssertEqual(again.pace, learner.pace)
        XCTAssertEqual(again.level.answers, learner.level.answers)
        XCTAssertEqual(again.level.known, learner.level.known, accuracy: 200)
    }

    func testDaysAreCountedFromMidnightToMidnight() {
        XCTAssertEqual(utc.days(from: day(0, hour: 23.5), to: day(1, hour: 0.5)), 1)
        XCTAssertEqual(utc.days(from: day(0, hour: 0.5), to: day(0, hour: 23.5)), 0)
        XCTAssertEqual(utc.days(from: day(3), to: day(1)), -2)
        var lisbon = utc
        lisbon.timeZone = TimeZone(identifier: "Europe/Lisbon")!
        XCTAssertEqual(lisbon.days(from: day(86), to: day(88)), 2, "over the change to summer time")
        XCTAssertEqual(lisbon.component(.hour, from: lisbon.day(3, after: day(86))), 0)
    }

    func testChangingTheRules() {
        var learner = makeLearner()
        let strict = settings { $0.retention = 0.95; $0.bar = .everything }
        XCTAssertEqual(learner.change(strict), [.settings(strict)])
        XCTAssertEqual(learner.settings, strict)
    }

    // MARK: the level of all words

    /// 100 is not an estimate. It takes proof of every family, and one that is only claimed is enough to miss it.
    func testLevelOneHundredNeedsEveryWord() {
        let heads = lexicon.ids.filter { lexicon.isHead($0) }
        func proof(_ ids: some Sequence<WordID>) -> [Answer] {
            ids.flatMap { id in [Kind.meaning, .reverse].map { answer(lexicon.text(id), $0, true, day(0)) } }
        }
        let all = makeLearner(proof(heads))
        XCTAssertEqual(all.provenFamilies, Words.bank.total)
        XCTAssertEqual(all.testedFamilies, Words.bank.total)
        XCTAssertEqual(all.grade(day(0)), 100)
        let last = heads.last!
        let nearly = makeLearner(proof(heads.dropLast()) + [answer(lexicon.text(last), .claim, true, day(0)), answer(lexicon.text(last), .meaning, true, day(0))])
        XCTAssertEqual(nearly.provenFamilies, Words.bank.total - 1)
        XCTAssertEqual(nearly.grade(day(0)), 99)
        XCTAssertEqual(makeLearner().provenFamilies, 0)
        XCTAssertLessThan(makeLearner().grade(day(0)), 99)
    }

    func testAWordThatCanOnlyBeWrittenCanBeProven() {
        let id = Words.id("obdurate")
        let known = makeLearner((0..<3).map { answer("obdurate", .recall, true, day($0)) })
        XCTAssertEqual(known.status(of: id), .known)
        let card = Card(word: "obdurate", memory: Memory(stability: 40, difficulty: 5), last: day(30), due: day(60), taught: day(0))
        let learned = makeLearner([answer("obdurate", .recall, true, day(1)), answer("obdurate", .recall, true, day(30))], cards: [card])
        XCTAssertEqual(learned.status(of: id), .mastered)
        XCTAssertEqual(learned.provenFamilies, 1)
    }
}
