import Foundation

/// The stage's decoded pictures, by file, held under a cost limit in bytes: the least recently used go first, but never
/// the ones kept (this step's and the next steps', set with every step change), so the stage never has to decode on the
/// main thread what it was promised. Presenting stops: everything goes. The 250-slide run held 419 MB while presenting
/// and 332 MB after with an unlimited NSCache; the limit is 192 MB.
public struct PictureCache<Value> {
    public let costLimit: Int
    public private(set) var cost = 0
    private var entries: [URL: (value: Value, cost: Int, used: UInt64)] = [:]
    private var kept: Set<URL> = []
    private var clock: UInt64 = 0

    public init(costLimit: Int) { self.costLimit = costLimit }

    public var count: Int { entries.count }
    public func contains(_ url: URL) -> Bool { entries[url] != nil }

    public mutating func value(_ url: URL) -> Value? {
        guard var e = entries[url] else { return nil }
        clock += 1
        e.used = clock
        entries[url] = e
        return e.value
    }

    public mutating func insert(_ value: Value, for url: URL, cost: Int) {
        if let old = entries[url] { self.cost -= old.cost }
        clock += 1
        entries[url] = (value, cost, clock)
        self.cost += cost
        evict()
    }

    /// These are kept whatever they cost, until the next call names others.
    public mutating func keep(_ urls: Set<URL>) {
        kept = urls
        evict()
    }

    public mutating func removeAll() {
        entries = [:]
        kept = []
        cost = 0
    }

    private mutating func evict() {
        guard cost > costLimit else { return }
        for (url, e) in entries.filter({ !kept.contains($0.key) }).sorted(by: { $0.value.used < $1.value.used }) {
            guard cost > costLimit else { break }
            entries[url] = nil
            cost -= e.cost
        }
    }
}
