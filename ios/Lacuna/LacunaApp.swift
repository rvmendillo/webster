import LacunaKit
import SwiftUI

@main
struct LacunaApp: App {
    @State private var opening: Opening

    init() {
        #if UITESTS
        _opening = State(initialValue: Rehearsal.opening())
        #else
        _opening = State(initialValue: Opening(words: Files.words, progress: Files.progress, services: .phone))
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView(opening: opening)
                .tint(.brand(.amber))
                #if UITESTS
                .preferredColorScheme(Rehearsal.isDark ? .dark : nil)
                #endif
        }
    }
}

/// Where the two files are.
enum Files {
    /// The word database, in the app itself and never changed.
    static let words = Bundle.main.path(forResource: "lexicon", ofType: "sqlite") ?? ""

    /// The user's progress. It cannot be opened while the phone is locked, and it is part of the phone's own backup.
    static var progress: URL {
        let folder = URL.applicationSupportDirectory.appendingPathComponent("Progress", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUnlessOpen])
        return folder.appendingPathComponent("progress.sqlite")
    }
}

extension Services {
    static var phone: Services { Services(keys: KeyStore(), speaker: Voice(), reminders: DailyReminder(), folder: CopyFolder()) }
}
