import AppKit
import CoreAudio
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI

/// The presenter's window (VISION "Föreläsarvyn"): what the audience sees now, what comes next, the time and the
/// private notes, with large controls. Allow Agent Control is here, visible, and off at every start (SIBLINGS §5).
struct PresenterView: View {
    @State private var controller = PresentationController.shared

    var body: some View {
        if let s = controller.session {
            VStack(spacing: 0) {
                TopBar(session: s, controller: controller)
                Divider()
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        StageView(stage: s.stage, transition: controller.transition, media: controller.media, player: controller.player, compact: true)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.separator))
                            .accessibilityLabel(L10n.t("presenter.now"))
                        Notes(content: s.currentContent)
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("presenter.next")).font(.headline).foregroundStyle(.secondary)
                        NextPreview(session: s, controller: controller)
                        Spacer(minLength: 0)
                    }
                    .frame(width: 320)
                }
                .padding(20)
                Divider()
                Controls(session: s, controller: controller)
            }
            .frame(minWidth: 900, minHeight: 600)
        } else {
            Color.clear
        }
    }
}

struct TopBar: View {
    let session: Session
    @Bindable var controller: PresentationController

    var body: some View {
        HStack(spacing: 16) {
            Text(L10n.f("presenter.step", session.state.step + 1, session.steps.count)).font(.title3.monospacedDigit())
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                let t = Int(session.state.timer(at: ctx.date))
                let planned = session.talk.settings.duration
                Text(L10n.f("presenter.time", t / 60, t % 60, planned))
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(session.state.runningSince == nil ? .secondary : .primary)
            }
            if session.state.held { StateBadge(symbol: "pause.circle", key: "presenter.held") }
            if session.state.blackout { StateBadge(symbol: "moon.fill", key: "presenter.black") }
            if controller.missingMedia > 0 {
                Label(L10n.f("presenter.missingMedia", controller.missingMedia), systemImage: "exclamationmark.triangle")
                    .help(L10n.t("presenter.missingMediaHelp"))
            }
            Spacer()
            if let r = controller.lastRequest { Text(r).foregroundStyle(.secondary).lineLimit(1) }
            Toggle(isOn: $controller.allowAgentControl) {
                Label(L10n.t("presenter.allowAgents"), systemImage: "point.3.connected.trianglepath.dotted")
            }
            .toggleStyle(.switch)
            .help(L10n.t("presenter.allowAgentsHelp"))
            .accessibilityLabel(L10n.t("presenter.allowAgents"))
            .accessibilityIdentifier("allowAgentControl")
            Button(L10n.t("presenter.stop")) { controller.stop() }
                .help(L10n.t("presenter.stopHelp"))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

struct StateBadge: View {
    let symbol: String
    let key: String
    var body: some View {
        Label(L10n.t(key), systemImage: symbol)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(.quaternary))
    }
}

struct Notes: View {
    let content: SlideContent?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let c = content {
                    if c.notes.isEmpty, c.question.isEmpty, c.cue.isEmpty {
                        Text(L10n.t("studio.noNotes")).foregroundStyle(.secondary)
                    }
                    ForEach(Array(c.notes.enumerated()), id: \.offset) { _, n in Text(n).font(.title3) }
                    if !c.question.isEmpty { Label(c.question, systemImage: "questionmark.bubble").font(.title3).foregroundStyle(.secondary) }
                    if case .link(let url) = c.media, let u = URL(string: url) {
                        Link(destination: u) { Label(url, systemImage: "link") }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .textSelection(.enabled)
        }
    }
}

struct NextPreview: View {
    let session: Session
    let controller: PresentationController

    var body: some View {
        let next = session.state.step + 1
        if session.steps.indices.contains(next) {
            var n = session
            let _ = try? n.apply(.goto(next))
            StageView(stage: n.stage, transition: .dissolve, media: controller.media, player: StagePlayer(), compact: true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
            Text(n.currentContent?.title ?? "").font(.headline).lineLimit(2)
            if session.videoWaiting { Label(L10n.t("presenter.filmWaits"), systemImage: "film").foregroundStyle(.secondary) }
        } else {
            Text(L10n.t("presenter.end")).foregroundStyle(.secondary)
        }
    }
}

/// Large, fixed buttons that don't move when text changes (IMPROVEMENTS §2), each with its key in the help text.
struct Controls: View {
    let session: Session
    let controller: PresentationController

    var body: some View {
        HStack(spacing: 12) {
            big("presenter.prev", "chevron.left", "←") { controller.tap(.prev) }
                .disabled(session.state.step == 0)
            big(session.videoWaiting ? "presenter.startFilm" : "presenter.nextButton", "chevron.right", "→") { controller.tap(.next) }
                .disabled(session.state.step >= session.steps.count - 1 && !session.videoWaiting)
            Divider().frame(height: 30)
            toggle("presenter.hold", "pause.circle", "H", on: session.state.held) { controller.tap(.hold) }
            toggle("presenter.blackout", "moon", "B", on: session.state.blackout) { controller.tap(.blackout) }
            toggle(session.state.runningSince == nil ? "presenter.timerStart" : "presenter.timerStop", "timer", "T", on: session.state.runningSince != nil) { controller.tap(.timer) }
            if case .video = session.currentContent?.media {
                toggle(session.videoPlaying ? "presenter.pauseFilm" : "presenter.playFilm", "playpause", "K", on: session.videoPlaying) { controller.tap(.video) }
            }
            Spacer()
        }
        .padding(16)
    }

    func big(_ key: String, _ symbol: String, _ shortcut: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(L10n.t(key), systemImage: symbol).frame(minWidth: 130, minHeight: 34) }
            .controlSize(.large)
            .help(L10n.f("help.withKey", L10n.t(key), shortcut))
    }

    func toggle(_ key: String, _ symbol: String, _ shortcut: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(L10n.t(key), systemImage: symbol).frame(minHeight: 28) }
            .controlSize(.large)
            .tint(on ? .accentColor : nil)
            .buttonStyle(.bordered)
            .help(L10n.f("help.withKey", L10n.t(key), shortcut))
            .accessibilityValue(on ? L10n.t("a11y.on") : L10n.t("a11y.off"))
    }
}

// MARK: Before presenting

/// A short check before Present (IMPROVEMENTS §1): the stage screen, the sound output, media that is missing, and
/// what needs the internet. About a minute; nothing here changes the talk.
struct PreflightView: View {
    let document: TalkDocument
    let close: () -> Void
    @State private var screenIndex: Int

    init(document: TalkDocument, close: @escaping () -> Void) {
        self.document = document
        self.close = close
        let screens = NSScreen.screens
        // The other screen when there is one; otherwise a window on this one. Tests start the app with
        // -DrommerStageInWindow YES, so a stage never fills another screen while someone may be at the Mac.
        let inWindow = UserDefaults.standard.bool(forKey: "DrommerStageInWindow")
        _screenIndex = State(initialValue: screens.count > 1 && !inWindow ? 1 : -1)
    }

    var body: some View {
        let talk = document.model.talk
        let steps = StepRef.steps(of: talk)
        let skipped = talk.stepCount - steps.count
        let missing = talk.assets.filter { document.mediaData(file: $0.file) == nil }.count
        let web = talk.slides.flatMap { [$0.content] + $0.subslides.map(\.content) }.filter { $0.enabled && $0.media?.kind == .web }.count
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.f("preflight.title", talk.settings.title.isEmpty ? document.displayName : talk.settings.title)).font(.title2.bold())
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Image(systemName: "display").frame(width: 20)
                    Text(L10n.t("preflight.stage"))
                    Picker("", selection: $screenIndex) {
                        Text(L10n.t("preflight.window")).tag(-1)
                        ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { i, s in Text(s.localizedName).tag(i) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280)
                }
                GridRow {
                    Image(systemName: "speaker.wave.2").frame(width: 20)
                    Text(L10n.t("preflight.sound"))
                    Text(Self.outputDeviceName() ?? L10n.t("preflight.soundUnknown")).foregroundStyle(.secondary)
                }
                GridRow {
                    Image(systemName: steps.isEmpty ? "xmark.square.fill" : "checkmark.circle").frame(width: 20)
                    Text(L10n.t("preflight.steps"))
                    Text(skipped > 0 ? L10n.f("preflight.stepsSkipped", steps.count, skipped) : L10n.f("preflight.stepsCount", steps.count)).foregroundStyle(.secondary)
                }
                GridRow {
                    Image(systemName: missing > 0 ? "exclamationmark.triangle" : "checkmark.circle").frame(width: 20)
                    Text(L10n.t("preflight.media"))
                    Text(missing > 0 ? L10n.f("preflight.mediaMissing", missing) : L10n.f("preflight.mediaOK", talk.assets.count)).foregroundStyle(.secondary)
                }
                if web > 0 {
                    GridRow {
                        Image(systemName: "info.circle").frame(width: 20)
                        Text(L10n.t("preflight.web"))
                        Text(L10n.f("preflight.webCount", web)).foregroundStyle(.secondary)
                    }
                }
            }
            Text(L10n.t("preflight.keys")).font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(L10n.t("common.cancel"), role: .cancel) { close() }.keyboardShortcut(.cancelAction)
                Button(L10n.t("preflight.present")) {
                    let screens = NSScreen.screens
                    let screen = screens.indices.contains(screenIndex) ? screens[screenIndex] : nil
                    close()
                    PresentationController.shared.start(document, on: screen)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(steps.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 560)
    }

    /// The name of the sound output the films will play through.
    static func outputDeviceName() -> String? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr else { return nil }
        var name: Unmanaged<CFString>?
        size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        address.mSelector = kAudioObjectPropertyName
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let n = name?.takeRetainedValue() else { return nil }
        return n as String
    }
}
