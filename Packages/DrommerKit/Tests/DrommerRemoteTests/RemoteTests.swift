import DrommerCore
import DrommerSession
import Foundation
import Testing
@testable import DrommerRemote

@Suite struct RelayCryptoTests {
    /// Made by presenter-2's own `encryptRelay` (shared/relay.ts) on 2026-11-25: Drömmer must read what its phone page writes.
    @Test func readsAPacketMadeByPresenter2() throws {
        let secret = "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff", room = String(repeating: "a", count: 64)
        let packet = RelayProtocol.Packet(iv: "4dd4b6f04c9aa20e8234317e",
                                          data: "e1247e7128cb59ff2da973bcc5c6e13d0eb8b1f073f751bd547145ef532fb524d044c4b7e8a7f22d8961bea2a225e59b60938427ecbb484a91e0086c1ed8921eef981592250667e2dbbe9cac1f6318a21769863b5556")
        let plain = try RelayProtocol.decrypt(packet, secret: secret, room: room, direction: .phone)
        #expect(RelayProtocol.command(from: plain) == RelayProtocol.Command(id: "test-command-0001", epoch: 3, command: "next"))
        // The direction and the room are authenticated: the same packet read as the host's, or for another room, fails.
        #expect(throws: RelayProtocol.CryptoError.self) { try RelayProtocol.decrypt(packet, secret: secret, room: room, direction: .host) }
        #expect(throws: RelayProtocol.CryptoError.self) { try RelayProtocol.decrypt(packet, secret: secret, room: String(repeating: "b", count: 64), direction: .phone) }
    }

    @Test func roundTripsAndRefusesTampering() throws {
        let secret = RelayProtocol.secret(), room = RelayProtocol.secret()
        var p = try RelayProtocol.encrypt(Data("{\"type\":\"ack\",\"id\":\"x\"}".utf8), secret: secret, room: room, direction: .host)
        #expect(p.iv.count == 24)
        #expect(try RelayProtocol.decrypt(p, secret: secret, room: room, direction: .host) == Data("{\"type\":\"ack\",\"id\":\"x\"}".utf8))
        p.data = String(p.data.dropLast(2)) + (p.data.hasSuffix("00") ? "01" : "00")
        #expect(throws: RelayProtocol.CryptoError.self) { try RelayProtocol.decrypt(p, secret: secret, room: room, direction: .host) }
    }

    @Test func onlyKnownCommandsPass() {
        func cmd(_ o: [String: Any]) -> RelayProtocol.Command? { RelayProtocol.command(from: try! JSONSerialization.data(withJSONObject: o)) }
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "next"]) != nil)
        #expect(cmd(["type": "command", "id": "short", "epoch": 1, "command": "next"]) == nil)
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "start-microphone"]) == nil)
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": true, "command": "next"]) == nil)
        #expect(cmd(["type": "snapshot", "id": "abcdefghijklmnop", "epoch": 1, "command": "next"]) == nil)
    }

    @Test func replayedCommandsAreRefused() {
        func cmd(_ o: [String: Any]) -> RelayProtocol.Command? { RelayProtocol.command(from: try! JSONSerialization.data(withJSONObject: o)) }
        let phone = "0123456789abcdef01234567"
        var guard_ = RelayProtocol.ReplayGuard()
        let one = cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "poll-open", "phone": phone, "seq": 1])!
        let two = cmd(["type": "command", "id": "abcdefghijklmnoq", "epoch": 1, "command": "next", "phone": phone, "seq": 2])!
        do { let ok = guard_.accept(one); #expect(ok) }
        do { let ok = guard_.accept(two); #expect(ok) }
        do { let ok = guard_.accept(one); #expect(!ok, "a poll command played again") }
        do { let ok = guard_.accept(two); #expect(!ok, "the same count twice") }
        let other = cmd(["type": "command", "id": "abcdefghijklmnor", "epoch": 1, "command": "next", "phone": "fedcba9876543210fedcba98", "seq": 1])!
        do { let ok = guard_.accept(other); #expect(ok, "another page counts from 1 on its own") }
        // presenter-2's page sends no count: its ids are held instead.
        let legacy = cmd(["type": "command", "id": "legacy-command-01", "epoch": 1, "command": "poll-reveal"])!
        do { let ok = guard_.accept(legacy); #expect(ok) }
        do { let ok = guard_.accept(legacy); #expect(!ok) }
        // Half a guard, or a malformed one, is refused outright.
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "next", "phone": phone]) == nil)
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "next", "phone": "XYZ", "seq": 1]) == nil)
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "next", "phone": phone, "seq": 0]) == nil)
        #expect(cmd(["type": "command", "id": "abcdefghijklmnop", "epoch": 1, "command": "next", "phone": phone, "seq": true]) == nil)
    }

    @Test func relayAddresses() {
        #expect(RelayProtocol.origin("https://relay.example.com") == "https://relay.example.com")
        #expect(RelayProtocol.origin("https://relay.example.com/") == "https://relay.example.com")
        #expect(RelayProtocol.origin("http://127.0.0.1:4329") == "http://127.0.0.1:4329")
        #expect(RelayProtocol.origin("http://relay.example.com") == nil, "plain http only on this Mac")
        #expect(RelayProtocol.origin("https://relay.example.com/path") == nil)
        #expect(RelayProtocol.origin("https://user:pw@relay.example.com") == nil)
    }
}

@Suite struct SnapshotTests {
    @Test func thePhoneGetsPresenter2sShape() throws {
        var s = Session(presenting: Talk(settings: TalkSettings(title: "Invented"), slides: [
            Slide(content: SlideContent(title: "One", accent: "first", notes: ["Note"], question: "Q?")),
            Slide(content: SlideContent(title: "Two", accent: "second")),
        ]))
        try s.apply(.timer, at: Date(timeIntervalSince1970: 1000))
        let o = try JSONSerialization.jsonObject(with: RemoteSnapshot(s).message()) as! [String: Any]
        #expect(o["type"] as? String == "snapshot")
        let v = o["value"] as! [String: Any]
        #expect(v["title"] as? String == "Invented" && v["count"] as? Int == 2 && v["next"] as? String == "Two second")
        #expect((v["current"] as! [String: Any])["notes"] as? [String] == ["Note"])
        #expect(v["runningSince"] as? Double == 1_000_000, "milliseconds, as presenter-2 sends them")
        for key in ["id", "version", "epoch", "step", "held", "blackout", "elapsed", "coach", "question", "answer", "insight", "videoWaiting", "detour"] {
            #expect(v[key] != nil, "\(key) is missing")
        }
    }
}

@Suite struct PollTests {
    let voter = String(repeating: "ab", count: 32), other = String(repeating: "cd", count: 32)

    @Test func rulesAsInPresenter2() {
        #expect(PollRound(question: "Q?", options: ["A"], language: "sv") == nil, "at least two options")
        #expect(PollRound(question: "Q?", options: ["A", "a"], language: "sv") == nil, "options differ, ignoring case")
        #expect(PollRound(question: " ", options: ["A", "B"], language: "sv") == nil)
        #expect(PollRound(question: String(repeating: "x", count: 181), options: ["A", "B"], language: "sv") == nil)
        #expect(PollRound(question: "Q?", options: ["A", "B"], language: "en-GB")?.language == "en")
    }

    @Test func votesOnlyWhileOpenAndCountsOnlyWhenRevealed() throws {
        var r = try #require(PollRound(question: "Coffee or tea?", options: ["Coffee", "Tea"], language: "en"))
        #expect(throws: PollRound.VoteError.closed) { try r.vote(voter: voter, pollID: r.id, option: 0) }
        r.open = true
        try r.vote(voter: voter, pollID: r.id, option: 0)
        try r.vote(voter: voter, pollID: r.id, option: 1)   // a changed mind replaces the vote
        try r.vote(voter: other, pollID: r.id, option: 1)
        #expect(throws: PollRound.VoteError.changed) { try r.vote(voter: other, pollID: "another", option: 0) }
        #expect(throws: PollRound.VoteError.invalid) { try r.vote(voter: "not-hex", pollID: r.id, option: 0) }
        #expect(throws: PollRound.VoteError.invalid) { try r.vote(voter: other, pollID: r.id, option: 2) }
        #expect(r.snapshot.total == 2 && r.snapshot.counts == nil, "counts stay hidden until Show Result")
        r.revealed = true
        #expect(r.snapshot.counts == [0, 2])
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(r.snapshot)) as! [String: Any]
        #expect(Set(json.keys) == ["id", "question", "options", "language", "open", "revealed", "total", "counts"], "PublicPoll and nothing else")
    }
}

@Suite struct SMSTests {
    @Test func textRulesAsInPresenter2() throws {
        #expect(SMSText.displayPhone("0701234567") == "+46 70 123 45 67")
        #expect(SMSText.displayPhone("0046 70-123 45 67") == "+46 70 123 45 67")
        #expect(SMSText.displayPhone("+1 555 0100") == "+1 555 0100")
        #expect(SMSText.duration(question: "Hi", answer: "Yes") == 12)
        #expect(SMSText.duration(question: String(repeating: "word ", count: 400), answer: "") == 60)
        #expect(SMSText.shortAnswer("One.  Two!   Three?") == "One. Two!")
        let long = SMSText.shortAnswer(String(repeating: "longish words ", count: 40))
        #expect(long.count <= SMSText.answerLimit && long.hasSuffix("…"))
        #expect(throws: SMSError.webPage) { try SMSText.clean(Data("<!DOCTYPE html><p>login".utf8)) }
        #expect(try SMSText.clean(Data("  Hello\u{0}\u{7} there\n".utf8)) == "Hello there")
    }

    final class Clock: @unchecked Sendable {
        let lock = NSLock()
        var t = Date(timeIntervalSince1970: 1000)
        func now() -> Date { lock.withLock { t } }
        func add(_ s: TimeInterval) { lock.withLock { t += s } }
    }

    final class Inbox: @unchecked Sendable {
        let lock = NSLock()
        var messages: [String]
        var asked: [String] = []
        init(_ m: [String]) { messages = m }
        func next() -> String { lock.withLock { messages.isEmpty ? "" : messages.removeFirst() } }
        func ask(_ q: String) -> String? { lock.withLock { asked.append(q) }; return q.contains("fail") ? nil : "An answer." }
    }

    @Test func oneAtATimePausedWhileHiddenAndSavedBeforeAnswering() async throws {
        let clock = Clock(), inbox = Inbox(["What is a relay?", "fail please"]), store = SMSStore(url: nil)
        let sms = AudienceSMS(store: store, receive: { inbox.next() }, answer: { inbox.ask($0) }, now: { clock.now() }, changed: { _ in })
        await sms.sync(talk: "t1", running: true)
        await sms.tick()
        #expect(await sms.view.status == .off, "nothing is fetched while SMS is off")
        #expect(inbox.messages.count == 2)
        await sms.setEnabled(true)
        await sms.tick()
        var v = await sms.view
        #expect(v.status == .showing && v.card?.question == "What is a relay?" && v.card?.answer == "An answer.")
        #expect(store.all.map(\.status) == [.ready])
        // Held: the card's time stops.
        await sms.sync(talk: "t1", running: false)
        clock.add(100)
        await sms.tick()
        #expect(await sms.view.status == .paused)
        await sms.sync(talk: "t1", running: true)
        clock.add(5)
        await sms.tick()
        #expect(await sms.view.card != nil, "five seconds of showing, not 105")
        clock.add(10)
        await sms.tick()
        #expect(await sms.view.card == nil && store.all.map(\.status) == [.shown])
        // A failed answer still shows the message.
        clock.add(3)
        await sms.tick()
        v = await sms.view
        #expect(v.card?.question == "fail please" && v.card?.answer == "" && v.error == .noAnswer)
    }

    @Test func aSavedMessageIsAnsweredAfterACrashNotFetchedAgain() async throws {
        let store = SMSStore(url: nil), inbox = Inbox(["new one"])
        try store.put(SMSRecord(id: "a", talk: "t1", receivedAt: Date(), question: "From before the crash", answer: "", status: .pending))
        let sms = AudienceSMS(store: store, receive: { inbox.next() }, answer: { inbox.ask($0) }, changed: { _ in })
        await sms.sync(talk: "t1", running: true)
        await sms.setEnabled(true)
        await sms.tick()
        #expect(await sms.view.card?.question == "From before the crash")
        #expect(inbox.messages == ["new one"])
    }
}

/// VoiceOver hears the poll on the stage open, close, show and hide its result (2026-12-01), and nothing when the talk
/// moves to another poll.
@Suite struct PollSpokenTests {
    @Test func theSameRoundSaysWhatChanged() throws {
        let r = try #require(PollRound(question: "Coffee or tea?", options: ["Coffee", "Tea"], language: "en"))
        var open = r; open.open = true
        var shown = open; shown.open = false; shown.revealed = true
        #expect(PollRound.spoken(from: r, to: open) == [.open])
        #expect(PollRound.spoken(from: open, to: shown) == [.closed, .shown])
        #expect(PollRound.spoken(from: shown, to: r) == [.hidden])
        #expect(PollRound.spoken(from: r, to: r).isEmpty)
    }

    @Test func anotherRoundOrNoneSaysNothing() throws {
        let a = try #require(PollRound(question: "Coffee or tea?", options: ["Coffee", "Tea"], language: "en"))
        var b = try #require(PollRound(question: "Cats or dogs?", options: ["Cats", "Dogs"], language: "en"))
        b.open = true
        #expect(PollRound.spoken(from: a, to: b).isEmpty)
        #expect(PollRound.spoken(from: nil, to: b).isEmpty)
        #expect(PollRound.spoken(from: b, to: nil).isEmpty)
    }
}
