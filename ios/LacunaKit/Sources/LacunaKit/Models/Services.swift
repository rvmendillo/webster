import Foundation

/// What only the phone can do. The app brings the real things, and tests bring fakes.
@MainActor
public struct Services {
    /// The time now. Tests set it.
    public var now: @MainActor () -> Date
    /// A new number for every test and session, so that no two are the same.
    public var seed: @MainActor () -> UInt64
    public var keys: any KeyKeeper
    public var speaker: any Speaker
    public var reminders: any Reminders
    public var folder: any BackupFolder
    public var merriamWebster: MerriamWebster

    public init(now: @escaping @MainActor () -> Date = { Date() }, seed: @escaping @MainActor () -> UInt64 = { .random(in: 0 ... .max) }, keys: any KeyKeeper, speaker: any Speaker,
                reminders: any Reminders, folder: any BackupFolder, merriamWebster: MerriamWebster = MerriamWebster()) {
        (self.now, self.seed, self.keys, self.speaker) = (now, seed, keys, speaker)
        (self.reminders, self.folder, self.merriamWebster) = (reminders, folder, merriamWebster)
    }
}

/// Keeps the Merriam-Webster key: in the Keychain, on this device only.
@MainActor
public protocol KeyKeeper: AnyObject {
    func read() -> String?
    /// Nil removes the key. False when it could not be saved.
    func write(_ key: String?) -> Bool
}

/// Says a word aloud.
@MainActor
public protocol Speaker: AnyObject {
    func say(_ text: String)
    func stop()
}

/// One notification a day.
@MainActor
public protocol Reminders: AnyObject {
    /// Minutes after midnight, or nil for none. False when the user does not allow notifications.
    func set(_ minute: Int?) async -> Bool
}

/// A folder the user picked, for copies of their progress.
@MainActor
public protocol BackupFolder: AnyObject {
    var name: String? { get }
    /// Nil forgets the folder.
    func choose(_ url: URL?) throws
    /// Opens the folder for as long as `body` runs.
    func use(_ body: (URL) throws -> Void) throws
}
