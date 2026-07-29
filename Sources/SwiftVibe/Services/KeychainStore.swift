import Foundation
import Security

/// API tokens in Keychain (not appdata.json).
/// Uses Data Protection keychain to avoid password prompts when the Debug app is re-signed ad-hoc.
enum KeychainStore {
    private static let service = "com.swiftvibe.app.git-host-token"

    static func saveToken(_ token: String, hostID: UUID) -> Bool {
        let account = hostID.uuidString
        let data = Data(token.utf8)

        // Remove any previous item (legacy or current) without prompting when possible.
        deleteToken(hostID: hostID)

        var add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        // Prefer data-protection keychain (macOS 10.15+): no classic ACL password dialogs on re-sign.
        if #available(macOS 10.15, *) {
            add[kSecUseDataProtectionKeychain as String] = true
        }

        let status = SecItemAdd(add as CFDictionary, nil)
        return status == errSecSuccess
    }

    static func loadToken(hostID: UUID) -> String? {
        let account = hostID.uuidString
        if let data = copyData(account: account, dataProtection: true) {
            return String(data: data, encoding: .utf8)
        }
        // Fallback: item saved before data-protection migration.
        if let data = copyData(account: account, dataProtection: false) {
            let token = String(data: data, encoding: .utf8)
            // Migrate into data-protection store so future reads stay quiet.
            if let token, !token.isEmpty {
                _ = saveToken(token, hostID: hostID)
            }
            return token
        }
        return nil
    }

    static func deleteToken(hostID: UUID) {
        let account = hostID.uuidString
        delete(account: account, dataProtection: true)
        delete(account: account, dataProtection: false)
    }

    private static func copyData(account: String, dataProtection: Bool) -> Data? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        if dataProtection, #available(macOS 10.15, *) {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return data
    }

    private static func delete(account: String, dataProtection: Bool) {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if dataProtection, #available(macOS 10.15, *) {
            query[kSecUseDataProtectionKeychain as String] = true
        }
        SecItemDelete(query as CFDictionary)
    }
}
