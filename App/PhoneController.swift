import AppKit
import DrommerRemote
import DrommerSession
import DrommerStage
import Observation
import SwiftUI

/// The phone as a remote during a talk (PLAN §2.7): Drömmer hosts presenter-2's encrypted relay. The relay is optional
/// and the person's own (Settings › Phone); without it the talk goes on on this Mac and the window says why.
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

    var configured: Bool { Self.origin != nil && Keys.has("relay") }

    /// Pairs a new room and shows its QR code. Old links stop working.
    func connect() {
        guard let origin = Self.origin, let secret = Keys.read("relay"), !secret.isEmpty else {
            error = L10n.t("phone.notConfigured"); SettingsWindow.show(); return
        }
        disconnect()
        pairing = true
        error = nil
        let host = RelayHost(origin: origin, hostSecret: secret,
                             snapshot: { await MainActor.run { PresentationController.shared.session.map { RemoteSnapshot($0).message() } ?? Data("{}".utf8) } },
                             run: { command in await MainActor.run { PhoneController.run(command) } },
                             changed: { s in Task { @MainActor in PhoneController.shared.status = s } })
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

    /// A phone's command, through the same session as the keys; poll commands go to the poll. The glitch comes in phase 6.
    static func run(_ c: RelayProtocol.Command) -> String? {
        let map: [String: SessionCommand] = ["next": .next, "prev": .prev, "hold": .hold, "blackout": .blackout, "timer": .timer,
                                             "confirm": .confirm, "dismiss": .dismiss]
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
                Text(L10n.f("phone.connected", phone.status.phones)).foregroundStyle(.secondary)
                Text(L10n.t("phone.privateLink")).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack {
                    Button(L10n.t(copied ? "agents.copied" : "phone.copyLink")) {
                        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(link, forType: .string); copied = true
                    }
                    Button(L10n.t("phone.newCode")) { phone.connect() }.help(L10n.t("phone.newCodeHelp"))
                }
            } else if phone.pairing {
                ProgressView(); Text(L10n.t("phone.pairing")).foregroundStyle(.secondary)
            } else if let e = phone.error {
                Label(e, systemImage: "xmark.square.fill")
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

/// Settings › Phone: the relay's address and its server key (the person's own relay; nothing of ours is needed).
struct PhoneTab: View {
    @State private var origin = UserDefaults.standard.string(forKey: PhoneController.relayKey) ?? ""
    @State private var secret = ""
    @State private var saved = Keys.has("relay")
    @State private var bad = false

    var body: some View {
        Form {
            Section(L10n.t("phone.relay")) {
                TextField(L10n.t("phone.address"), text: $origin, prompt: Text(verbatim: RelayProtocol.httpsPrefix))
                    .onSubmit { saveOrigin() }
                if bad { Label(L10n.t("phone.badAddress"), systemImage: "exclamationmark.triangle").font(.caption) }
                if saved {
                    HStack { Label(L10n.t("settings.keySaved"), systemImage: "checkmark.circle"); Button(L10n.t("settings.removeKey")) { Keys.remove("relay"); saved = false } }
                } else {
                    SecureField(L10n.t("phone.secret"), text: $secret).onSubmit { saveSecret() }
                    Button(L10n.t("settings.saveKey")) { saveSecret() }.disabled(secret.count < 32)
                }
                Text(L10n.t("phone.relayHelp")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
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

/// Audience polls (PLAN §2.7, presenter-2 `AudiencePolls`): a poll slide gets a round; Open Voting connects the
/// audience room (same code all talk), votes count here, Show Result puts the bars on the stage.
@MainActor
@Observable
final class PollController {
    static let shared = PollController()

    private(set) var current: PollRound?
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
        guard let origin = PhoneController.origin, let secret = Keys.read("relay"), !secret.isEmpty else {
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
                if !polls.status.code.isEmpty { Text(polls.status.code).font(.body.monospacedDigit()).foregroundStyle(.secondary) }
                if let e = polls.error { Text(e).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
    }
}
