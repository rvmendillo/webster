#if UITESTS
import Foundation
import LacunaKit

/// The app as UI tests start it. Only the build configuration UITests has this file.
///
/// -fresh            forget all progress first
/// -learner          prepared progress: a level, some taught words, a few days of use
/// -day N            the clock is N days ahead
/// -dark             dark, whatever the simulator says
/// -key              a key is saved, and Merriam-Webster is played by made-up replies
@MainActor
enum Rehearsal {
    static var backup: URL?
    private static let arguments = ProcessInfo.processInfo.arguments
    static var isDark: Bool { arguments.contains("-dark") }

    static func opening() -> Opening {
        let folder = URL.applicationSupportDirectory.appendingPathComponent("Rehearsal", isDirectory: true), file = folder.appendingPathComponent("progress.sqlite")
        if arguments.contains("-fresh") { try? FileManager.default.removeItem(at: folder) }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if arguments.contains("-learner") {
            let start = ContinuousClock.now
            try? prepare(file)
            print("PREPARED in \(ContinuousClock.now - start)") // not part of the real app
        }
        let ahead = arguments.firstIndex(of: "-day").flatMap { arguments.indices.contains($0 + 1) ? Double(arguments[$0 + 1]) : nil } ?? 0
        let services = Services(now: { Date().addingTimeInterval(ahead * 86_400) }, keys: Keys(arguments.contains("-key") ? key : nil), speaker: Quiet(), reminders: Allowed(), folder: NoFolder(),
                                merriamWebster: MerriamWebster(fetch: reply))
        return Opening(words: Files.words, progress: file, services: services)
    }

    /// A learner who knows about half of the dictionary, and was taught some words three days ago.
    private static func prepare(_ file: URL) throws {
        let lexicon = try Lexicon(path: Files.words), store = try ProgressStore(url: file)
        defer { store.close() }
        guard try store.answers().isEmpty else { return }
        var learner = Learner(lexicon: lexicon, bank: WordBank(lexicon), calendar: .current)
        let start = Date().addingTimeInterval(-3 * 86_400)
        let heads = stride(from: 1, through: lexicon.count, by: 1300).compactMap { id in (id..<min(id + 200, lexicon.count)).first { lexicon.isHead($0) && lexicon.tier($0) == .core && !lexicon.isOffensive($0) } }
        var changes = learner.add(heads.map { Answer(word: lexicon.text($0), kind: .claim, isRight: lexicon.difficulty($0) < -0.5, seconds: 2, date: start, place: .levelTest) })
        for id in learner.gaps().prefix(12) { changes += learner.teach(id, at: start) }
        changes.append(.day(learner.note(start)))
        var settings = learner.settings
        settings.hasFinishedOnboarding = true
        settings.minutes = 5
        changes += learner.change(settings)
        try store.save(changes)
    }

    // MARK: a phone that asks nothing

    private static let key = "00000000-1111-2222-3333-444444444444"

    /// Made-up entries in their documented format. Nothing is sent.
    @Sendable private static func reply(_ request: URLRequest) async throws -> (Data, Int) {
        guard let url = request.url, url.path.contains("/json/") else { return (picture, 200) }
        let word = url.lastPathComponent
        return (Data(#"[{"meta": {"id": "\#(word):1", "offensive": false}, "hwi": {"hw": "\#(word)", "prs": [{"mw": "ˈmād-ˌəp"}]}, "fl": "noun", "def": [{"sseq": [[["sense", {"sn": "1", "dt": [["text", "{bc}a made-up entry for {it}tests{/it}"], ["vis", [{"t": "not a real {wi}entry{/wi}"}]]]}]]]}]}]"#.utf8), 200)
    }

    /// One grey point, in the place of the logo.
    private static let picture = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPj/HwADBwIAMCbHYQAAAABJRU5ErkJggg==") ?? Data()

    private final class Keys: KeyKeeper {
        private var key: String?
        init(_ key: String?) { self.key = key }
        func read() -> String? { key }
        func write(_ key: String?) -> Bool {
            self.key = key
            return true
        }
    }

    private final class Quiet: Speaker {
        func say(_ text: String) {}
        func stop() {}
    }

    private final class Allowed: Reminders {
        func set(_ minute: Int?) async -> Bool { true }
    }

    private final class NoFolder: BackupFolder {
        var name: String? { nil }
        func choose(_ url: URL?) throws {}
        func use(_ body: (URL) throws -> Void) throws {}
    }
}
#endif
