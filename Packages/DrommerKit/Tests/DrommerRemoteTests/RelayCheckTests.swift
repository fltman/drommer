import Foundation
import Testing
@testable import DrommerRemote

/// Settings › Relay's Test Connection (2026-12-02), its decisions with stand-ins for the network: an invented relay
/// address and a throwaway key, never a real one.
@Suite struct RelayCheckTests {
    let key = String(repeating: "k", count: 64)
    func healthy(_ url: URL) async -> RelayCheck.Reply { .answered(200, Data(#"{"ok":true}"#.utf8)) }

    @Test func aRelayThatTakesTheKeyIsReady() async {
        let seen = Box()
        let o = await RelayCheck.run(origin: "https://relay.example.com", secret: key, health: { url in
            seen.health = url.absoluteString; return .answered(200, Data(#"{"ok":true}"#.utf8))
        }, handshake: { r in
            seen.host = r.url?.absoluteString ?? ""; seen.auth = r.value(forHTTPHeaderField: "Authorization") ?? ""; return true
        })
        #expect(o == .ready)
        #expect(seen.health == "https://relay.example.com/health")
        #expect(seen.host == "wss://relay.example.com/relay/host" && seen.auth == "Bearer \(key)")
    }

    @Test func eachWayItCanFailIsNamed() async {
        #expect(await RelayCheck.run(origin: "relay.example.com", secret: key, health: healthy, handshake: { _ in true }) == .badAddress)
        #expect(await RelayCheck.run(origin: "http://relay.example.com", secret: key, health: healthy, handshake: { _ in true }) == .badAddress, "plain http only on this Mac")
        #expect(await RelayCheck.run(origin: "https://relay.example.com", secret: key, health: { _ in .failed("offline") }, handshake: { _ in true }) == .unreachable("offline"))
        #expect(await RelayCheck.run(origin: "https://relay.example.com", secret: key, health: { _ in .answered(200, Data("<html>".utf8)) }, handshake: { _ in true }) == .notARelay(status: 200))
        #expect(await RelayCheck.run(origin: "https://relay.example.com", secret: key, health: { _ in .answered(404, Data()) }, handshake: { _ in true }) == .notARelay(status: 404))
        #expect(await RelayCheck.run(origin: "https://relay.example.com", secret: nil, health: healthy, handshake: { _ in true }) == .noKey)
        #expect(await RelayCheck.run(origin: "https://relay.example.com", secret: key, health: healthy, handshake: { _ in false }) == .keyRefused)
    }

    @Test func aRelayOnThisMacMayUsePlainHTTP() async {
        let seen = Box()
        let o = await RelayCheck.run(origin: "http://127.0.0.1:4399", secret: key, health: healthy, handshake: { r in seen.host = r.url?.absoluteString ?? ""; return true })
        #expect(o == .ready && seen.host == "ws://127.0.0.1:4399/relay/host")
    }
}

final class Box: @unchecked Sendable { var health = "", host = "", auth = "" }
