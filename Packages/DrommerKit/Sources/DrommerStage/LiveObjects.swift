import Foundation

/// How many of some objects are alive, counted in their init and deinit (cheap, always on): what a run's memory report
/// shows after Stop Presenting, to find what a presentation leaves behind (the 250-slide run: 10–28 MB more after each
/// Present/Stop).
public final class LiveObjects: @unchecked Sendable {
    public static let shared = LiveObjects()
    private let lock = NSLock()
    private var counts: [String: Int] = [:]

    public init() {}
    public func born(_ name: String) { lock.withLock { counts[name, default: 0] += 1 } }
    public func died(_ name: String) { lock.withLock { counts[name, default: 0] -= 1 } }
    public func count(_ name: String) -> Int { lock.withLock { counts[name] ?? 0 } }
    public var json: [String: Int] { lock.withLock { counts } }
}
