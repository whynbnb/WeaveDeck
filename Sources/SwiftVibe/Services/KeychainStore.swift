import Foundation
import LocalAuthentication
import Security

/// Git host access tokens.
/// Primary: Application Support file (0600) — reliable with ad-hoc Debug signing.
/// Optional: Keychain (best-effort; ignored when corrupted / auth UI would hang).
enum KeychainStore {
    private static let service = "me.whynbnb.SwiftVibe.git-host-token.v2"
    /// Previous bundle identifiers, kept so existing tokens migrate forward.
    private static let legacyServices = [
        "com.swiftvibe.app.git-host-token.v2",
        "com.swiftvibe.app.git-host-token"
    ]

    private nonisolated(unsafe) static var memory: [String: String] = [:]
    private static let lock = NSLock()

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SwiftVibe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("git-host-tokens.json")
    }

    @discardableResult
    static func saveToken(_ token: String, hostID: UUID) -> Bool {
        let key = hostID.uuidString
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        lock.lock()
        memory[key] = trimmed
        lock.unlock()

        var map = loadFile()
        map[key] = trimmed
        let fileOK = writeFile(map)

        // Best-effort Keychain; never fail the whole save if Keychain is broken.
        _ = saveKeychain(token: trimmed, account: key, service: service)

        return fileOK
    }

    static func loadToken(hostID: UUID) -> String? {
        let key = hostID.uuidString

        lock.lock()
        if let cached = memory[key], !cached.isEmpty {
            lock.unlock()
            return cached
        }
        lock.unlock()

        // 1) File (primary)
        if let fromFile = loadFile()[key], !fromFile.isEmpty {
            lock.lock()
            memory[key] = fromFile
            lock.unlock()
            return fromFile
        }

        // 2) New Keychain namespace (non-blocking UI)
        if let fromKC = loadKeychain(account: key, service: service, allowUI: false), !fromKC.isEmpty {
            _ = saveToken(fromKC, hostID: hostID) // migrate into file
            return fromKC
        }

        // 3) Legacy Keychain namespaces (one-shot migrate; fail closed if it would prompt)
        for legacyService in legacyServices {
            if let legacy = loadKeychain(account: key, service: legacyService, allowUI: false),
               !legacy.isEmpty {
                _ = saveToken(legacy, hostID: hostID)
                return legacy
            }
        }

        return nil
    }

    static func hasToken(hostID: UUID) -> Bool {
        guard let token = loadToken(hostID: hostID) else { return false }
        return !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func deleteToken(hostID: UUID) {
        let key = hostID.uuidString
        lock.lock()
        memory.removeValue(forKey: key)
        lock.unlock()

        var map = loadFile()
        map.removeValue(forKey: key)
        _ = writeFile(map)

        deleteKeychain(account: key, service: service)
        for legacyService in legacyServices {
            deleteKeychain(account: key, service: legacyService)
        }
    }

    // MARK: - File

    private static func loadFile() -> [String: String] {
        let url = fileURL
        guard let data = try? Data(contentsOf: url),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String]
        else { return [:] }
        return obj
    }

    private static func writeFile(_ map: [String: String]) -> Bool {
        let url = fileURL
        do {
            let data = try JSONSerialization.data(withJSONObject: map, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: [.atomic])
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path
            )
            return true
        } catch {
            return false
        }
    }

    // MARK: - Keychain (optional, never block on auth UI)

    private static func saveKeychain(token: String, account: String, service: String) -> Bool {
        let data = Data(token.utf8)
        deleteKeychain(account: account, service: service)
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ]
            return SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
        }
        return status == errSecSuccess
    }

    private static func loadKeychain(account: String, service: String, allowUI: Bool) -> String? {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        // Avoid hanging the UI on "enter password to allow access".
        if !allowUI {
            let context = LAContext()
            context.interactionNotAllowed = true
            query[kSecUseAuthenticationContext as String] = context
        }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func deleteKeychain(account: String, service: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
