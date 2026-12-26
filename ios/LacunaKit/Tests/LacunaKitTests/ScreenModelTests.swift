import XCTest
@testable import LacunaKit

/// The page of a word, the lists, progress, settings and the first minutes.
@MainActor final class ScreenModelTests: XCTestCase {
    private func levelled(_ world: World, limit: Double = 0) throws -> AppModel {
        let app = try world.open()
        var random = SeededGenerator(seed: 8)
        app.add(stride(from: limit - 4, through: limit + 4, by: 0.2).compactMap { difficulty in
            Words.picker.word(near: difficulty, &random, where: { _ in true }).map { answer(app.lexicon.text($0), .meaning, app.lexicon.difficulty($0) < limit, world.now, .levelTest) }
        })
        return app
    }

    // MARK: a word

    func testThePageOfAWord() async throws {
        let app = try World(self).open(), page = app.page(Words.id("obdurate"))
        XCTAssertEqual(page.word.text, "obdurate")
        XCTAssertEqual(page.id, page.word.id)
        XCTAssertEqual(page.tested?.id, app.lexicon.testedSense(page.id))
        XCTAssertEqual(page.groups.flatMap(\.senses).count, app.lexicon.senses(of: page.id).count)
        XCTAssertEqual(page.groups.first?.id, page.groups.first?.part.rawValue)
        XCTAssertTrue(page.examples.count <= 5 && !page.examples.isEmpty)
        XCTAssertFalse(page.synonyms.isEmpty)
        XCTAssertFalse(page.synonyms.contains(page.id))
        XCTAssertTrue(page.family.contains(Words.id("obdurately")) && !page.family.contains(page.id))
        XCTAssertNotNil(page.oldEntry)
        let part = try XCTUnwrap(page.parts.first)
        XCTAssertFalse(part.words.contains(page.id))
        XCTAssertEqual(part.id, part.part.id)
        XCTAssertFalse(app.page(Words.id("hot")).opposites.isEmpty)
        XCTAssertFalse(app.page(Words.id("run")).forms.isEmpty)
    }

    func testWhatCanBeDoneWithAWord() async throws {
        let world = World(self), app = try world.open(), model = WordModel(Words.id("obdurately"), app: app)
        XCTAssertEqual(model.studied, Words.id("obdurate"), "the head of the family is studied")
        model.say()
        XCTAssertEqual(world.speaker.said, ["obdurately"])
        XCTAssertEqual(model.status, .new)
        model.claim(true)
        XCTAssertEqual(model.status, .checking)
        XCTAssertTrue(model.explanation.contains("One more right answer"))
        model.skip(true)
        XCTAssertTrue(model.isSkipped)
        XCTAssertTrue(model.explanation.contains("left it out"))
        model.skip(false)
        model.study()
        XCTAssertEqual(app.session?.steps, [.check("obdurate")])
        XCTAssertNil(model.excuse)
        XCTAssertEqual(model.website.absoluteString, "https://www.merriam-webster.com/dictionary/obdurately")
        let plain = try XCTUnwrap(app.lexicon.ids.first { app.lexicon.isHead($0) && !app.lexicon.hasContext($0) })
        XCTAssertNotNil(WordModel(plain, app: app).excuse)
    }

    func testAnOfficialEntryIsAskedForByATap() async throws {
        let world = World(self), server = MerriamWebsterTests.Server([(MerriamWebsterTests.entry, 200), (Data([1]), 200), (Data(#"["zip"]"#.utf8), 200)])
        world.merriamWebster = MerriamWebster(fetch: { try await server.answer($0) })
        let app = try world.open(), model = WordModel(Words.id("obdurate"), app: app)
        await model.lookUp()
        XCTAssertNil(model.official, "there is no key")
        world.keys.key = MerriamWebsterTests.key
        await model.lookUp()
        guard case .entries = model.official else { return XCTFail("\(String(describing: model.official))") }
        XCTAssertFalse(model.isLookingUp)
        XCTAssertEqual(app.logo, Data([1]))
        XCTAssertEqual(app.quota.used, 1)
        let other = WordModel(Words.id("glacier"), app: app)
        XCTAssertNil(other.official)
        await other.lookUp()
        XCTAssertEqual(other.official, .suggestions(["zip"]))
        let file = try Data(contentsOf: world.file)
        XCTAssertNil(file.range(of: Data("made-up thing".utf8)), "nothing of theirs is stored")
        XCTAssertNil(file.range(of: Data(MerriamWebsterTests.key.utf8)), "nor is the key")
        // the thousandth lookup was the last
        for _ in 0..<998 { XCTAssertTrue(app.countLookup()) }
        await other.lookUp()
        XCTAssertEqual(other.official, .limitReached)
        XCTAssertEqual(SettingsModel(app: app).lookups, 1000)
        world.now = day(1)
        XCTAssertEqual(SettingsModel(app: app).lookups, 0)
    }

    func testWhyAWordStandsWhereItStands() async throws {
        let world = World(self), empty = try world.open(), id = Words.id("obdurate")
        func text(_ learner: Learner, _ word: WordID = Words.id("obdurate"), _ date: Date = day(0)) -> String { learner.explanation(of: word, date) }
        XCTAssertTrue(text(empty.learner).contains("Take the Level test"))
        let app = try levelled(World(self))
        XCTAssertTrue(text(app.learner).contains("% of the time. It will be checked"), text(app.learner))
        XCTAssertTrue(text(app.learner, Words.id("house")).contains("checked in every session"))
        XCTAssertTrue(text(makeLearner([answer("obdurate", .meaning, false, day(0))])).contains("comes with a lesson"))
        XCTAssertTrue(text(makeLearner([answer("obdurate", .meaning, true, day(0)), answer("obdurate", .reverse, true, day(0))])).contains("proved it"))
        let missed = makeLearner([answer("obdurate", .meaning, false, day(0)), answer("obdurate", .reverse, true, day(0))])
        XCTAssertEqual(missed.status(of: id), .checking)
        XCTAssertTrue(text(missed).contains("comes with a lesson"), "one right answer does not take a missed word off the list")
        var claimed = app.learner
        let near = claimed.lexicon.ids.first { claimed.isStudied($0) && claimed.belief($0) < 0.94 && claimed.belief($0) > 0.85 }!
        _ = claimed.add(answer(claimed.lexicon.text(near), .claim, true, day(0)))
        XCTAssertTrue(text(claimed, near).contains("You said that you know it"))
        let long = [answer("obdurate", .meaning, true, day(0)), answer("obdurate", .meaning, true, day(30))]
        func card(_ due: Int) -> [Card] { [Card(word: "obdurate", memory: Memory(stability: 9, difficulty: 5), last: day(0), due: day(due), taught: day(-1))] }
        XCTAssertEqual(text(makeLearner(cards: card(0))), "Next review today.")
        XCTAssertEqual(text(makeLearner(cards: card(1))), "Next review tomorrow.")
        XCTAssertEqual(text(makeLearner(cards: card(12))), "Next review in 12 days.")
        XCTAssertTrue(text(makeLearner(long, cards: card(9))).hasPrefix("Still right three weeks after"))
        _ = id
    }

    // MARK: lists

    func testLists() async throws {
        let world = World(self), app = try levelled(world)
        app.teach(Words.id("obdurate"))
        app.skip(Words.id("glacier"), true)
        let model = WordsModel(app: app)
        await model.update()
        XCTAssertEqual(model.count, app.learner.funnel().words)
        XCTAssertEqual(model.rows.count, WordsModel.page)
        model.showMore(after: model.rows[0])
        XCTAssertEqual(model.rows.count, WordsModel.page)
        model.showMore(after: model.rows.last!)
        XCTAssertEqual(model.rows.count, 2 * WordsModel.page)
        XCTAssertEqual(model.rows.map(\.id), model.rows.map(\.id).sorted())
        for (filter, words) in [(WordsModel.Filter.learning, ["obdurate"]), (.skipped, ["glacier"]), (.mastered, [])] {
            model.filter = filter
            await model.update()
            XCTAssertEqual(model.rows.map(\.text), words)
        }
        model.filter = .assumed
        model.letter = "Q"
        model.order = .alphabetical
        await model.update()
        XCTAssertTrue(model.rows.allSatisfy { $0.text.lowercased().hasPrefix("q") && $0.status == .assumed && !$0.definition.isEmpty })
        XCTAssertEqual(model.rows.map { $0.text.lowercased() }, model.rows.map { $0.text.lowercased() }.sorted())
        model.letter = nil
        model.filter = .all
        model.tier = .old
        await model.update()
        XCTAssertEqual(model.count, app.lexicon.counts[.old]!.words)
        model.query = "obdur"
        await model.update()
        XCTAssertTrue(model.isSearch)
        XCTAssertEqual(model.rows.first?.text, "obdurate")
        XCTAssertEqual(model.rows.first { $0.text == "obdurately" }?.head, "obdurate")
        model.query = " "
        await model.update()
        XCTAssertFalse(model.isSearch)
        for filter in WordsModel.Filter.allCases { XCTAssertFalse(filter.title.isEmpty || filter.id.isEmpty) }
        for order in WordsModel.Order.allCases { XCTAssertFalse(order.title.isEmpty || order.id.isEmpty) }
    }

    func testANewerSearchWins() async throws {
        let model = WordsModel(app: try World(self).open())
        model.query = "ice"
        let old = Task { await model.update() }
        old.cancel()
        await old.value
        XCTAssertEqual(model.rows, [], "a search that was given up changes nothing")
    }

    // MARK: progress

    func testProgress() async throws {
        let world = World(self), empty = ProgressModel(app: try World(self).open())
        XCTAssertEqual(empty.days, [])
        await empty.update()
        XCTAssertNil(empty.page?.comparison)
        let app = try levelled(world), model = ProgressModel(app: app)
        app.noteToday()
        world.now = day(1)
        app.add(answer("obdurate", .reverse, true, day(1)))
        XCTAssertNil(model.page)
        await model.update()
        let page = try XCTUnwrap(model.page), funnel = app.learner.funnel()
        XCTAssertEqual(page.letters.map(\.id).prefix(3), ["A", "B", "C"])
        XCTAssertEqual(page.letters.reduce(0) { $0 + $1.words }, funnel.families)
        XCTAssertEqual(page.letters.reduce(0) { $0 + $1.done }, funnel.families - funnel.left)
        XCTAssertTrue(page.letters.allSatisfy { $0.share > 0 && $0.share < 1 })
        XCTAssertEqual(page.scores.map(\.kind), [.meaning, .reverse])
        XCTAssertEqual(page.scores[0].id, Kind.meaning.rawValue)
        XCTAssertEqual(page.paces.map(\.minutes), [10, 15, 20, 30, 45, 60, 90])
        XCTAssertEqual(page.paces[0].id, 10)
        let finish = page.paces.compactMap(\.forecast.likely)
        XCTAssertEqual(finish, finish.sorted(by: >), "more minutes, sooner")
        XCTAssertEqual([page.streak, page.days, page.mastered, page.learning], [2, 2, 0, 0])
        XCTAssertNotNil(page.comparison)
        XCTAssertEqual(model.days.count, 2, "yesterday, and now")
        XCTAssertEqual(model.results, [])
        XCTAssertEqual(model.minutes, 15)
    }

    // MARK: settings

    func testTheKey() async throws {
        let world = World(self), model = SettingsModel(app: try world.open())
        XCTAssertFalse(model.hasKey)
        model.save(key: "wrong")
        XCTAssertTrue(model.message?.contains("does not look like a key") ?? false)
        XCTAssertNil(world.keys.key)
        model.save(key: " \(MerriamWebsterTests.key)\n")
        XCTAssertEqual(world.keys.key, MerriamWebsterTests.key)
        XCTAssertTrue(model.hasKey)
        world.keys.isBroken = true
        model.save(key: "")
        XCTAssertTrue(model.hasKey && model.message!.contains("could not be saved"))
        world.keys.isBroken = false
        model.save(key: "")
        XCTAssertFalse(model.hasKey)
        XCTAssertNil(world.keys.key)
    }

    func testTheReminder() async throws {
        let world = World(self), app = try world.open(), model = SettingsModel(app: app)
        await model.setReminder(8 * 60)
        XCTAssertEqual(world.reminders.minute, 480)
        XCTAssertEqual(app.settings.reminder, 480)
        world.reminders.isAllowed = false
        await model.setReminder(9 * 60)
        XCTAssertNil(app.settings.reminder)
        XCTAssertTrue(model.message?.contains("Notifications are off") ?? false)
        await model.setReminder(nil)
        XCTAssertNil(model.message)
    }

    func testBackupAndRestore() async throws {
        let world = World(self), app = try levelled(world), model = SettingsModel(app: app), url = try XCTUnwrap(model.makeBackup())
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        XCTAssertNil(model.message)
        model.check(URL(fileURLWithPath: "/nowhere"))
        XCTAssertEqual(model.message, BackupError.notOurs.message)
        await model.erase()
        XCTAssertEqual(model.message, "All progress was erased.")
        XCTAssertNil(world.reminders.minute)
        model.check(url)
        XCTAssertEqual(model.candidate?.summary.answers, 41)
        model.forgetCandidate()
        XCTAssertNil(model.candidate)
        model.check(url)
        let chosen = try XCTUnwrap(model.candidate), edition = app.learner.edition
        model.forgetCandidate() // the dialog closes before the work begins
        await model.restore(chosen)
        XCTAssertEqual(model.message, "Your progress was restored.")
        XCTAssertEqual(app.learner.records.count, 41)
        XCTAssertGreaterThan(app.learner.edition, edition, "the screens work their numbers out again")
        // a file that changes between the check and the yes
        let copy = temporaryFolder().appendingPathComponent("b.lacuna")
        try FileManager.default.copyItem(at: url, to: copy)
        model.check(copy)
        let gone = try XCTUnwrap(model.candidate)
        try FileManager.default.removeItem(at: copy)
        await model.restore(gone)
        XCTAssertTrue(model.message?.contains("Your progress is as it was") ?? false)
        XCTAssertEqual(app.learner.records.count, 41)
        // a disk that says no
        app.store.close()
        XCTAssertNil(model.makeBackup())
        XCTAssertTrue(model.message?.contains("could not be written") ?? false)
        try FileManager.default.removeItem(at: world.file)
        await model.erase()
        XCTAssertTrue(model.message?.contains("could not be erased") ?? false)
    }

    func testTheFolder() async throws {
        let world = World(self), model = SettingsModel(app: try world.open()), folder = temporaryFolder()
        model.chooseFolder(folder)
        XCTAssertEqual(model.folder, folder.lastPathComponent)
        XCTAssertTrue(model.message?.contains("after every session") ?? false)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 1, "the first copy is made at once")
        model.chooseFolder(nil)
        XCTAssertNil(model.folder)
        XCTAssertNil(model.message)
        world.folder.isBroken = true
        model.chooseFolder(folder)
        XCTAssertTrue(model.message?.contains("cannot be used") ?? false)
    }

    // MARK: the first minutes

    func testOnboarding() async throws {
        let app = try World(self).open(), model = OnboardingModel(app: app)
        XCTAssertFalse(model.canGoBack)
        model.back()
        XCTAssertEqual(model.page, .idea)
        for page in OnboardingModel.Page.allCases.dropFirst() {
            model.next()
            XCTAssertEqual(model.page, page)
        }
        model.next()
        XCTAssertEqual(model.page, .result)
        XCTAssertFalse(model.canGoBack)
        model.back()
        model.back()
        XCTAssertTrue(model.canGoBack)
        model.minutes = 45
        model.bar = .context
        model.finish()
        XCTAssertEqual(app.settings.minutes, 45)
        XCTAssertEqual(app.settings.bar, .context)
        XCTAssertTrue(app.settings.hasFinishedOnboarding)
    }

    func testToday() async throws {
        let world = World(self), app = try world.open()
        await app.refresh()
        let first = try XCTUnwrap(app.today)
        XCTAssertEqual(first.action, .takeLevelTest)
        XCTAssertTrue(first.finish.hasSuffix("more exact after a week of use."))
        let overview = try XCTUnwrap(app.overview)
        func today(reviews: Int = 0, new: Int = 0, waiting: Int = 0) -> Today {
            let plan = Plan(reviews: Array(1...max(1, reviews)).filter { $0 <= reviews }, new: Array(1...max(1, new)).filter { $0 <= new }, checks: [], waiting: waiting, seconds: 600)
            return Today(Overview(date: day(0), edition: 0, known: overview.known, grade: overview.grade, funnel: overview.funnel, plan: plan, forecast: overview.forecast, isForecastEarly: false, streak: 0, answersToday: 0, word: overview.word),
                         session: nil, hasLevel: true, now: day(0), calendar: utc)
        }
        XCTAssertEqual(today().action, .nothing)
        XCTAssertEqual(today(reviews: 1, new: 2).plan, "1 review, 2 new words: about 10 minutes")
        XCTAssertEqual(today(reviews: 3, waiting: 40).plan, "3 reviews: about 10 minutes. 40 reviews will wait")
        XCTAssertFalse(today().finish.contains("a week of use"))
    }

    /// Numbers that were worked out from an older state must not come up after the state changed, as after a restore.
    func testOldNumbersAreNotShown() async throws {
        let app = try levelled(World(self)), slow = Task { await app.refresh() }
        await Task.yield()
        try app.erase()
        await slow.value
        XCTAssertNil(app.overview)
        await app.refresh()
        XCTAssertEqual(app.today?.action, .takeLevelTest)
    }

    func testTheWordOfTheDay() async throws {
        let app = try levelled(World(self)), learner = app.learner, gaps = learner.gaps()
        let first = try XCTUnwrap(learner.wordOfTheDay(gaps, day(3)))
        XCTAssertTrue(gaps.prefix(400).contains(first.word))
        XCTAssertFalse(first.meaning.isEmpty)
        XCTAssertNil(first.claim)
        XCTAssertEqual(learner.wordOfTheDay(gaps, day(3, hour: 23)), first, "the same all day")
        XCTAssertGreaterThan(Set((0..<10).compactMap { learner.wordOfTheDay(gaps, day($0))?.word }).count, 7, "another one each day")
        XCTAssertNil(learner.wordOfTheDay([], day(3)))
        let chosen = WordOfTheDay.Choice(day: day(3), word: app.lexicon.text(first.word), asked: learner.asked(first.word))
        XCTAssertEqual(learner.wordOfTheDay([], day(3, hour: 23), chosen: chosen), first, "though it is no gap any more")
        XCTAssertNil(learner.wordOfTheDay([], day(4), chosen: chosen), "tomorrow another one")
        XCTAssertNil(learner.wordOfTheDay([], day(3), chosen: .init(day: day(3), word: "no such word", asked: 0)))
        // a gap that was missed in a test long ago can be the word of a day like any other
        app.add(answer(chosen.word, .meaning, false, day(0)))
        XCTAssertNil(app.learner.wordOfTheDay([], day(3), chosen: chosen), "it was asked since")
        let missed = WordOfTheDay.Choice(day: day(3), word: chosen.word, asked: app.learner.asked(first.word))
        XCTAssertEqual(app.learner.wordOfTheDay([], day(3), chosen: missed), first)
        app.skip(first.word, true)
        XCTAssertNil(app.learner.wordOfTheDay([], day(3), chosen: missed), "taken off the list")
    }

    /// Every answer moves the gaps, and once another word took the place of the one that was just answered.
    func testTheWordOfTheDayStaysAfterItsAnswer() async throws {
        let world = World(self), app = try levelled(world)
        await app.refresh()
        let first = try XCTUnwrap(app.today?.word)
        XCTAssertNil(first.claim)
        for known in [false, true] { // said before the meaning is shown, and corrected after it
            app.claim(first.word, known)
            await app.refresh()
            XCTAssertEqual(app.today?.word, WordOfTheDay(word: first.word, meaning: first.meaning, claim: known))
        }
        // other answers, enough to move the level far
        for id in app.learner.gaps().prefix(500) where id != first.word { app.claim(id, true) }
        await app.refresh()
        XCTAssertEqual(app.today?.word?.word, first.word)
        app.store.close()
        let again = try world.open()
        await again.refresh()
        XCTAssertEqual(again.today?.word, WordOfTheDay(word: first.word, meaning: first.meaning, claim: true), "after a restart")
        // once it had its lesson, the question whether it is known makes no sense
        again.teach(first.word)
        await again.refresh()
        XCTAssertNotEqual(again.today?.word?.word, first.word)
        XCTAssertNotNil(again.today?.word)
        try again.erase()
        XCTAssertNil(again.choice)
    }

    func testTheDateOfTheEnd() async {
        func text(_ words: Double, minutes: Double) -> String {
            Forecast(.init(words: words, unknown: words / 2, doubt: 0.2, minutes: minutes, regularity: 1, planned: [:], pace: Pace(), retention: 0.9)).wording(day(0), calendar: utc)
        }
        XCTAssertEqual(text(0, minutes: 15), "Your list is finished.")
        XCTAssertEqual(text(20, minutes: 60), "At this pace you finish in January 2026.")
        XCTAssertTrue(text(9000, minutes: 15).hasPrefix("At this pace you finish between "), text(9000, minutes: 15))
        XCTAssertTrue(text(200_000, minutes: 1).contains("more than a hundred years"))
        XCTAssertTrue(text(75_000, minutes: 5.6).hasPrefix("At this pace you finish after "), text(75_000, minutes: 5.6))
    }

    func testResultsInWords() async {
        func result(_ test: String, low: Double? = nil, high: Double? = nil) -> TestResult { TestResult(test: test, date: day(0), seconds: 1, right: 17, asked: 20, low: low, high: high) }
        XCTAssertEqual(result("audit", low: 0.5, high: 0.6).wording, "50% to 60%")
        XCTAssertEqual(result("audit").wording, "0% to 100%")
        XCTAssertEqual(result("level").wording, "17 words")
        XCTAssertEqual(result("quickSort").wording, "17 of 20 known")
        XCTAssertEqual(result("later").wording, "17 of 20")
        XCTAssertNil(result("later").kindOfTest)
        XCTAssertEqual(result("later").title, "")
        XCTAssertNil(result("").kindOfTest)
        XCTAssertNil(result("meaning").subject)
    }
}
