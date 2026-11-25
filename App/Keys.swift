import Foundation
import Security

/// Provider keys in the Keychain (PROVIDERS rule 1): service = this app's bundle id, account = the provider's slug.
/// A key is read when a call is made and passed with it; it is never kept on a shared object, logged or written elsewhere.
enum Keys {
    static var service: String { Bundle.main.bundleIdentifier ?? "com.brattoo.drommer" }

    static func read(_ slug: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: slug, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func has(_ slug: String) -> Bool { read(slug).map { !$0.isEmpty } ?? false }

    @discardableResult
    static func save(_ key: String, for slug: String) -> Bool {
        remove(slug)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: slug,
                                kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ slug: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: slug]
        SecItemDelete(q as CFDictionary)
    }
}

/// What leaves the Mac is said first (PROVIDERS rule 7), and text requests ask once per service rather than every time
/// (SIBLINGS, the text exemption): the person ticks it once; it stays in Settings, where it can be taken back.
enum TextNotice {
    static func key(_ slug: String) -> String { "TextNoticeAccepted.\(slug)" }
    static func accepted(_ slug: String) -> Bool { UserDefaults.standard.bool(forKey: key(slug)) }
    static func set(_ slug: String, _ on: Bool) { UserDefaults.standard.set(on, forKey: key(slug)) }
}
