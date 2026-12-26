import XCTest
@testable import LacunaKit

/// Saving progress: every change is written at once, and an old or broken file does no harm.
final class ProgressStoreTests: XCTestCase {
    private let card = Card(word: "glacier", memory: Memory(stability: 2.5, difficulty: 6), last: day(1), due: day(4), taught: day(0))

    func testEverythingComesBack() throws {
        let store = try makeStore()
        var settings = Settings()
        settings.minutes = 30
        settings.bar = .context
        var session = Session(plan: Plan(reviews: [Words.id("house")], new: [], checks: [], waiting: 0, seconds: 10), lexicon: Words.lexicon, isCertain: { _ in false }, started: day(0), seed: 9)
        session.answer(right: true, isProven: true)
        let answers = [answer("obdurate", .meaning, true, day(0), .check, seconds: 4.5, hard: true), answer("glacier", .claim, false, day(1), .quickSort)]
        let result = TestResult(test: "audit", date: day(2), seconds: 200, right: 30, asked: 50, low: 0.5, high: 0.7, missed: ["obdurate", "ice"])
        let older = TestResult(test: "field:Food and drink", date: day(1), seconds: 90, right: 3, asked: 20)
        let note = DayNote(day: utc.startOfDay(for: day(1)), known: 31_000.5, low: 30_000, high: 32_000, mastered: 4, learning: 9)
        try store.save(answers.map(Change.answer) + [.card(card), .mark("house", .skipped), .result(older), .result(result), .day(note), .settings(settings), .session(session), .quota(.init(day: day(0), used: 7)), .choice(.init(day: day(0), word: "house", asked: 2))])
        store.close()

        let again = try ProgressStore(url: store.url), saved = try again.progress()
        XCTAssertEqual(saved.answers, answers)
        XCTAssertEqual(saved.cards, [card])
        XCTAssertEqual(saved.marks, ["house": .skipped])
        XCTAssertEqual(saved.settings, settings)
        XCTAssertEqual(try again.session(), session)
        XCTAssertEqual(try again.quota(), .init(day: day(0), used: 7))
        XCTAssertEqual(try again.choice(), .init(day: day(0), word: "house", asked: 2))
        XCTAssertEqual(try again.days(), [note])
        let results = try again.results()
        XCTAssertEqual(results.map(\.test), ["audit", "field:Food and drink"], "the newest first")
        XCTAssertEqual(results[0].missed, ["obdurate", "ice"])
        XCTAssertEqual(results[0].low, 0.5)
        XCTAssertNil(results[1].high)

        try again.save([.takeBack(answers[1]), .mark("house", nil), .session(nil), .day(DayNote(day: note.day, known: 1, low: 0, high: 2, mastered: 0, learning: 0))])
        XCTAssertEqual(try again.answers(), [answers[0]])
        XCTAssertEqual(try again.marks(), [:])
        XCTAssertNil(try again.session())
        XCTAssertEqual(try again.days().map(\.known), [1], "one note a day")
    }

    func testANewFileIsEmpty() throws {
        let store = try makeStore()
        XCTAssertEqual(try store.progress().answers, [])
        XCTAssertEqual(try store.progress().settings, Settings())
        XCTAssertNil(try store.session())
        XCTAssertEqual(try store.quota().used, 0)
        XCTAssertEqual(try store.results(), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: store.url.deletingLastPathComponent().path), ["progress.sqlite"], "nothing is left in side files")
    }

    func testAllOrNothing() throws {
        let store = try makeStore()
        try store.database.execute("CREATE TRIGGER stop BEFORE INSERT ON card BEGIN SELECT RAISE(ABORT, 'no'); END")
        XCTAssertThrowsError(try store.save([.answer(answer("house", .meaning, true, day(0))), .card(card)]))
        XCTAssertEqual(try store.answers(), [])
    }

    func testWhatALaterVersionSavedIsLeftOut() throws {
        let store = try makeStore()
        try store.save([.answer(answer("house", .meaning, true, day(0))), .answer(answer("ice", .meaning, true, day(1)))])
        try store.database.execute("UPDATE answer SET kind = 99 WHERE word = 'ice'; INSERT INTO mark VALUES ('ice', 7); INSERT INTO setting VALUES ('settings', '{\"minutes\": 9999, \"bar\": 8, \"tiers\": []}'), ('session', 'nonsense')")
        XCTAssertEqual(try store.answers().map(\.word), ["house"])
        XCTAssertEqual(try store.marks(), [:])
        XCTAssertNil(try store.session())
        let settings = try store.progress().settings
        XCTAssertEqual([settings.minutes, settings.bar.rawValue, settings.tiers.count], [240, 0, 3])
    }

    func testAFileOfSomethingElseIsNotTouched() throws {
        let folder = temporaryFolder(), other = folder.appendingPathComponent("other.sqlite")
        let database = try Database(path: other.path, mode: .readWrite)
        try database.execute("CREATE TABLE t (a); PRAGMA user_version = 3")
        database.close()
        XCTAssertThrowsError(try ProgressStore(url: other)) { XCTAssertEqual($0 as? BackupError, .notOurs) }
        let newer = try makeStore()
        try newer.database.execute("PRAGMA user_version = 99")
        newer.close()
        XCTAssertThrowsError(try ProgressStore(url: newer.url)) { XCTAssertEqual($0 as? BackupError, .tooNew) }
    }

    func testSettings() throws {
        var settings = Settings()
        XCTAssertEqual(settings.tiers, Set(Tier.allCases))
        XCTAssertEqual(settings.bar, .meaning)
        settings.tiers = [.old]
        settings.includesDerived = true
        settings.checksEveryWord = true
        settings.includesOffensive = true
        settings.retention = 0.85
        settings.reminder = 480
        settings.hasFinishedOnboarding = true
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)), settings)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: Data("{}".utf8)), Settings(), "an old file has fewer settings")
        let odd = try JSONDecoder().decode(Settings.self, from: Data(#"{"minutes": -3, "retention": 7, "reminder": 5000}"#.utf8))
        XCTAssertEqual([odd.minutes, odd.reminder ?? 0], [1, 1439])
        XCTAssertEqual(odd.retention, 0.95)
        XCTAssertTrue(Settings.minuteChoices.contains(Settings().minutes) && Settings.retentionChoices.contains(Settings().retention))
    }

    func testAnAnswerHasAGrade() {
        XCTAssertEqual(answer("a", .meaning, false, day(0)).grade, .again)
        XCTAssertEqual(answer("a", .meaning, true, day(0), hard: true).grade, .hard)
        XCTAssertEqual(answer("a", .meaning, true, day(0)).grade, .good)
    }
}

/// A backup is a file from outside, so nothing in it is trusted.
final class BackupTests: XCTestCase {
    private func backup(_ change: String? = nil) throws -> URL {
        let store = try makeStore(), url = temporaryFolder().appendingPathComponent("Lacuna 2026-01-01.lacuna")
        try store.save([.answer(answer("house", .meaning, true, day(3))), .answer(answer("ice", .claim, true, day(1))),
                        .card(Card(word: "house", memory: Memory(stability: 1, difficulty: 5), last: day(3), due: day(4), taught: day(3)))])
        if let change { try store.database.execute(change) }
        try Backup.write(store, to: url)
        return url
    }

    func testWriteInspectRestore() throws {
        let url = try backup(), summary = try Backup.inspect(url)
        XCTAssertEqual(summary, Backup.Summary(answers: 2, words: 1, last: day(3)))
        let target = try makeStore()
        try target.save([.answer(answer("old", .meaning, true, day(0)))])
        target.close()
        try Backup.restore(url, over: target.url)
        XCTAssertEqual(try ProgressStore(url: target.url).answers().map(\.word), ["ice", "house"])
        let fresh = temporaryFolder().appendingPathComponent("progress.sqlite")
        try Backup.restore(url, over: fresh)
        XCTAssertEqual(try ProgressStore(url: fresh).answers().count, 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: fresh.deletingLastPathComponent().path), ["progress.sqlite"])
        XCTAssertNil(try Backup.inspect({ let store = try makeStore(), url = temporaryFolder().appendingPathComponent("b"); try Backup.write(store, to: url); return url }()).last)
    }

    func testAnythingWrongIsRefused() throws {
        let folder = temporaryFolder(), text = folder.appendingPathComponent("text.lacuna")
        try Data("this is not a database, but long enough to look like something".utf8).write(to: text)
        var broken = try Data(contentsOf: backup("INSERT INTO answer (word, kind, right, hard, seconds, at, place) WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < 5000) SELECT 'word' || i, 1, 1, 0, 1, i, 1 FROM n"))
        for i in broken.indices where i > 6000 && i % 97 == 0 { broken[i] = broken[i] &+ 113 }
        let damaged = folder.appendingPathComponent("damaged.lacuna")
        try broken.write(to: damaged)
        let cut = folder.appendingPathComponent("cut.lacuna")
        try broken.prefix(9000).write(to: cut)
        for (url, error) in [(text, BackupError.notOurs), (folder.appendingPathComponent("missing.lacuna"), .notOurs), (damaged, .damaged), (try backup("PRAGMA user_version = 9"), .tooNew),
                             (try backup("PRAGMA application_id = 5"), .notOurs), (try backup("CREATE TRIGGER t AFTER INSERT ON answer BEGIN DELETE FROM card; END"), .notOurs),
                             (try backup("CREATE VIEW v AS SELECT * FROM answer"), .notOurs), (try backup("CREATE TABLE more (a)"), .notOurs), (try backup("DROP TABLE day"), .notOurs)] {
            XCTAssertThrowsError(try Backup.inspect(url), url.lastPathComponent) { XCTAssertEqual($0 as? BackupError, error, "\(url.lastPathComponent) \($0)") }
            let store = try makeStore()
            XCTAssertThrowsError(try Backup.restore(url, over: store.url))
            XCTAssertEqual(try store.answers(), [], "the old file stays")
        }
        XCTAssertThrowsError(try Backup.inspect(cut))
        for error in [BackupError.notOurs, .tooNew, .damaged] { XCTAssertFalse(error.message.isEmpty) }
    }

    func testNamesAndOldCopies() throws {
        XCTAssertEqual(Backup.name(day(8), calendar: utc), "Lacuna 2026-01-09.lacuna")
        let folder = temporaryFolder(), names = (1...9).map { "Lacuna 2026-01-0\($0).lacuna" } + ["Lacuna notes.lacuna", "Other 2020-01-01.lacuna", "Lacuna 2020-01-01.lacuna.txt"]
        for name in names { try Data().write(to: folder.appendingPathComponent(name)) }
        try Backup.removeOldCopies(in: folder)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), Set(names.dropFirst(2)), "seven of ours, and nothing else is touched")
    }

    /// A file from before the level counted every word: nothing is lost, but its days are not drawn on the new scale.
    func testAnOlderFileMovesToTheNewScale() throws {
        let url = temporaryFolder().appendingPathComponent("old.sqlite")
        let old = try Database(path: url.path, mode: .readWrite)
        try old.execute(ProgressStore.schema.replacing(",\n  scale INTEGER NOT NULL DEFAULT 1", with: "") + "PRAGMA application_id = \(ProgressStore.application); PRAGMA user_version = 1")
        try old.run("INSERT INTO day VALUES (?,1,1,1,0,0)", .date(day(0, hour: 0)))
        try old.run("INSERT INTO setting VALUES ('settings', '{\"minutes\":30,\"tiers\":[0,1]}')")
        old.close()
        for _ in 0..<2 {
            let store = try ProgressStore(url: url)
            XCTAssertEqual(try store.progress().settings.tiers, Set(Tier.allCases))
            XCTAssertEqual(try store.progress().settings.minutes, 30)
            XCTAssertEqual(try store.days(), [])
            XCTAssertEqual(try store.database.first("SELECT count(*) FROM day") { $0.int(0) }, 1, "kept")
            store.close()
        }
        let store = try ProgressStore(url: url), note = DayNote(day: day(1, hour: 0), known: 5, low: 4, high: 6, mastered: 1, learning: 2)
        try store.save([.day(note)])
        XCTAssertEqual(try store.days(), [note])
    }
}
