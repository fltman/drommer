import DrommerAI
import Foundation
import Security
import Synchronization

/// Provider keys in the Keychain (PROVIDERS rule 1): service = this app's bundle id, account = the provider's slug.
/// A key is read when a call is made and passed with it; it is never kept on a shared object, logged or written elsewhere.
enum Keys {
    static var service: String { Bundle.main.bundleIdentifier ?? "com.brattoo.drommer" }

    static func read(_ slug: String) -> String? {
        #if DEBUG
        if PaidStub.on { return PaidStub.key(slug) }   // never the Keychain
        #endif
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: slug, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Whether a key is saved, without reading it: only the item's existence is asked for, which needs no access to
    /// its secret, so macOS never asks "Drömmer wants to use your confidential information" for it (after a rebuild
    /// the app's signature is new, and a read of the data waited on that question; the agent API's status, which
    /// asks this for every service, didn't answer meanwhile, 2026-11-28). The key itself is read only for a call.
    static func has(_ slug: String) -> Bool {
        #if DEBUG
        if PaidStub.on { return PaidStub.key(slug) != nil }
        #endif
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: slug, kSecMatchLimit as String: kSecMatchLimitOne,
                                kSecUseAuthenticationUI as String: kSecUseAuthenticationUISkip]
        let status = SecItemCopyMatching(q as CFDictionary, nil)
        return status == errSecSuccess || status == errSecInteractionNotAllowed
    }

    /// Saving or removing a key tells every open window at once (AIWatch): the chat's line, the notes that a key is
    /// needed (Flimmer's bug, 2026-12-01: a key added in Settings reached an open project only when it was reopened).
    @MainActor @discardableResult
    static func save(_ key: String, for slug: String) -> Bool {
        defer { AIWatch.shared.changed() }
        #if DEBUG
        if PaidStub.on { return PaidStub.save(key, for: slug) }
        #endif
        deleteItem(slug)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: slug,
                                kSecValueData as String: Data(key.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    @MainActor
    static func remove(_ slug: String) {
        defer { AIWatch.shared.changed() }
        #if DEBUG
        if PaidStub.on { PaidStub.remove(slug); return }
        #endif
        deleteItem(slug)
    }

    private static func deleteItem(_ slug: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: slug]
        SecItemDelete(q as CFDictionary)
    }
}

#if DEBUG
/// Debug builds only, compiled out of Release (scripts/check-debug-only.py checks): `-DrommerTestPaidStub YES` makes a
/// test copy believe an OpenRouter key is saved, so the price questions can be pictured, and swaps the provider for a
/// local stub, so even a mistaken Generate never leaves the Mac. In this mode nothing touches the Keychain: the keys
/// are placeholders in memory, which Settings can remove and save again (only a "stub-" placeholder is taken, so a
/// real key typed by mistake is refused, never kept), and they are gone when the app quits.
enum PaidStub {
    static var on: Bool { UserDefaults.standard.bool(forKey: "DrommerTestPaidStub") }
    private static let saved = Mutex<[String: String]>([Provider.openRouter.id: "stub-not-a-key"])
    static func key(_ slug: String) -> String? { saved.withLock { $0[slug] } }
    static func save(_ key: String, for slug: String) -> Bool {
        guard key.hasPrefix("stub-") else { return false }
        saved.withLock { $0[slug] = key }
        return true
    }
    static func remove(_ slug: String) { _ = saved.withLock { $0.removeValue(forKey: slug) } }
    /// Every request to a paid or text service is answered here, refused: nothing is sent.
    static func answer(_ r: URLRequest) -> (Data, HTTPURLResponse) {
        if let scripted = InsightStub.answer(r) { return scripted }
        let body = Data(#"{"error":{"code":503,"message":"Test stub: nothing left this Mac."}}"#.utf8)
        return (body, HTTPURLResponse(url: r.url ?? URL(fileURLWithPath: "/"), statusCode: 503, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }
}
#endif

#if DEBUG
/// -DrommerTestInsightStub YES (with the paid stub; Debug only, kept out of a release by check-release-binary.sh): the
/// text service's live analysis answered with a scripted analysis, as the service would send it, so the whole path
/// (adapter, filters, the session's checks, the stage) runs with nothing leaving the Mac. Its lines are e2e-insight's
/// invented ones: a quote that is verbatim; a "quote" that isn't (shown as a statement); the first insight again
/// (dropped as a repeat); and for Insight Now over both lines, an insight.
enum InsightStub {
    static let script: [(said: String, insight: String, kind: String, evidence: String)] = [
        ("Agents can test their own work. And a person still has to look at the result before it ships.",
         "Agents test, and a **person** checks.", "insight", "a person still has to look at the result"),
        ("And a person still has to look at the result before it ships.",
         "A **person** looks before it ships.", "quote", "a person still has to look at the result before it ships"),
        ("Agents can test their own work.", "Agents can test **their own** work.", "quote", "Agents can test their own work"),
    ]

    static func answer(_ r: URLRequest) -> (Data, HTTPURLResponse)? {
        guard UserDefaults.standard.bool(forKey: "DrommerTestInsightStub"), let body = r.httpBody,
              let o = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any], let messages = o["messages"] as? [[String: Any]],
              (messages.first?["content"] as? String)?.contains("THE AUDIENCE'S LIVE INSIGHT") == true,
              let user = messages.last?["content"] as? String,
              let payload = (try? JSONSerialization.jsonObject(with: Data(user.utf8))) as? [String: Any],
              let latest = payload["latest"] as? String else { return nil }
        let line = script.first { latest.hasSuffix($0.said) }
        let analysis: [String: Any] = ["insight": line?.insight ?? "", "insightKind": line?.kind ?? "", "insightEvidence": line?.evidence ?? "",
                                       "advance": false, "reason": "", "coach": "", "question": "", "answer": "", "slideRequest": ""]
        let content = String(decoding: (try? JSONSerialization.data(withJSONObject: analysis)) ?? Data(), as: UTF8.self)
        let reply = (try? JSONSerialization.data(withJSONObject: ["choices": [["message": ["role": "assistant", "content": content]]]])) ?? Data()
        return (reply, HTTPURLResponse(url: r.url ?? URL(fileURLWithPath: "/"), statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }
}
#endif

/// What leaves the Mac is said first (PROVIDERS rule 7), and text requests ask once per service rather than every time
/// (SIBLINGS, the text exemption): the person ticks it once; it stays in Settings, where it can be taken back.
enum TextNotice {
    static func key(_ slug: String) -> String { "TextNoticeAccepted.\(slug)" }
    static func accepted(_ slug: String) -> Bool { UserDefaults.standard.bool(forKey: key(slug)) }
    static func set(_ slug: String, _ on: Bool) { UserDefaults.standard.set(on, forKey: key(slug)) }
}
