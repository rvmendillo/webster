import XCTest
@testable import LacunaKit

/// The real word database, unpacked by `ios/bootstrap.sh`.
enum Words {
    static let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../Lacuna/Resources/lexicon.sqlite").standardized.path
    static let lexicon: Lexicon = {
        do { return try Lexicon(path: path) } catch { fatalError("Run ios/bootstrap.sh first: \(error)") }
    }()
    static let bank = WordBank(lexicon)
    static let picker = WordPicker(lexicon)
    static let maker = QuestionMaker(lexicon)

    static func id(_ text: String, file: StaticString = #filePath, line: UInt = #line) -> WordID {
        guard let id = lexicon.number(of: text) else {
            XCTFail("\(text) is not in the word database", file: file, line: line)
            return 1
        }
        return id
    }
}

/// A calendar that does not depend on the machine.
let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// Day 0 is 1 January 2026.
func day(_ n: Int, hour: Double = 12) -> Date { Date(timeIntervalSince1970: 1_767_225_600 + Double(n) * 86_400 + hour * 3600) }

func answer(_ word: String, _ kind: Kind, _ isRight: Bool, _ date: Date, _ place: Answer.Place = .practice, seconds: Double = 8, hard: Bool = false) -> Answer {
    Answer(word: word, kind: kind, isRight: isRight, wasHard: hard, seconds: seconds, date: date, place: place)
}

func makeLearner(_ answers: [Answer] = [], cards: [Card] = [], marks: [String: Mark] = [:], settings: Settings = Settings(), calendar: Calendar = utc) -> Learner {
    Learner(lexicon: Words.lexicon, bank: Words.bank, calendar: calendar, saved: SavedProgress(answers: answers, cards: cards, marks: marks, settings: settings))
}

extension XCTestCase {
    func temporaryFolder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func makeStore() throws -> ProgressStore { try ProgressStore(url: temporaryFolder().appendingPathComponent("progress.sqlite")) }

    /// Runs `body` for each number on every core and collects the results.
    func inParallel<T: Sendable>(_ count: Int, _ body: @escaping @Sendable (Int) -> T) -> [T] {
        let box = Box<T>(count)
        DispatchQueue.concurrentPerform(iterations: count) { box.set($0, body($0)) }
        return box.values.compactMap { $0 }
    }
}

private final class Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var values: [T?]
    init(_ count: Int) { values = Array(repeating: nil, count: count) }
    func set(_ i: Int, _ value: T) { lock.withLock { values[i] = value } }
}

// MARK: a phone that is not there

@MainActor final class FakeKeys: KeyKeeper {
    var key: String?
    var isBroken = false
    func read() -> String? { key }
    func write(_ key: String?) -> Bool {
        if !isBroken { self.key = key }
        return !isBroken
    }
}

@MainActor final class FakeSpeaker: Speaker {
    var said: [String] = []
    var stops = 0
    func say(_ text: String) { said.append(text) }
    func stop() { stops += 1 }
}

@MainActor final class FakeReminders: Reminders {
    var minute: Int?
    var isAllowed = true
    func set(_ minute: Int?) async -> Bool {
        if isAllowed || minute == nil { self.minute = minute }
        return isAllowed || minute == nil
    }
}

@MainActor final class FakeFolder: BackupFolder {
    struct Refused: Error {}
    var url: URL?
    var isBroken = false
    var name: String? { url?.lastPathComponent }
    func choose(_ url: URL?) throws {
        if isBroken { throw Refused() }
        self.url = url
    }
    func use(_ body: (URL) throws -> Void) throws {
        guard let url, !isBroken else { throw Refused() }
        try body(url)
    }
}

/// Everything around the app: its files, the time, and the parts of the phone.
@MainActor final class World {
    var now = day(0)
    var seed: UInt64 = 1
    let keys = FakeKeys(), speaker = FakeSpeaker(), reminders = FakeReminders(), folder = FakeFolder()
    let file: URL
    var merriamWebster = MerriamWebster(fetch: { _ in throw URLError(.notConnectedToInternet) })

    init(_ test: XCTestCase) { file = test.temporaryFolder().appendingPathComponent("progress.sqlite") }

    var services: Services {
        Services(now: { self.now }, seed: { self.seed += 1; return self.seed }, keys: keys, speaker: speaker, reminders: reminders, folder: folder, merriamWebster: merriamWebster)
    }

    /// Opens the app, as after a start.
    func open(file line: StaticString = #filePath, line number: UInt = #line) async throws -> AppModel {
        let opening = Opening(words: Words.path, progress: file, services: services, calendar: utc)
        await opening.open()
        guard case .ready(let app) = opening.state else {
            XCTFail("\(opening.state)", file: line, line: number)
            throw URLError(.cannotOpenFile)
        }
        return app
    }

    /// Lets time pass.
    func wait(_ seconds: Double) { now += seconds }
}

extension SessionModel {
    /// The question on the screen.
    var question: QuestionModel? { if case .question(let model) = screen { model } else { nil } }
    var lesson: WordPage? { if case .lesson(let page) = screen { page } else { nil } }
    var summary: Summary? { if case .summary(let summary) = screen { summary } else { nil } }
}

extension TestModel {
    var question: QuestionModel? { if case .question(let model) = screen { model } else { nil } }
    var result: Outcome? { if case .result(let outcome) = screen { outcome } else { nil } }
}

extension QuestionModel {
    /// Answers as someone would who knows the word, or who does not.
    func answer(right: Bool) {
        switch question.body {
        case .choice(let choice): choose(right ? choice.answer : (choice.answer + 1) % choice.options.count)
        case .typed(let task):
            typed = right ? task.accepted[0] : "zzz"
            submit()
        case .passage(let task):
            for (gap, word) in task.answers.enumerated() {
                select(gap: gap)
                place(right ? task.bank.firstIndex(of: word)! : task.bank.firstIndex { $0 != word }!)
            }
            check()
        }
    }
}
