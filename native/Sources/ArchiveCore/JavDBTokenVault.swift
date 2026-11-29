import Foundation
import Security

/// Stores only the JavDB bearer token on this device. Passwords are never persisted,
/// and this service is intentionally separate from the Notion connection vault.
public enum JavDBTokenVault {
    private static var identity: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "org.javconnect.local.javdb",
         kSecAttrAccount as String: "bearer-token",
         kSecAttrSynchronizable as String: false]
    }

    public static func read() throws -> String? {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let token = String(data: data, encoding: .utf8), valid(token) else {
            throw JavDBTokenVaultError.unavailable
        }
        return token
    }

    public static func save(_ token: String) throws {
        let normalizedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard valid(normalizedToken) else { throw JavDBTokenVaultError.invalidToken }
        let attrs: [String: Any] = [
            kSecValueData as String: Data(normalizedToken.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let update = SecItemUpdate(identity as CFDictionary, attrs as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw JavDBTokenVaultError.unavailable }
        let added = SecItemAdd(identity.merging(attrs) { _, new in new } as CFDictionary, nil)
        if added == errSecSuccess { return }
        if added == errSecDuplicateItem,
           SecItemUpdate(identity as CFDictionary, attrs as CFDictionary) == errSecSuccess { return }
        throw JavDBTokenVaultError.unavailable
    }

    /// Removes the local token only; it does not revoke the remote account session.
    public static func remove() throws {
        let status = SecItemDelete(identity as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw JavDBTokenVaultError.unavailable
        }
    }

    private static func valid(_ token: String) -> Bool {
        token.utf8.count <= 8192 &&
            token.range(of: "^[A-Za-z0-9._~+/-]+={0,2}$", options: .regularExpression) != nil
    }
}

public enum JavDBTokenVaultError: Error, Equatable {
    case invalidToken
    case unavailable
}
