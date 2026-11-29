import Foundation
import Security

/// One device-local, user-provided Notion connection token, never synchronized.
public enum ConnectionVault {
    private static var identity: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:"org.javconnect.local.notion",
         kSecAttrAccount as String:"authorized-connection",
         kSecAttrSynchronizable as String:kCFBooleanFalse as Any]
    }
    public static func read() throws -> String? {
        var query = identity
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query,&item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let token = String(data:data,encoding:.utf8), NotionConnection.validToken(token) else {
            throw ConnectionError.invalidCredential
        }
        return token
    }
    public static func save(_ token: String) throws {
        guard NotionConnection.validToken(token) else { throw ConnectionError.invalidCredential }
        let data = Data(token.utf8)
        let attrs: [String:Any] = [kSecValueData as String:data,
            kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let update = SecItemUpdate(identity as CFDictionary,attrs as CFDictionary)
        if update == errSecSuccess { return }
        guard update == errSecItemNotFound else { throw ConnectionError.unavailable }
        let item = identity.merging(attrs) { _, new in new }
        guard SecItemAdd(item as CFDictionary,nil) == errSecSuccess else { throw ConnectionError.unavailable }
    }
    public static func remove() throws {
        let status = SecItemDelete(identity as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw ConnectionError.unavailable }
    }
}
