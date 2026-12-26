import Foundation
import LacunaKit

/// The folder the user picked for copies of their progress, such as one in iCloud Drive. iOS lets the app use only this folder.
@MainActor
final class CopyFolder: BackupFolder {
    private static let name = "copyFolder"

    private var bookmark: Data? {
        get { UserDefaults.standard.data(forKey: Self.name) }
        set { UserDefaults.standard.set(newValue, forKey: Self.name) }
    }

    private func resolve() -> URL? {
        guard let bookmark else { return nil }
        var isStale = false
        return try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale)
    }

    var name: String? { bookmark == nil ? nil : resolve()?.lastPathComponent ?? "a folder that cannot be found" }

    func choose(_ url: URL?) throws {
        guard let url else {
            bookmark = nil
            return
        }
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { url.stopAccessingSecurityScopedResource() }
        bookmark = try url.bookmarkData()
    }

    func use(_ body: (URL) throws -> Void) throws {
        guard let url = resolve() else { throw CocoaError(.fileNoSuchFile) }
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { url.stopAccessingSecurityScopedResource() }
        try body(url)
    }
}
