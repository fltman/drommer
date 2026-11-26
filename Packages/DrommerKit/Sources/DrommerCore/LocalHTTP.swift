import Foundation

/// The session for HTTP to 127.0.0.1: the siblings (Jämmer for speech and captions) and test servers. Ephemeral, with no
/// URL cache, so nothing a local server answered is remembered (COMFORT 620092e, from Flimmer: URLSession's shared disk
/// cache keeps a 301 or 308 for good, also for 127.0.0.1, and sent a test to a dead port). scripts/check-local-http.py
/// keeps URLSession.shared out of the code that talks to a sibling.
public enum LocalHTTP {
    public static let session = URLSession(configuration: configuration)

    public static var configuration: URLSessionConfiguration {
        let c = URLSessionConfiguration.ephemeral
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return c
    }
}
