import XCTest
@testable import LacunaKit

/// Opening the files, and what happens when one of them is broken.
@MainActor final class OpeningTests: XCTestCase {
    private func opening(_ world: World, words: String = Words.path) -> Opening { Opening(words: words, progress: world.file, services: world.services, calendar: utc) }

    private func message(_ opening: Opening) -> String { if case .failed(let text) = opening.state { text } else { "\(opening.state)" } }

    private func app(_ opening: Opening) -> AppModel? { if case .ready(let app) = opening.state { app } else { nil } }

    func testANewUser() async throws {
        let world = World(self), one = opening(world)
        await one.open()
        let app = try XCTUnwrap(app(one), message(one))
        XCTAssertEqual(app.lexicon.count, Words.lexicon.count)
        XCTAssertEqual(app.results, [])
        XCTAssertNil(app.session)
        XCTAssertFalse(app.settings.hasFinishedOnboarding)
    }

    func testABrokenProgressFile() async throws {
        let world = World(self)
        try Data(repeating: 65, count: 5000).write(to: world.file)
        let one = opening(world)
        await one.open()
        XCTAssertEqual(message(one), Opening.damaged)
        // a backup takes its place
        let other = try makeStore(), backup = temporaryFolder().appendingPathComponent("b.lacuna")
        try other.save([.answer(answer("house", .meaning, true, day(0)))])
        try Backup.write(other, to: backup)
        await one.restore(temporaryFolder().appendingPathComponent("missing"))
        XCTAssertEqual(message(one), BackupError.notOurs.message)
        await one.restore(backup)
        XCTAssertEqual(app(one)?.learner.days.count, 1)
    }

    func testAFileOfAnotherProgram() async throws {
        let world = World(self), other = try Database(path: world.file.path, mode: .readWrite)
        try other.execute("PRAGMA application_id = 5; PRAGMA user_version = 1; CREATE TABLE t (a)")
        other.close()
        let one = opening(world)
        await one.open()
        XCTAssertEqual(message(one), Opening.damaged)
    }

    func testThePhoneTellsTheTime() {
        let services = Services(keys: FakeKeys(), speaker: FakeSpeaker(), reminders: FakeReminders(), folder: FakeFolder())
        XCTAssertLessThan(abs(services.now().timeIntervalSinceNow), 5)
        XCTAssertNotEqual(services.seed(), services.seed())
    }

    func testStartingAgainDeletesNothing() async throws {
        let world = World(self)
        try Data(repeating: 65, count: 5000).write(to: world.file)
        let one = opening(world)
        await one.open()
        await one.startAgain()
        XCTAssertNotNil(app(one), message(one))
        let files = try FileManager.default.contentsOfDirectory(atPath: world.file.deletingLastPathComponent().path)
        XCTAssertEqual(files.count, 2)
        XCTAssertTrue(files.contains { $0.hasPrefix("progress damaged") })
    }

    func testOtherTroubles() async throws {
        let world = World(self), newer = try ProgressStore(url: world.file)
        try newer.database.execute("PRAGMA user_version = 9")
        newer.close()
        let one = opening(world)
        await one.open()
        XCTAssertTrue(message(one).contains("newer version"), message(one))
        let two = opening(World(self), words: "/nowhere")
        await two.open()
        XCTAssertTrue(message(two).contains("could not open its files"), message(two))
    }
}

/// Everything the screens do to progress, saved and read again.
@MainActor final class AppModelTests: XCTestCase {
    private func levelled(_ world: World, limit: Double = 0) throws -> AppModel {
        let app = try world.open()
        var random = SeededGenerator(seed: 8)
        app.add(stride(from: limit - 4, through: limit + 4, by: 0.2).compactMap { difficulty in
            Words.picker.word(near: difficulty, &random, where: { _ in true }).map { answer(app.lexicon.text($0), .meaning, app.lexicon.difficulty($0) < limit, world.now, .levelTest) }
        })
        return app
    }

    func testAnswersSurviveARestart() async throws {
        let world = World(self), app = try levelled(world)
        app.teach(Words.id("obdurate"))
        app.skip(Words.id("glacier"), true)
        var settings = app.settings
        settings.minutes = 30
        app.change(settings)
        app.add(TestResult(test: "meaning", date: world.now, seconds: 60, right: 7, asked: 10))
        let again = try world.open()
        XCTAssertEqual(again.learner.records, app.learner.records)
        XCTAssertEqual(again.learner.cards, app.learner.cards)
        XCTAssertEqual(again.learner.skipped, [Words.id("glacier")])
        XCTAssertEqual(again.settings, settings)
        XCTAssertEqual(again.results.map(\.test), ["meaning"])
        XCTAssertEqual(again.days.count, 1)
        XCTAssertEqual(again.lastResult(of: .meaning)?.right, 7)
        XCTAssertNil(again.lastResult(of: .audit))
        app.skip(Words.id("glacier"), false)
        XCTAssertEqual(try world.open().learner.skipped, [])
    }

    func testAFullDisk() async throws {
        let world = World(self), app = try world.open(), pages = try app.store.database.first("PRAGMA page_count") { $0.int(0) }!
        try app.store.database.execute("PRAGMA max_page_count = \(pages)")
        for n in 0..<200 { app.add(answer("house", .meaning, true, day(0, hour: Double(n) / 100))) }
        XCTAssertTrue(app.notice?.contains("device is full") ?? false, app.notice ?? "-")
        XCTAssertLessThan(try app.store.answers().count, 200)
        try app.store.database.execute("PRAGMA max_page_count = 100000")
        app.add(answer("house", .reverse, true, day(1)))
        XCTAssertNil(app.notice)
        XCTAssertEqual(try app.store.answers().count, 201, "nothing was lost")
    }

    func testAnotherTrouble() async throws {
        let app = try World(self).open()
        try app.store.database.execute("CREATE TRIGGER stop BEFORE INSERT ON answer BEGIN SELECT RAISE(ABORT, 'no'); END")
        app.add(answer("house", .meaning, true, day(0)))
        XCTAssertTrue(app.notice?.contains("could not be saved yet") ?? false)
        try app.store.database.execute("DROP TRIGGER stop")
        app.teach(Words.id("house"))
        XCTAssertNil(app.notice)
        XCTAssertEqual(try app.store.answers().count, 1)
    }

    func testTodayAndTheSessionItPromises() async throws {
        let world = World(self), app = try levelled(world)
        XCTAssertNil(app.today)
        await app.refresh()
        let overview = try XCTUnwrap(app.overview), today = try XCTUnwrap(app.today)
        XCTAssertEqual(today.action, .start)
        XCTAssertTrue(today.known.contains(" of "))
        XCTAssertEqual(overview.answersToday, app.learner.days.values.reduce(0, +))
        XCTAssertEqual(overview.streak, 1)
        app.startSession()
        XCTAssertEqual(app.session?.steps.count, overview.plan.reviews.count + overview.plan.new.count + overview.plan.checks.count, "what was shown is what comes")
        XCTAssertEqual(app.today?.action, .goOn)
        app.endSession()
        app.startSession(minutes: 5)
        XCTAssertLessThan(app.session!.steps.count, overview.plan.new.count + overview.plan.checks.count)
        app.endSession()
        app.add(answer("house", .meaning, true, world.now))
        app.startSession()
        XCTAssertNotNil(app.session, "the overview is old, so there is a new plan")
        XCTAssertEqual(try world.open().session, app.session, "a session is saved")
    }

    func testStudyingSomeWords() async throws {
        let app = try World(self).open()
        app.teach(Words.id("glacier"))
        app.study([Words.id("obdurately"), Words.id("obdurate"), Words.id("glacier")])
        XCTAssertEqual(app.session?.steps, [.review("glacier"), .check("obdurate")], "a derived word brings the head of its family, once")
        app.skip(Words.id("obdurate"), true)
        XCTAssertEqual(app.session?.steps, [.review("glacier")])
        app.study([])
        XCTAssertEqual(app.session?.steps, [.review("glacier")], "an open session stays")
        app.endSession()
        app.study([])
        XCTAssertNil(app.session, "nothing to study")
        app.change { $0.beSilent() }
        XCTAssertNil(app.session)
    }

    func testBackupEraseRestore() async throws {
        let world = World(self), app = try levelled(world), backup = try app.makeBackup()
        addTeardownBlock { try? FileManager.default.removeItem(at: backup) }
        XCTAssertEqual(backup.lastPathComponent, "Lacuna 2026-01-01.lacuna")
        let before = app.learner.records
        try app.erase()
        XCTAssertEqual(app.learner.records, [:])
        XCTAssertEqual(app.results, [])
        XCTAssertThrowsError(try app.restore(URL(fileURLWithPath: "/nowhere")))
        XCTAssertEqual(app.learner.records, [:])
        try app.restore(backup)
        XCTAssertEqual(app.learner.records, before)
        app.add(answer("house", .meaning, true, world.now))
        XCTAssertNil(app.notice, "the new file can be written")
        // the file vanishes at the worst moment
        app.store.close()
        try FileManager.default.removeItem(at: world.file.deletingLastPathComponent())
        XCTAssertThrowsError(try app.erase())
        XCTAssertTrue(app.notice?.contains("could not be opened again") ?? false)
    }

    func testCopiesInAFolder() async throws {
        let world = World(self), app = try levelled(world), folder = temporaryFolder()
        app.copyToFolder()
        XCTAssertNil(app.notice, "no folder, no copy")
        world.folder.url = folder
        app.study([Words.id("house")])
        app.endSession()
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["Lacuna 2026-01-01.lacuna"])
        XCTAssertNil(app.session)
        world.folder.isBroken = true
        app.copyToFolder()
        XCTAssertTrue(app.notice?.contains("folder you chose") ?? false)
    }
}
