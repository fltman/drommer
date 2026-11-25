import Foundation

/// The other apps of the series (SIBLINGS §1, §5, §6): their bundle ids by kind, and which copy to open.
public enum Siblings {
    /// release, debug or guest, read from a bundle id. A sibling is only ever paired with one of the same kind.
    public static func kind(_ bundleID: String) -> String {
        bundleID.hasSuffix(".debug.guest") ? "guest" : bundleID.hasSuffix(".debug") ? "debug" : "release"
    }

    /// The sibling's bundle id of the same kind as this app's.
    public static func bundleID(_ slug: String, sameKindAs own: String) -> String {
        switch kind(own) {
        case "guest": "com.brattoo.\(slug).debug.guest"
        case "debug": "com.brattoo.\(slug).debug"
        default: "com.brattoo.\(slug)"
        }
    }

    public struct Candidate: Equatable, Sendable {
        public var url: URL
        public var version: String
        public var inApplications: Bool
        public var built: Date
        public init(url: URL, version: String, inApplications: Bool, built: Date) {
            self.url = url
            self.version = version
            self.inApplications = inApplications
            self.built = built
        }
    }

    /// CFBundleVersion compared as numbers ("10" after "9"), missing parts as 0.
    public static func newer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p > q }
        }
        return false
    }

    /// Which installed copy to open when none runs (SIBLINGS §1): the highest version, then the one in
    /// /Applications, then the most recently built. LaunchServices' own default can be an old build.
    public static func choose(_ candidates: [Candidate]) -> Candidate? {
        candidates.max { a, b in
            if newer(b.version, than: a.version) { return true }
            if newer(a.version, than: b.version) { return false }
            if a.inApplications != b.inApplications { return b.inApplications }
            return a.built < b.built
        }
    }
}
