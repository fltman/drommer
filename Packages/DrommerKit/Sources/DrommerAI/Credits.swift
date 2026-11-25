import Foundation

/// What is left to spend at OpenRouter (presenter-2 `server/credits.ts`): the account's credits minus its usage, or the
/// key's own remaining limit when that is lower; otherwise named as unknown. Two free reads, nothing is spent.
public struct CreditBalance: Equatable, Sendable {
    public static let billingPage = URL(string: "https://openrouter.ai/settings/credits")!

    public enum Status: String, Sendable { case balance, keyLimit, unavailable, notConfigured, unverified }
    public var status: Status
    public var remainingUSD: Double?
    /// The key's limit is lower than the account's balance: the number shown is the key's.
    public var limitedByKey: Bool
    public var accountUSD: Double?

    public static func from(credits: (status: Int, body: Data)?, key: (status: Int, body: Data)?) -> CreditBalance {
        func data(_ r: (status: Int, body: Data)?) -> [String: Any]? {
            guard let r, r.status == 200, let o = (try? JSONSerialization.jsonObject(with: r.body)) as? [String: Any] else { return nil }
            return o["data"] as? [String: Any]
        }
        func number(_ v: Any?) -> Double? {
            guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
            return n.doubleValue
        }
        let account = data(credits), keyData = data(key)
        var balance: Double?
        if let total = number(account?["total_credits"]), let used = number(account?["total_usage"]), total >= 0, used >= 0 { balance = max(0, total - used) }
        let keyRemaining: Double? = number(keyData?["limit"]) != nil ? number(keyData?["limit_remaining"]).map { max(0, $0) } : nil
        if let balance {
            let limited = keyRemaining.map { $0 < balance } ?? false
            return CreditBalance(status: .balance, remainingUSD: limited ? keyRemaining : balance, limitedByKey: limited, accountUSD: balance)
        }
        if let keyRemaining { return CreditBalance(status: .keyLimit, remainingUSD: keyRemaining, limitedByKey: true, accountUSD: nil) }
        return CreditBalance(status: credits?.status == 401 ? .unverified : .unavailable, remainingUSD: nil, limitedByKey: false, accountUSD: nil)
    }

    public static func fetch(key: String, send: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) async -> CreditBalance {
        func read(_ path: String) async -> (status: Int, body: Data)? {
            var r = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/\(path)")!, timeoutInterval: 8)
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            r.setValue("application/json", forHTTPHeaderField: "Accept")
            guard let (d, http) = try? await send(r) else { return nil }
            return (http.statusCode, d)
        }
        async let credits = read("credits")
        async let keyInfo = read("key")
        return from(credits: await credits, key: await keyInfo)
    }
}
