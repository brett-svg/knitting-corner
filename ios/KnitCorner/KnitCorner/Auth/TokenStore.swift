import Foundation
import Security

/// Somewhere to keep the session token between launches.
protocol TokenStore {
    func load() throws -> String?
    func save(_ token: String) throws
    func delete() throws
}

nonisolated struct KeychainError: Error, Equatable, LocalizedError {
    let status: OSStatus
    var errorDescription: String? {
        String(localized: "Couldn't access secure storage on this iPhone (error \(status)).")
    }
}

/// Stores the token in the Keychain, iOS's encrypted store for secrets.
///
/// `AfterFirstUnlockThisDeviceOnly` means the token can be read once the phone has been unlocked
/// once since boot, and is never included in backups or synced to other devices.
struct KeychainTokenStore: TokenStore {
    var service = "com.brettmeadors.KnitCorner"
    var account = "session-token"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    func load() throws -> String? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw KeychainError(status: status) }
        guard let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func save(_ token: String) throws {
        let data = Data(token.utf8)
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = query
            add[kSecValueData as String] = data
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(add as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw KeychainError(status: addStatus) }
        } else if status != errSecSuccess {
            throw KeychainError(status: status)
        }
    }

    func delete() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
    }
}

/// A token store that forgets everything when the app quits. For tests and previews.
final class InMemoryTokenStore: TokenStore {
    var token: String?
    init(token: String? = nil) { self.token = token }
    func load() throws -> String? { token }
    func save(_ token: String) throws { self.token = token }
    func delete() throws { token = nil }
}
