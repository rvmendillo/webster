import Foundation
import Observation

/// What can be done in Settings, apart from the simple choices, which the screen writes to `AppModel.change`.
@Observable @MainActor
public final class SettingsModel {
    /// A backup that was chosen and checked, and waits for the user's yes.
    public struct Candidate: Equatable, Sendable {
        public let url: URL
        public let summary: Backup.Summary
    }

    public private(set) var hasKey: Bool
    public private(set) var folder: String?
    /// The answer to what was done last.
    public private(set) var message: String?
    public private(set) var candidate: Candidate?
    @ObservationIgnored private let app: AppModel

    public init(app: AppModel) {
        self.app = app
        hasKey = app.services.keys.read() != nil
        folder = app.services.folder.name
    }

    // MARK: Merriam-Webster

    /// Lookups made today.
    public var lookups: Int { app.learner.calendar.isDate(app.quota.day, inSameDayAs: app.now) ? app.quota.used : 0 }

    /// Keeps the user's key. An empty text removes it.
    public func save(key: String) {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.isEmpty || MerriamWebster.isPlausible(key: key) else {
            message = "This does not look like a key. Copy the Collegiate key from your account at dictionaryapi.com: 36 letters, digits and hyphens."
            return
        }
        guard app.services.keys.write(key.isEmpty ? nil : key) else {
            message = "The key could not be saved in the Keychain."
            return
        }
        hasKey = !key.isEmpty
        message = hasKey ? "The key is saved on this device only." : "The key was removed."
        app.entries = [:]
    }

    // MARK: reminder

    public func setReminder(_ minute: Int?) async {
        let isAllowed = await app.services.reminders.set(minute)
        var settings = app.settings
        settings.reminder = isAllowed ? minute : nil
        app.change(settings)
        message = isAllowed ? nil : "Notifications are off for Lacuna. Allow them in the Settings app of your device, then try again."
    }

    // MARK: backup

    public func makeBackup() -> URL? {
        do {
            message = nil
            return try app.makeBackup()
        } catch {
            message = "The backup could not be written. Free some space and try again."
            return nil
        }
    }

    /// Checks a file before anything changes.
    public func check(_ url: URL) {
        do {
            candidate = Candidate(url: url, summary: try Backup.inspect(url))
            message = nil
        } catch {
            candidate = nil
            message = (error as? BackupError)?.message ?? "The file could not be read."
        }
    }

    public func forgetCandidate() { candidate = nil }

    /// Replaces all progress by a checked backup. The caller names it, because the dialog that asks forgets the candidate as it closes.
    public func restore(_ chosen: Candidate) async {
        candidate = nil
        do {
            try app.restore(chosen.url)
            message = "Your progress was restored."
            _ = await app.services.reminders.set(app.settings.reminder)
        } catch {
            message = "The backup could not be restored. Your progress is as it was."
        }
    }

    public func chooseFolder(_ url: URL?) {
        do {
            try app.services.folder.choose(url)
            folder = app.services.folder.name
            message = folder.map { "A copy of your progress goes to “\($0)” after every session." }
            app.copyToFolder()
        } catch {
            message = "This folder cannot be used. Choose another one."
        }
    }

    public func erase() async {
        do {
            try app.erase()
            _ = await app.services.reminders.set(nil)
            message = "All progress was erased."
        } catch {
            message = "The progress could not be erased. Close Lacuna and try again."
        }
    }
}
