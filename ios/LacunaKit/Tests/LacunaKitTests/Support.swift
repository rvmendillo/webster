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

func day(_ n: Int, hour: Double = 12) -> Date { Date(timeIntervalSince1970: 1_767_225_600 + Double(n) * 86_400 + hour * 3600) } // from 1 January 2026

extension XCTestCase {
    func temporaryFolder() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func makeStore() throws -> ProgressStore { try ProgressStore(url: temporaryFolder().appendingPathComponent("progress.sqlite")) }

    func makeLearner(_ store: ProgressStore? = nil) throws -> Learner {
        try Learner(lexicon: Words.lexicon, store: store ?? makeStore(), bank: Words.bank, calendar: utc)
    }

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
