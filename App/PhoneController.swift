import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerRemote
import DrommerSession
import DrommerStage
import Observation
import SwiftUI

/// The phone as a remote during a talk (PLAN §2.7): Drömmer hosts presenter-2's encrypted relay. The relay is optional
/// and the person's own (Settings › Relay); without it the talk goes on on this Mac and the window says why.
@MainActor
@Observable
final class PhoneController {
    static let shared = PhoneController()

    private(set) var link: String?
    private(set) var status = RelayHost.Status(connected: false, phones: 0)
    private(set) var error: String?
    private(set) var pairing = false
    @ObservationIgnored private var host: RelayHost?

    static let relayKey = "RelayOrigin"
    static var origin: String? { UserDefaults.standard.string(forKey: relayKey).flatMap { RelayProtocol.origin($0) } }

    /// The relay's server key: the Keychain; in a Debug build a test may pass a throwaway one for a relay on 127.0.0.1
    /// (`-DrommerTestRelaySecret`), so automatic tests never write to the Keychain.
    static var secret: String? {
        #if DEBUG
        if let t = UserDefaults.standard.string(forKey: "DrommerTestRelaySecret"), origin?.hasPrefix("http://127.0.0.1") == true { return t }
        #endif
        return Keys.read("relay").flatMap { $0.isEmpty ? nil : $0 }
    }

    var configured: Bool { Self.origin != nil && Self.secret != nil }

    /// Pairs a new room and shows its QR code. Old links stop working.
    func connect() {
        guard let origin = Self.origin, let secret = Self.secret else {
            error = L10n.t("phone.notConfigured"); SettingsWindow.show(.relay); return
        }
        disconnect()
        pairing = true
        error = nil
        let host = RelayHost(origin: origin, hostSecret: secret,
                             snapshot: { await MainActor.run { PresentationController.shared.session.map { RemoteSnapshot($0).message() } ?? Data("{}".utf8) } },
                             run: { command in await MainActor.run { PhoneController.run(command) } },
                             changed: { s in Task { @MainActor in
                                 let c = PhoneController.shared
                                 if s.phones > c.status.phones { Announce.say(L10n.f("phone.connected", s.phones)) }
                                 c.status = s
                             } })
        self.host = host
        Task {
            do throws(RelayHost.StartError) {
                link = try await host.start()
            } catch {
                self.error = L10n.t(error == .badOrigin ? "phone.badAddress" : "phone.unreachable")
                self.host = nil
            }
            pairing = false
        }
    }

    func disconnect() {
        let old = host
        host = nil
        link = nil
        status = .init(connected: false, phones: 0)
        Task { await old?.stop() }
    }

    /// The session changed: the phone gets the new snapshot.
    func update() {
        guard let host else { return }
        Task { await host.update() }
    }

    /// A phone's command, through the same session as the keys; poll commands go to the poll.
    static func run(_ c: RelayProtocol.Command) -> String? {
        let map: [String: SessionCommand] = ["next": .next, "prev": .prev, "hold": .hold, "blackout": .blackout, "timer": .timer,
                                             "confirm": .confirm, "dismiss": .dismiss, "glitch": .glitch, "glitch-stop": .glitchStop]
        let polls: [String: PollController.Action] = ["poll-open": .open, "poll-close": .close, "poll-reveal": .reveal, "poll-hide": .hide]
        if let a = polls[c.command] {
            guard PollController.shared.current != nil else { return L10n.t("poll.none") }
            PollController.shared.perform(a)
            return nil
        }
        guard let command = map[c.command] else { return L10n.t("phone.notYet") }
        guard let s = PresentationController.shared.session, c.epoch <= s.state.epoch else { return nil }
        do { try PresentationController.shared.command(command, id: c.id); return nil } catch { return error.message }
    }
}

/// Connect Phone: the QR code to scan, the link to copy, how many phones are connected, and a new code.
struct PhoneView: View {
    @State private var phone = PhoneController.shared
    let close: () -> Void
    @State private var copied = false

    var body: some View {
        VStack(spacing: 14) {
            Text(L10n.t("phone.title")).font(.title2.bold())
            if let link = phone.link, let qr = QRImage.make(link) {
                Image(nsImage: qr).interpolation(.none).resizable().frame(width: 220, height: 220)
                    .padding(10).background(RoundedRectangle(cornerRadius: 10).fill(.white))
                    .accessibilityLabel(L10n.t("phone.qr"))
                Text(L10n.f("phone.connected", phone.status.phones)).foregroundStyle(Theme.secondary)
                Text(L10n.t("phone.privateLink")).font(.caption).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 360)
                HStack {
                    Button(L10n.t(copied ? "splash.copied" : "phone.copyLink")) {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(link, forType: .string); copied = true
                        // The same receipt as everywhere: "Copied" for two seconds (COMFORT 55).
                        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                    }
                    Button(L10n.t("phone.newCode")) { phone.connect() }.help(L10n.t("phone.newCodeHelp"))
                }
            } else if phone.pairing {
                ProgressView(); Text(L10n.t("phone.pairing")).foregroundStyle(Theme.secondary)
            } else if let e = phone.error {
                StatusLine(.error, e)
                Button(L10n.t("phone.tryAgain")) { phone.connect() }
            }
            HStack {
                if phone.link != nil { Button(L10n.t("phone.disconnect")) { phone.disconnect(); close() } }
                Spacer()
                Button(L10n.t("common.done")) { close() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 400)
        .onAppear { if phone.link == nil && !phone.pairing { phone.connect() } }
    }
}

/// Settings › Relay (2026-12-02, Anders: "Drömmer also depends on a relay server for audience interaction; that needs
/// to be in Settings"): what a relay is for and what works without one, its address and server key (the Keychain), a
/// test that says plainly whether it is there and takes the key, the manual's setup chapter, and the words to give an
/// agent that sets one up. The SMS bridge, which lives in the same relay, below it.
struct RelayTab: View {
    @State private var origin = UserDefaults.standard.string(forKey: PhoneController.relayKey) ?? ""
    @State private var secret = ""
    @State private var saved = Keys.has("relay")
    @State private var bad = false
    @State private var checking = false
    @State private var outcome: RelayCheck.Outcome?
    @State private var copied = false

    static let setupURL = URL(string: "https://drommer.brattoo.com/manual/17-setting-up-the-phone-relay.html")!

    var body: some View {
        Form {
            Section {
                Text(L10n.t("relay.intro")).font(.callout).fixedSize(horizontal: false, vertical: true)
                TextField(L10n.t("phone.address"), text: $origin, prompt: Text(verbatim: RelayProtocol.httpsPrefix)).followsAccessibilityValue($origin)
                    .accessibilityLabel(L10n.t("phone.address"))   // a grouped form gives a field with its label beside it no name
                    .onSubmit { saveOrigin() }
                    .accessibilityIdentifier("relayAddress")
                if bad { Label(L10n.t("phone.badAddress"), systemImage: "exclamationmark.triangle").font(.caption) }
                if saved {
                    HStack { Label(L10n.t("settings.keySaved"), systemImage: "checkmark.circle"); Button(L10n.t("settings.removeKey")) { Keys.remove("relay"); saved = false; outcome = nil } }
                } else {
                    SecureField(L10n.t("phone.secret"), text: $secret).followsAccessibilityValue($secret).accessibilityLabel(L10n.t("phone.secret")).onSubmit { saveSecret() }
                        .accessibilityIdentifier("relayKey")
                    Button(L10n.t("settings.saveKey")) { saveSecret() }.disabled(secret.count < 32)
                }
                HStack(alignment: .firstTextBaseline) {
                    Button(L10n.t("relay.test")) { test() }
                        .disabled(checking || origin.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("relayTest")
                    if checking { ProgressView().controlSize(.small).accessibilityLabel(L10n.t("relay.testing")) }
                    else if let outcome { status(outcome).accessibilityIdentifier("relayStatus") }
                }
            } header: {
                Text(L10n.t("phone.relay"))
            }
            Section(L10n.t("relay.setUp")) {
                Text(L10n.t("relay.setUpHelp")).font(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button(L10n.t("relay.howTo")) { NSWorkspace.shared.open(Self.setupURL) }
                        .accessibilityIdentifier("relayHowTo")
                    Button(L10n.t(copied ? "relay.copied" : "relay.copyForAgent")) { copyForAgent() }
                        .accessibilityIdentifier("relayCopyForAgent")
                }
            }
            SMSSettings()
        }
        .formStyle(.grouped)
    }

    /// The test's answer in plain words, with what it means for the talk.
    @ViewBuilder func status(_ o: RelayCheck.Outcome) -> some View {
        switch o {
        case .ready: StatusLine(.success, L10n.t("relay.ready"))
        case .noKey: StatusLine(.warning, L10n.t("relay.noKey"))
        case .badAddress: StatusLine(.error, L10n.t("phone.badAddress"))
        case .unreachable(let why): StatusLine(.error, L10n.f("relay.unreachable", why))
        case .notARelay(let status): StatusLine(.error, L10n.f("relay.notARelay", status))
        case .keyRefused: StatusLine(.error, L10n.t("relay.keyRefused"))
        }
    }

    func test() {
        saveOrigin()
        guard !bad else { return }
        let o = origin.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = secret.count >= 32 ? secret : PhoneController.secret
        checking = true
        outcome = nil
        Task {
            let r = await RelayCheck.run(origin: o, secret: key)
            checking = false
            outcome = r
            Announce.say(VoiceOverWords.status(r))
        }
    }

    /// What an agent the person runs needs to set a relay up with them: where the guide is, this Drömmer's version, and
    /// that the key is pasted here by the person. Never the key itself.
    func copyForAgent() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let text = L10n.f("relay.agentText", version, AgentServer.shared.port.map { "http://127.0.0.1:\($0)\(AgentAPI.guidePath)" } ?? "http://127.0.0.1:9004\(AgentAPI.guidePath)", Self.setupURL.absoluteString)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
    }

    func saveOrigin() {
        let t = origin.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { UserDefaults.standard.removeObject(forKey: PhoneController.relayKey); bad = false; return }
        guard RelayProtocol.origin(t) != nil else { bad = true; NSSound.beep(); return }
        bad = false
        UserDefaults.standard.set(t, forKey: PhoneController.relayKey)
    }

    func saveSecret() {
        guard secret.count >= 32, Keys.save(secret, for: "relay") else { NSSound.beep(); return }
        secret = ""
        saved = true
    }
}

/// The test's answer for VoiceOver, the same words the status line shows.
enum VoiceOverWords {
    static func status(_ o: RelayCheck.Outcome) -> String {
        switch o {
        case .ready: L10n.t("relay.ready")
        case .noKey: L10n.t("relay.noKey")
        case .badAddress: L10n.t("phone.badAddress")
        case .unreachable(let why): L10n.f("relay.unreachable", why)
        case .notARelay(let status): L10n.f("relay.notARelay", status)
        case .keyRefused: L10n.t("relay.keyRefused")
        }
    }
}

/// Audience polls (PLAN §2.7, presenter-2 `AudiencePolls`): a poll slide gets a round; Open Voting connects the
/// audience room (same code all talk), votes count here, Show Result puts the bars on the stage.
@MainActor
@Observable
final class PollController {
    static let shared = PollController()

    private(set) var current: PollRound? {
        // The poll on the stage opening, closing, or showing or hiding its result, whoever did it: said to VoiceOver.
        didSet {
            let words = PollRound.spoken(from: oldValue, to: current).map { s -> String in
                switch s {
                case .open: L10n.t("poll.sayOpen")
                case .closed: L10n.t("poll.closed")
                case .shown: L10n.t("poll.sayShown")
                case .hidden: L10n.t("poll.sayHidden")
                }
            }
            if !words.isEmpty { Announce.say(PresentationController.sentences(words)) }
        }
    }
    private(set) var status = AudienceHost.Status(connected: false, code: "")
    private(set) var error: String?
    private(set) var opening = false
    @ObservationIgnored private var slide: UUID?
    @ObservationIgnored private var rounds: [UUID: PollRound] = [:]
    @ObservationIgnored private var host: AudienceHost?

    enum Action: String { case open, close, reveal, hide, reset }

    /// The step changed: the round for this slide (kept per slide, so going back shows its votes), or none.
    func select(_ s: Session) {
        let id = s.current.map { $0.subslide ?? $0.slide }
        guard id != slide || current == nil else { return }
        if let slide, var old = current { old.open = false; rounds[slide] = old }
        slide = id
        if let id, case .poll(let q, let options)? = s.talk.content(of: id)?.media {
            let kept = rounds[id].flatMap { $0.question == q && $0.options == options ? $0 : nil }
            current = kept ?? PollRound(question: q, options: options, language: s.talk.settings.language)
        } else {
            current = nil
        }
        publish()
    }

    var stage: StagePoll? {
        guard let r = current else { return nil }
        let link = status.code.isEmpty ? nil : PhoneController.origin.map { AudienceHost.joinLink(origin: $0, code: status.code) }
        return StagePoll(joinLink: link, code: status.code, open: r.open && status.connected, total: r.total, counts: r.revealed ? r.counts : nil)
    }

    func perform(_ a: Action) {
        guard current != nil else { NSSound.beep(); return }
        switch a {
        case .open: openVoting()
        case .close: current?.open = false
        case .reveal: current?.revealed = true
        case .hide: current?.revealed = false
        case .reset:
            if let r = current { current = PollRound(question: r.question, options: r.options, language: r.language) }
        }
        publish()
    }

    private func openVoting() {
        guard let origin = PhoneController.origin, let secret = PhoneController.secret else {
            error = L10n.t("phone.notConfigured"); return
        }
        error = nil
        if host == nil {
            host = AudienceHost(origin: origin, hostSecret: secret,
                                poll: { await MainActor.run { PollController.shared.current?.snapshot } },
                                vote: { voter, id, option in await MainActor.run { PollController.shared.vote(voter, id, option) } },
                                changed: { s in Task { @MainActor in PollController.shared.status = s } })
        }
        guard let host else { return }
        opening = true
        let round = current?.id
        Task {
            do throws(AudienceHost.StartError) {
                _ = try await host.start()
                if current?.id == round { current?.open = true }
                publish()
            } catch {
                self.error = L10n.t(error == .badOrigin ? "phone.badAddress" : "phone.unreachable")
                self.host = nil
            }
            opening = false
        }
    }

    private func vote(_ voter: String, _ pollID: String, _ option: Int) -> String? {
        guard current != nil else { return L10n.t("poll.none") }
        do throws(PollRound.VoteError) {
            try current?.vote(voter: voter, pollID: pollID, option: option)
            return nil
        } catch {
            let key = switch error { case .changed: "poll.changed"; case .closed: "poll.closed"; case .invalid: "poll.invalid"; case .full: "poll.full" }
            return L10n.t(key)
        }
    }

    private func publish() {
        guard let host else { return }
        Task { await host.publish() }
    }

    /// The talk ended: the room closes, every round is forgotten.
    func stop() {
        let old = host
        host = nil
        rounds = [:]
        current = nil
        slide = nil
        status = .init(connected: false, code: "")
        Task { await old?.stop() }
    }
}

/// The presenter's poll controls, on a poll slide only.
struct PollControls: View {
    @State private var polls = PollController.shared

    var body: some View {
        if let r = polls.current {
            HStack(spacing: 10) {
                Label(L10n.f("poll.votes", r.total), systemImage: "chart.bar").monospacedDigit()
                if r.open {
                    Button(L10n.t("poll.closeVoting")) { polls.perform(.close) }
                } else {
                    Button(L10n.t("poll.openVoting")) { polls.perform(.open) }.disabled(polls.opening)
                }
                Button(L10n.t(r.revealed ? "poll.hideResult" : "poll.showResult")) { polls.perform(r.revealed ? .hide : .reveal) }
                Button(L10n.t("poll.reset")) { polls.perform(.reset) }.help(L10n.t("poll.resetHelp"))
                if !polls.status.code.isEmpty { Text(polls.status.code).font(.body.monospacedDigit()).foregroundStyle(Theme.secondary).speechSpellsOutCharacters() }
                if let e = polls.error { Text(e).foregroundStyle(Theme.secondary).lineLimit(1) }
            }
        }
    }
}

/// Audience SMS (PLAN §2.7): the person's own bridge, polled while SMS is on; a short AI answer when a key is saved and
/// the text notice was accepted earlier (never asked mid-talk); the message shows either way.
@MainActor
@Observable
final class SMSController {
    static let shared = SMSController()

    private(set) var view = AudienceSMS.View.off
    @ObservationIgnored private var desk: AudienceSMS?
    @ObservationIgnored private var talk: Talk?

    static let phoneKey = "SMSPhone"
    static var phone: String { UserDefaults.standard.string(forKey: phoneKey) ?? "" }
    static var bridge: URL? {
        #if DEBUG
        if let t = UserDefaults.standard.string(forKey: "DrommerTestSMSBridge"), t.hasPrefix("http://127.0.0.1") { return SMSBridge.validURL(t) }
        #endif
        return Keys.read("sms-bridge").flatMap(SMSBridge.validURL)
    }

    var configured: Bool { Self.bridge != nil }

    var stage: StageSMS? {
        guard view.enabled else { return nil }
        return StageSMS(phone: SMSText.displayPhone(Self.phone), question: view.card?.question, answer: view.card?.answer ?? "")
    }

    var statusText: String {
        if let e = view.error {
            return switch e {
            case .bridge(.http(let code)): L10n.f("sms.http", code)
            case .bridge(.webPage): L10n.t("sms.webPage")
            case .bridge(.tooLarge): L10n.t("sms.tooLarge")
            case .bridge: L10n.t("sms.unreachable")
            case .noAnswer: L10n.t("sms.noAnswer")
            case .notSaved: L10n.t("sms.notSaved")
            }
        }
        let key = switch view.status {
        case .off: "sms.status.off"
        case .waiting: "sms.status.waiting"
        case .answering: "sms.status.answering"
        case .showing: "sms.status.showing"
        case .paused: "sms.status.paused"
        case .error: "sms.status.error"
        }
        return L10n.t(key)
    }

    private func makeDesk() -> AudienceSMS? {
        guard let url = Self.bridge else { return nil }
        let folder = URL.applicationSupportDirectory.appending(path: "SMS")
        let session = URLSession(configuration: .ephemeral)
        let desk = AudienceSMS(store: SMSStore(url: folder.appending(path: "messages.json")),
                               receive: { () async throws(SMSError) -> String in try await SMSBridge.receive(url, session: session) },
                               answer: { q in await SMSController.answer(q) },
                               changed: { v in Task { @MainActor in
                                   let c = SMSController.shared
                                   if let q = v.card?.question, q != c.view.card?.question { Announce.say(L10n.f("sms.arrived", q)) }
                                   c.view = v
                               } })
        Task { await desk.start() }
        return desk
    }

    nonisolated static func answer(_ q: String) async -> String? {
        // Made on the main actor and handed over (Sendable): the model carries the key for this one answer.
        let ready: (model: any TextModel, talk: Talk)? = await MainActor.run {
            guard AIChoice.textAccepted, let model = AIChoice.textModel(), let talk = SMSController.shared.talk else { return nil }
            return (model, talk)
        }
        guard let ready else { return nil }
        return try? await SMSAnswer.answer(q, talk: ready.talk, model: ready.model)
    }

    func setEnabled(_ on: Bool) {
        if on, desk == nil { desk = makeDesk() }
        guard let desk else { NSSound.beep(); SettingsWindow.show(.relay); return }
        let s = PresentationController.shared.session
        talk = s?.talk
        Task {
            if let s { await desk.sync(talk: s.state.id.uuidString, running: !s.state.blackout) }
            await desk.setEnabled(on)
        }
    }

    func skip() { Task { await desk?.skip() } }

    func sync(_ s: Session) {
        talk = s.talk
        guard let desk else { return }
        Task { await desk.sync(talk: s.state.id.uuidString, running: !s.state.blackout) }
    }

    func stop() {
        let old = desk
        desk = nil
        talk = nil
        view = .off
        Task { await old?.stop() }
    }
}

/// The presenter's SMS line: on/off, what it is doing, Skip.
struct SMSControls: View {
    @State private var sms = SMSController.shared

    var body: some View {
        if sms.configured {
            HStack(spacing: 8) {
                Toggle(isOn: Binding(get: { sms.view.enabled }, set: { sms.setEnabled($0) })) {
                    Label(L10n.t("sms.toggle"), systemImage: "message")
                }
                .toggleStyle(.switch)
                .help(L10n.t("sms.toggleHelp"))
                .accessibilityIdentifier("smsToggle")
                if sms.view.enabled {
                    Text(sms.statusText).foregroundStyle(Theme.secondary).lineLimit(1)
                    if sms.view.card != nil { Button(L10n.t("sms.skip")) { sms.skip() } }
                }
            }
        }
    }
}

/// Settings › Relay, SMS part: the bridge's address (kept in the Keychain: it often carries a token) and the number.
struct SMSSettings: View {
    @State private var saved = Keys.has("sms-bridge")
    @State private var address = ""
    @State private var phone = SMSController.phone

    var body: some View {
        Section(L10n.t("sms.section")) {
            if saved {
                HStack { Label(L10n.t("sms.bridgeSaved"), systemImage: "checkmark.circle"); Button(L10n.t("settings.removeKey")) { Keys.remove("sms-bridge"); saved = false } }
            } else {
                SecureField(L10n.t("sms.bridge"), text: $address).followsAccessibilityValue($address).accessibilityLabel(L10n.t("sms.bridge")).onSubmit { save() }
                Button(L10n.t("settings.saveKey")) { save() }.disabled(SMSBridge.validURL(address) == nil)
            }
            TextField(L10n.t("sms.phone"), text: $phone).followsAccessibilityValue($phone).accessibilityLabel(L10n.t("sms.phone")).onSubmit { UserDefaults.standard.set(phone, forKey: SMSController.phoneKey) }
                .onChange(of: phone) { UserDefaults.standard.set(phone, forKey: SMSController.phoneKey) }
            Text(L10n.t("sms.help")).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    func save() {
        guard SMSBridge.validURL(address) != nil, Keys.save(address.trimmingCharacters(in: .whitespacesAndNewlines), for: "sms-bridge") else { NSSound.beep(); return }
        address = ""
        saved = true
    }
}
