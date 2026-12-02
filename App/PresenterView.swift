import AppKit
import AVFoundation
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI

/// The presenter's window (VISION "Föreläsarvyn"): what the audience sees now, what comes next, the time and the
/// private notes, with large controls. Allow Agent Control is here, visible, and off at every start (SIBLINGS §5).
struct PresenterView: View {
    @State private var controller = PresentationController.shared

    #if DEBUG
    /// Debug only: e2e-perf's A/B for the stage's hitches at Next (POST /api/v1/debug/next-preview-off).
    static var DrommerTestNoNextPreview = false
    static var showsNextPreview: Bool { !DrommerTestNoNextPreview }
    #else
    static let showsNextPreview = true
    #endif

    var body: some View {
        if let s = controller.session {
            VStack(spacing: 0) {
                TopBar(session: s, controller: controller)
                    .background(Theme.panel)
                Divider()
                VoiceBar(session: s)
                Divider()
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        StageView(stage: s.stage, transition: controller.transition, media: controller.media, player: controller.player, compact: true,
                                  poll: PollController.shared.stage, sms: SMSController.shared.stage)
                            .environment(\.stageWords, .app)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.edge))
                            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
                            .accessibilityLabel(L10n.t("presenter.now"))
                            .onAppear { controller.windowAppeared("present.presenterStageAppeared") }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .layoutPriority(1)   // the slide is the hero; the notes take what is left, within their card
                        Notes(content: s.currentContent)
                            .padding(14)
                            .frame(minHeight: 90, maxHeight: 220)
                            .background(Theme.raised, in: .rect(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.edge, lineWidth: 1))
                    }
                    .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.t("presenter.next")).font(.headline).foregroundStyle(Theme.secondary)
                        if Self.showsNextPreview { NextPreview(session: s, controller: controller) }
                        Divider()
                        SupportCard(session: s)
                        Spacer(minLength: 0)
                        StageChoices(session: s, controller: controller)
                    }
                    .frame(width: 320)
                }
                .padding(20)
                Divider()
                Controls(session: s, controller: controller)
                    .background(Theme.panel)
            }
            .frame(minWidth: 900, minHeight: 600)
            .background(Theme.background)
            .onAppear { controller.windowAppeared("present.presenterAppeared") }
            .tint(Theme.accent)   // Nattblå as the tint: text buttons and picker values are drawn in it (5.7 : 1); segmented controls, which put white text on it, take the fill themselves
        } else {
            Color.clear
        }
    }
}

struct TopBar: View {
    let session: Session
    @Bindable var controller: PresentationController
    @State private var askStartOver = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 16) {
            StepMenu(session: session, controller: controller)
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
              HStack(alignment: .firstTextBaseline, spacing: 14) {
                let t = Int(session.state.timer(at: ctx.date))
                let planned = session.talk.settings.duration
                Text(L10n.f("presenter.time", t / 60, t % 60, planned))
                    .font(.system(.title, design: .monospaced).weight(.medium))
                    .foregroundStyle(session.state.runningSince == nil ? Theme.secondary : .primary)
                    .accessibilityValue(L10n.t(session.state.runningSince == nil ? "presenter.timerStopped" : "presenter.timerRunning"))
                // The time of day beside the talk's time (presenter-2's clock, 2026-12-02), in the user's own format.
                let clock = ctx.date.formatted(date: .omitted, time: .shortened)
                Label { Text(verbatim: clock).font(.title3.monospacedDigit()) } icon: { Image(systemName: "clock").accessibilityHidden(true) }
                    .foregroundStyle(Theme.secondary)
                    .help(L10n.t("presenter.clockHelp"))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L10n.f("presenter.clock", clock))
              }
            }
            if session.state.held { StateBadge(symbol: "pause.circle", key: "presenter.held") }
            if session.state.blackout { StateBadge(symbol: "moon.fill", key: "presenter.black") }
            if controller.missingMedia > 0 {
                Label(L10n.count("presenter.missingMedia", controller.missingMedia), systemImage: "exclamationmark.triangle")
                    .help(L10n.t("presenter.missingMediaHelp"))
            }
            Spacer()
            CreditsBadge()
            if let r = controller.lastRequest { Text(r).foregroundStyle(Theme.secondary).lineLimit(1) }
            Toggle(isOn: $controller.allowAgentControl) {
                Label(L10n.t("presenter.allowAgents"), systemImage: "point.3.connected.trianglepath.dotted")
            }
            .toggleStyle(.switch)
            .help(L10n.t("presenter.allowAgentsHelp"))
            .accessibilityLabel(L10n.t("presenter.allowAgents"))
            .accessibilityIdentifier("allowAgentControl")
            Button(L10n.t("presenter.phone"), systemImage: "iphone") { controller.showPhone() }
                .help(L10n.t("presenter.phoneHelp"))
            // Start a rehearsal over without leaving presenting (presenter-2's "Börja om repetitionen", 2026-12-02); asked
            // first, since the time and what was said go.
            Button(L10n.t("presenter.startOver"), systemImage: "arrow.counterclockwise") { askStartOver = true }
                .labelStyle(.iconOnly)
                .help(L10n.t("presenter.startOverHelp"))
                .accessibilityIdentifier("startOver")
                .confirmationDialog(L10n.t("presenter.startOverQuestion"), isPresented: $askStartOver) {
                    Button(L10n.t("presenter.startOverConfirm")) { controller.tap(.startOver) }
                        .accessibilityIdentifier("startOverConfirm")
                    Button(L10n.t("common.cancel"), role: .cancel) {}
                } message: {
                    Text(L10n.t("presenter.startOverMessage"))
                }
            Button(L10n.t("presenter.stop")) { controller.stop() }
                .help(L10n.t("presenter.stopHelp"))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        // The poll's and the SMS controls get a row of their own when there is one: in the top bar they pushed it past
        // the window's edge at its narrowest (900 pt), and controls cut off there were gone for VoiceOver too
        // (2026-11-25, phase 5: "Open Voting" not found).
        if PollController.shared.current != nil || SMSController.shared.configured {
            HStack(spacing: 16) {
                PollControls()
                SMSControls()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
        }
        }
    }
}

/// "Step 3 of 12" is also a menu of every step (presenter-2's story list, 2026-12-01): choosing one goes there, as
/// Back and Next do (the paced stage, the journal, VoiceOver). A subslide is indented under its slide; the current
/// step has the checkmark.
struct StepMenu: View {
    let session: Session
    let controller: PresentationController

    var body: some View {
        Menu {
            Picker(L10n.t("presenter.goto"), selection: Binding(get: { session.state.step }, set: { controller.tap(.goto($0)) })) {
                ForEach(session.steps.indices, id: \.self) { i in
                    let title = session.content(ofStep: i)?.title ?? ""
                    Text(verbatim: L10n.f(session.steps[i].subslide == nil ? "presenter.stepItem" : "presenter.subStepItem", i + 1,
                                          title.isEmpty ? L10n.t("studio.untitledSlide") : title))
                        .tag(i)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(L10n.f("presenter.step", session.state.step + 1, session.steps.count)).font(.title3.monospaced())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.visible)
        .fixedSize()
        .help(L10n.t("presenter.gotoHelp"))
        .accessibilityIdentifier("gotoStep")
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

    static func openable(_ media: Media?) -> (String, String)? {
        switch media {
        case .link(let url)?: (url, "link")
        case .web(let url)?: (url, "globe")
        default: nil
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let c = content {
                    if c.notes.isEmpty, c.question.isEmpty, c.cue.isEmpty {
                        Text(L10n.t("studio.noNotes")).foregroundStyle(Theme.secondary)
                    }
                    ForEach(Array(c.notes.enumerated()), id: \.offset) { _, n in Text(n).font(.title3) }
                    if !c.question.isEmpty { Label(c.question, systemImage: "questionmark.bubble").font(.title3).foregroundStyle(Theme.secondary) }
                    // A link slide's address, and a web slide's page (presenter-2's "Öppna webbinnehållet", 2026-12-02), to
                    // open in the browser on this screen; web addresses only.
                    if let (url, symbol) = Self.openable(c.media), let u = URL(string: url), ["http", "https"].contains(u.scheme?.lowercased() ?? "") {
                        Link(destination: u) { Label(url, systemImage: symbol) }
                            .help(L10n.t("presenter.openInBrowser"))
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
            StageView(stage: n.stage, transition: .dissolve, media: controller.media, player: controller.previewPlayer, compact: true)
                .onAppear { controller.windowAppeared("present.nextAppeared") }
                .aspectRatio(16 / 9, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                .accessibilityHidden(true)   // its title follows
            Text(n.currentContent?.title ?? "").font(.headline).lineLimit(2)
            if session.videoWaiting { Label(L10n.t("presenter.filmWaits"), systemImage: "film").foregroundStyle(Theme.secondary) }
        } else {
            Text(L10n.t("presenter.end")).foregroundStyle(Theme.secondary)
        }
    }
}

/// Large, fixed buttons that don't move when text changes (IMPROVEMENTS §2), each with its key in the help text.
/// How the stage looks for the rest of the talk, the presenter's choices (presenter-2's "Visa för publiken" and "Lugn
/// rörelse", 2026-12-02): the timer for the audience too, and Calm Motion. Checkboxes in the side column, so the row of
/// controls keeps its width at the window's narrowest.
struct StageChoices: View {
    let session: Session
    let controller: PresentationController

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("presenter.onStage")).font(.headline).foregroundStyle(Theme.secondary)
            Toggle(L10n.t("presenter.timerOnStage"), isOn: Binding(get: { session.state.timerOnStage == true },
                                                                    set: { controller.tap(.timerOnStage($0)) }))
                .help(L10n.t("presenter.timerOnStageHelp"))
                .accessibilityIdentifier("timerOnStage")
            Toggle(L10n.t("presenter.calmMotion"), isOn: Binding(get: { session.state.calmMotion == true },
                                                                  set: { controller.tap(.calmMotion($0)) }))
                .help(L10n.t("presenter.calmMotionHelp"))
                .accessibilityIdentifier("calmMotion")
        }
        .toggleStyle(.checkbox)
    }
}

/// Where a film slide's film is, and how long is left (presenter-2 showed its length, 2026-12-02): read from the stage's
/// own player once a second, only while a film slide is shown.
struct FilmTime: View {
    let player: AVPlayer

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let total = player.currentItem?.duration.seconds ?? .nan
            if total.isFinite, total > 0 {
                // Whole seconds, so the place and what is left add up to the length (0:04 of 0:06, 0:02 left).
                let now = player.currentTime().seconds
                let length = Int(total.rounded())
                let at = min(Int(max(0, now.isFinite ? now : 0)), length)
                Text(L10n.f("presenter.filmTime", Self.clock(at), Self.clock(length), Self.clock(length - at)))
            } else {
                Text(L10n.t("presenter.filmTimeUnknown"))
            }
        }
        .font(.callout.monospacedDigit())
        .foregroundStyle(Theme.secondary)
        .lineLimit(1)
        .fixedSize()
    }

    static func clock(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

struct Controls: View {
    let session: Session
    let controller: PresentationController

    /// The series' shape: Back, Hold, Black stage, the timer and the film as chips (on when they are on), and Next as
    /// the one large filled button, on the right where the hand goes.
    var body: some View {
        HStack(spacing: 10) {
            chip("presenter.prev", "chevron.left", "←", on: false) { controller.tap(.prev) }
                .disabled(session.state.step == 0)
            chip("presenter.hold", "pause.circle", "H", on: session.state.held) { controller.tap(.hold) }
            chip("presenter.blackout", "moon", "B", on: session.state.blackout) { controller.tap(.blackout) }
            chip(session.state.runningSince == nil ? "presenter.timerStart" : "presenter.timerStop", "timer", "T", on: session.state.runningSince != nil) { controller.tap(.timer) }
            if case .video = session.currentContent?.media {
                chip(session.videoPlaying ? "presenter.pauseFilm" : "presenter.playFilm", "playpause", "K", on: session.videoPlaying) { controller.tap(.video) }
                FilmTime(player: controller.player.player)
            }
            Spacer()
            let nextKey = session.videoWaiting ? "presenter.startFilm" : "presenter.nextButton"
            Button { controller.tap(.next) } label: {
                Label(L10n.t(nextKey), systemImage: "chevron.right").font(.title3.weight(.semibold)).frame(minWidth: 180, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accentFill)   // white on the fill: 4.8 : 1
            .controlSize(.large)
            .disabled(session.state.step >= session.steps.count - 1 && !session.videoWaiting)
            .help(L10n.f("help.withKey", L10n.t(nextKey), "→"))
        }
        .padding(14)
    }

    func chip(_ key: String, _ symbol: String, _ shortcut: String, on: Bool, action: @escaping () -> Void) -> some View {
        ChromeChip(title: L10n.t(key), systemImage: symbol, isOn: on, action: action)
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
        // Counted without reading the media's bytes (a 250-photo talk read all 130 MB here at every drawing); timed as
        // preflight.counts in Debug runs.
        let (steps, skipped, missing, films, flashing, web) = StepTimings.shared.measure("preflight.counts") { () -> ([StepRef], Int, Int, Set<String>, Int, Int) in
            let steps = StepRef.steps(of: talk)
            let missing = talk.assets.filter { !document.hasMedia(file: $0.file) }.count
            let contents = talk.slides.flatMap { [$0.content] + $0.subslides.map(\.content) }.filter(\.enabled)
            let films = Set(contents.flatMap { c -> [String] in [c.backgroundFilm, { if case .video(let a, _, _)? = c.media { a } else { nil } }()].compactMap { $0 } })
            let flashing = films.filter { document.model.filmFlashes[$0]?.flashes == true }.count
            let web = contents.filter { $0.media?.kind == .web }.count
            return (steps, talk.stepCount - steps.count, missing, films, flashing, web)
        }
        VStack(alignment: .leading, spacing: 16) {
            Text(L10n.f("preflight.title", talk.settings.title.isEmpty ? document.displayName : talk.settings.title)).font(.title2.bold())
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                GridRow {
                    Image(systemName: "display").frame(width: 20).accessibilityHidden(true)
                    Text(L10n.t("preflight.stage"))
                    Picker(L10n.t("preflight.stage"), selection: $screenIndex) {
                        Text(L10n.t("preflight.window")).tag(-1)
                        ForEach(Array(NSScreen.screens.enumerated()), id: \.offset) { i, s in Text(s.localizedName).tag(i) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 280)
                }
                GridRow {
                    Image(systemName: "speaker.wave.2").frame(width: 20).accessibilityHidden(true)
                    Text(L10n.t("preflight.sound"))
                    Text(OutputDevice.shared.name ?? L10n.t("preflight.soundUnknown")).foregroundStyle(Theme.secondary)
                }
                GridRow {
                    Image(systemName: steps.isEmpty ? "xmark.square.fill" : "checkmark.circle").frame(width: 20).accessibilityHidden(true)
                    Text(L10n.t("preflight.steps"))
                    Text(skipped > 0 ? L10n.f("preflight.stepsSkipped", L10n.count("preflight.stepsCount", steps.count), skipped) : L10n.count("preflight.stepsCount", steps.count)).foregroundStyle(Theme.secondary)
                }
                GridRow {
                    Image(systemName: missing > 0 ? "exclamationmark.triangle" : "checkmark.circle").frame(width: 20).accessibilityHidden(true)
                    Text(L10n.t("preflight.media"))
                    Text(missing > 0 ? L10n.count("preflight.mediaMissing", missing) : L10n.count("preflight.mediaOK", talk.assets.count)).foregroundStyle(Theme.secondary)
                }
                if web > 0 {
                    GridRow {
                        Image(systemName: "info.circle").frame(width: 20).accessibilityHidden(true)
                        Text(L10n.t("preflight.web"))
                        Text(L10n.count("preflight.webCount", web)).foregroundStyle(Theme.secondary)
                    }
                }
                if flashing > 0 {
                    GridRow {
                        Image(systemName: "exclamationmark.triangle").frame(width: 20).accessibilityHidden(true)
                        Text(L10n.t("preflight.flashes"))
                        Text(L10n.count("preflight.flashesCount", flashing)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            Text(L10n.t("preflight.keys")).font(.callout).foregroundStyle(Theme.secondary)
            HStack {
                Spacer()
                Button(L10n.t("common.cancel"), role: .cancel) { close() }.keyboardShortcut(.cancelAction)
                Button(L10n.t("preflight.present")) {
                    let screens = NSScreen.screens
                    let screen = screens.indices.contains(screenIndex) ? screens[screenIndex] : nil
                    // The stage first, the sheet after: AppKit closes a sheet inside endSheet on the main thread, about
                    // 265 ms whatever its animation settings (measured 2026-11-30), and that stood before the stage's
                    // first frame. A second later the stage shows a still slide, where the pause can't be seen.
                    StepTimings.shared.measure("present.start") { PresentationController.shared.start(document, on: screen) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { StepTimings.shared.measure("present.sheetClose") { close() } }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(steps.isEmpty)
                .accessibilityIdentifier("preflightPresent")   // beside the toolbar's Present chip
            }
        }
        .padding(24)
        .frame(width: 560)
        .task { for film in films { document.checkFilm(film) } }
        .onAppear { PresentationController.shared.preflightAppeared() }
    }
}

// MARK: Voice

/// The microphone, which engine listens, the mode, live analysis, and a line to type for rehearsing.
/// Which microphone Listen takes (presenter-2's picker, 2026-12-02): the system's default or one of the Mac's inputs.
/// Choosing another while listening starts listening again on it.
struct MicrophoneMenu: View {
    let voice: VoiceController
    @State private var mic = Microphone.shared

    var body: some View {
        Menu {
            Picker(L10n.t("voice.microphone"), selection: Binding(get: { mic.chosen }, set: { uid in
                mic.choose(uid)
                if case .listening = voice.listening { voice.stop(); Task { await voice.start() } }
            })) {
                Text(L10n.t("voice.microphoneDefault")).tag("")
                ForEach(mic.inputs, id: \.uid) { Text(verbatim: $0.name).tag($0.uid) }
                if mic.chosenIsGone { Text(L10n.f("voice.microphoneGone", mic.chosenName)).tag(mic.chosen) }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: {
            Text(verbatim: label).lineLimit(1)
        }
        .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
        .help(L10n.t("voice.microphoneHelp"))
        .accessibilityLabel(L10n.t("voice.microphone"))
        .accessibilityValue(Text(verbatim: label))
        .accessibilityIdentifier("microphone")
    }

    var label: String {
        if mic.chosen.isEmpty { return L10n.t("voice.microphoneDefault") }
        return mic.chosenIsGone ? L10n.f("voice.microphoneGone", mic.chosenName) : mic.chosenName
    }
}

struct VoiceBar: View {
    let session: Session
    @State private var voice = VoiceController.shared
    @State private var line = ""

    var body: some View {
        HStack(spacing: 12) {
            Button(action: { voice.toggleListening() }) {
                Label(L10n.t(listening ? "voice.stop" : "voice.listen"), systemImage: listening ? "mic.fill" : "mic")
            }
            .help(L10n.t("voice.listenHelp"))
            MicrophoneMenu(voice: voice)
            switch voice.listening {
            case .listening:
                MicLevel()
                Text(voice.engine.map { L10n.f("voice.engine", $0) } ?? L10n.t("voice.waiting")).foregroundStyle(Theme.secondary).lineLimit(1)
                    .help(voice.skipped.joined(separator: "\n"))
            case .starting: ProgressView().controlSize(.small).accessibilityLabel(L10n.t("voice.starting"))
            case .failed(let m): StatusLine(.error, m).lineLimit(1)
            case .off: EmptyView()
            }
            Spacer()
            Picker(L10n.t("voice.mode"), selection: Binding(get: { session.state.mode }, set: { PresentationController.shared.tap(.mode($0)) })) {
                Text(L10n.t("voice.manual")).tag(NavigationMode.manual)
                Text(L10n.t("voice.assisted")).tag(NavigationMode.assisted)
            }
            .pickerStyle(.segmented)
            .tint(Theme.accentFill)   // white on the chosen segment: 4.8 : 1 on the fill, 3.2 on Nattblå
            .frame(width: 220)
            .help(L10n.t("voice.modeHelp"))
            Toggle(L10n.t("voice.live"), isOn: Binding(get: { voice.liveAnalysis }, set: { voice.setLiveAnalysis($0) }))
                .help(L10n.t("voice.liveHelp"))
            TextField(L10n.t("voice.typeLine"), text: $line).followsAccessibilityValue($line)
                .frame(width: 240)
                .onSubmit { if voice.typed(line) { line = "" } }
                .help(L10n.t("voice.typeHelp"))
                .accessibilityLabel(L10n.t("voice.typeLineLabel"))
                .accessibilityIdentifier("rehearseLine")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    var listening: Bool { if case .listening = voice.listening { true } else { false } }
}

/// The microphone's level while listening (COMFORT 28): its own view, so only it is drawn again ten times a second.
struct MicLevel: View {
    @State private var voice = VoiceController.shared

    var body: some View {
        Capsule().fill(Theme.muted.opacity(0.3))
            .overlay(alignment: .leading) {
                GeometryReader { g in Capsule().fill(Theme.accent).frame(width: g.size.width * CGFloat(voice.level)) }
            }
            .frame(width: 48, height: 6)
            .animation(.linear(duration: 0.1), value: voice.level)
            .accessibilityElement()
            .accessibilityLabel(L10n.t("voice.level"))
            .accessibilityValue(Text(Int(voice.level * 100), format: .percent))
    }
}

/// The private support: a suggested next step to confirm, the coach, a question for the audience, an answer to a
/// question (an unconfirmed suggestion), and what was heard. Never on the stage.
struct SupportCard: View {
    let session: Session
    @State private var voice = VoiceController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let sg = session.state.suggestion {
                VStack(alignment: .leading, spacing: 6) {
                    Label(L10n.t("voice.suggestion"), systemImage: "arrow.right.circle").font(.headline)
                    if !sg.reason.isEmpty { Text(sg.reason).foregroundStyle(Theme.secondary) }
                    HStack {
                        Button(L10n.t("voice.confirm")) { PresentationController.shared.tap(.confirm) }.keyboardShortcut(.defaultAction)
                        Button(L10n.t("voice.dismiss")) { PresentationController.shared.tap(.dismiss) }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.accent.opacity(0.16)))
            }
            if session.state.analyzing { HStack { ProgressView().controlSize(.small); Text(L10n.t("voice.analyzing")) } }
            if let q = session.state.slideSearch { HStack { ProgressView().controlSize(.small); Text(L10n.f("voice.searching", q)) } }
            if let e = session.state.aiError { StatusLine(.warning, e) }
            if session.state.detour != nil {
                Button(L10n.t("voice.backToTalk")) { PresentationController.shared.tap(.prev) }
            }
            if !session.state.coach.isEmpty { Label(session.state.coach, systemImage: "lightbulb") }
            if !session.state.question.isEmpty { Label(session.state.question, systemImage: "questionmark.bubble") }
            if !session.state.answer.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Label(session.state.answer, systemImage: "text.bubble")
                    Text(L10n.t("voice.answerNote")).font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            // The insight on the stage, drawn as its kind is (a quote in italics, a statement in bold) and named; Insight
            // Now beside it, off with its reason when it can't run (COMFORT 6).
            HStack {
                if !session.state.insight.isEmpty {
                    let kind = session.state.insightKind ?? .insight
                    let line = InsightWords.plain(session.state.insight)
                    Label { Text(line).italic(kind == .quote).fontWeight(kind == .statement ? .bold : nil) } icon: { Image(systemName: "quote.bubble") }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(L10n.f("voice.insightLine", L10n.t("insightKind.\(kind.rawValue)"), line))
                    Text(L10n.t("insightKind.\(kind.rawValue)")).font(.caption).foregroundStyle(Theme.secondary).accessibilityHidden(true)
                    Button(L10n.t("voice.clearInsight")) { PresentationController.shared.tap(.clearInsight) }
                }
                let why = session.state.analyzing ? L10n.t("voice.analyzing") : voice.insightNowUnavailable
                Button(L10n.t("voice.insightNow")) { voice.insightNow() }
                    .disabled(why != nil)
                    .help(why ?? L10n.t("voice.insightNowHelp"))
            }
            if let last = session.state.transcripts.last {
                Text(L10n.f(last.source == .text ? "voice.heardTyped" : "voice.heard", last.text)).font(.caption).foregroundStyle(Theme.secondary).lineLimit(3)
            }
        }
        .textSelection(.enabled)
    }
}
