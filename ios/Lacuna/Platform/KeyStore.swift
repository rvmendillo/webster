import Foundation
import LacunaKit
import Security

/// Keeps the user's Merriam-Webster key in the Keychain: on this device only, never synced, never in a backup.
@MainActor
final class KeyStore: KeyKeeper {
    private let item: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.lacuna.merriam-webster",
        kSecAttrAccount as String: "collegiate",
    ]

    func read() -> String? {
        let query = item.merging([kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]) { $1 }
        var found: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func write(_ key: String?) -> Bool {
        let removed = SecItemDelete(item as CFDictionary)
        guard let key else { return removed == errSecSuccess || removed == errSecItemNotFound }
        let new = item.merging([kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }
}
