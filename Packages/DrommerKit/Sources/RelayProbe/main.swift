import DrommerCore
import DrommerRemote
import DrommerSession
import Foundation

// relay-probe <relay origin> <host secret> <link file>: Drömmer as the host of presenter-2's relay, with an invented
// talk. Writes the phone link to <link file>, runs the phone's commands on the session, exits after 20 s.
let args = CommandLine.arguments
// Optional fourth argument: an SMS bridge stub's URL; one message is fetched, saved and shown (no AI answer).
guard args.count == 4 || args.count == 5 else { print("usage: relay-probe <origin> <host secret> <link file>"); exit(2) }

actor Live {
    var session = Session(presenting: Talk(settings: TalkSettings(title: "Invented Relay Talk"), slides: [
        Slide(content: SlideContent(title: "One", notes: ["First note"])), Slide(content: SlideContent(title: "Two", notes: ["Second note"])),
    ]))
    func snapshot() -> Data { RemoteSnapshot(session).message() }
    func run(_ c: RelayProtocol.Command) -> String? {
        let map: [String: SessionCommand] = ["next": .next, "prev": .prev, "hold": .hold, "blackout": .blackout, "timer": .timer, "confirm": .confirm, "dismiss": .dismiss]
        guard let command = map[c.command] else { return "Not available yet." }
        do { try session.apply(command, id: c.id); print("ran \(c.command) → step \(session.state.step)"); return nil } catch { return error.message }
    }
}
actor Votes {
    var round = PollRound(question: "Coffee or tea?", options: ["Coffee", "Tea"], language: "en")!
    func open() { round.open = true }
    func reveal() { round.revealed = true }
    func poll() -> PublicPoll { round.snapshot }
    func vote(_ voter: String, _ id: String, _ option: Int) -> String? {
        do { try round.vote(voter: voter, pollID: id, option: option); print("vote counted, total \(round.total)"); return nil } catch { return "\(error)" }
    }
}
let live = Live()
let votes = Votes()
let host = RelayHost(origin: args[1], hostSecret: args[2], snapshot: { await live.snapshot() }, run: { await live.run($0) },
                     changed: { s in print("status: connected \(s.connected), phones \(s.phones)") })
do {
    let link = try await host.start()
    try link.write(toFile: args[3], atomically: true, encoding: .utf8)
    print("paired")
} catch {
    print("couldn't pair: \(error)"); exit(1)
}
// Voting: its own room and code; the code goes to the audience file.
let audience = AudienceHost(origin: args[1], hostSecret: args[2], poll: { await votes.poll() }, vote: { await votes.vote($0, $1, $2) },
                            changed: { s in print("audience: connected \(s.connected)") })
do {
    let code = try await audience.start()
    await votes.open(); await audience.publish()
    try AudienceHost.joinLink(origin: args[1], code: code).write(toFile: args[3] + ".audience", atomically: true, encoding: .utf8)
    print("voting open, code \(code.count) digits")
} catch {
    print("couldn't open voting: \(error)")
}
for _ in 0..<200 {
    try await Task.sleep(for: .milliseconds(100))
    if await votes.round.total > 0 { break }
}
await votes.reveal(); await audience.publish()
print("revealed: \(await votes.poll().counts ?? [])")
try await Task.sleep(for: .seconds(4))
await audience.stop()
if args.count == 5, let bridge = SMSBridge.validURL(args[4]) {
    let store = SMSStore(url: nil)
    let session = URLSession(configuration: .ephemeral)
    let sms = AudienceSMS(store: store, receive: { () async throws(SMSError) -> String in try await SMSBridge.receive(bridge, session: session) },
                          answer: { _ in nil }, changed: { _ in })
    await sms.sync(talk: "probe", running: true)
    await sms.setEnabled(true)
    await sms.tick()
    let v = await sms.view
    print("sms: \(v.status.rawValue), card \"\(v.card?.question ?? "")\", saved \(store.all.map(\.status.rawValue))")
}
await host.stop()
print("stopped")
