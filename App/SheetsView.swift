import AppKit
import DrommerCore
import DrommerSession
import DrommerStage
import SwiftUI
import UniformTypeIdentifiers
import WebKit

// MARK: Talk Settings

@MainActor
extension TalkDocument {
    func updateSettings(_ undoKey: String, _ change: (inout SettingsPatch) -> Void) {
        var p = SettingsPatch()
        change(&p)
        do { try apply([.setSettings(p)], actionName: L10n.t(undoKey), separate: false) } catch { model.status = L10n.f("status.refused", error.message) }
    }

    func updateAppearance(_ undoKey: String, _ change: (inout AppearancePatch) -> Void) {
        var p = AppearancePatch()
        change(&p)
        do { try apply([.setAppearance(p)], actionName: L10n.t(undoKey), separate: false) } catch { model.status = L10n.f("status.refused", error.message) }
    }
}

/// The talk's own details and look (presenter-2 learned to give these a view of their own).
struct TalkSettingsView: View {
    let document: TalkDocument
    @Bindable var model: TalkModel
    let close: () -> Void
    @State private var intensity: Double?

    var body: some View {
        let s = model.talk.settings, a = model.talk.appearance
        VStack(spacing: 0) {
            Form {
                Section(L10n.t("settings.talk")) {
                    CommitField(label: L10n.t("settings.title"), value: s.title) { v in document.updateSettings("undo.talkTitle") { $0.title = v } }
                    CommitField(label: L10n.t("settings.subtitle"), value: s.subtitle) { v in document.updateSettings("undo.talkDetails") { $0.subtitle = v } }
                    CommitField(label: L10n.t("settings.speaker"), value: s.speaker) { v in document.updateSettings("undo.talkDetails") { $0.speaker = v } }
                    Stepper(value: Binding(get: { s.duration }, set: { v in document.updateSettings("undo.duration") { $0.duration = min(600, max(1, v)) } }), in: 1...600, step: 5) {
                        LabeledContent(L10n.t("settings.duration")) { Text(verbatim: L10n.f("settings.minutes", s.duration)).foregroundStyle(Theme.secondary) }
                    }
                    .accessibilityValue(L10n.f("settings.minutes", s.duration))   // read with its unit, not a bare number
                }
                Section(L10n.t("settings.audience")) {
                    CommitField(label: L10n.t("settings.audienceField"), value: s.audience, axis: .vertical) { v in document.updateSettings("undo.talkDetails") { $0.audience = v } }
                    CommitField(label: L10n.t("settings.brief"), value: s.brief, axis: .vertical) { v in document.updateSettings("undo.talkDetails") { $0.brief = v } }
                    CommitField(label: L10n.t("settings.context"), value: s.context, axis: .vertical) { v in document.updateSettings("undo.talkDetails") { $0.context = v } }
                    Text(L10n.t("settings.privateHelp")).font(.caption).foregroundStyle(Theme.secondary)
                }
                Section(L10n.t("settings.languages")) {
                    languagePicker("settings.language", s.language, \.language)
                    languagePicker("settings.spokenLanguage", s.spokenLanguage, \.spokenLanguage)
                    languagePicker("settings.insightLanguage", s.insightLanguage, \.insightLanguage)
                }
                Section(L10n.t("settings.look")) {
                    Picker(L10n.t("settings.background"), selection: Binding(get: { a.background.style }, set: { v in document.updateAppearance("undo.background") { $0.background = v } })) {
                        ForEach(DrommerCore.BackgroundStyle.allCases, id: \.self) { Text(L10n.t("background.\($0.rawValue)")).tag($0) }
                    }
                    // A drag is one step: the value shows while dragging and is committed when the drag ends (COMFORT 9, 18).
                    LabeledContent(L10n.t("settings.intensity")) {
                        HStack {
                            Slider(value: Binding(get: { intensity ?? Double(a.background.intensity) }, set: { intensity = $0 }), in: 0...100) { editing in
                                if !editing, let v = intensity { intensity = nil; document.updateAppearance("undo.background") { $0.intensity = Int(v.rounded()) } }
                            }
                            // Double-click or ⌥-click puts it back to the default, as one named step (COMFORT 65).
                            .simultaneousGesture(TapGesture(count: 2).onEnded { resetIntensity(a) })
                            .simultaneousGesture(TapGesture().onEnded { if NSEvent.modifierFlags.contains(.option) { resetIntensity(a) } })
                            .help(L10n.t("settings.intensityHelp"))
                            .accessibilityLabel(L10n.t("settings.intensity"))
                            .accessibilityValue(((intensity ?? Double(a.background.intensity)) / 100).formatted(.percent.precision(.fractionLength(0))))
                            .accessibilityAction(named: Text(L10n.t("settings.intensityReset"))) { resetIntensity(a) }
                            // The value can be typed too, and changed with ↑↓ (COMFORT 17).
                            CommitNumber(label: L10n.t("settings.intensity"), value: Int((intensity ?? Double(a.background.intensity)).rounded()), range: 0...100) { v in
                                document.updateAppearance("undo.background") { $0.intensity = v }
                            }
                            .frame(width: 52)
                            Text(verbatim: "%").foregroundStyle(Theme.secondary)
                        }
                    }
                    Toggle(L10n.t("settings.moving"), isOn: Binding(get: { a.background.moving }, set: { v in document.updateAppearance("undo.background") { $0.moving = v } }))
                    Picker(L10n.t("settings.transition"), selection: Binding(get: { a.transition }, set: { v in document.updateAppearance("undo.transition") { $0.transition = v } })) {
                        ForEach(TransitionStyle.allCases, id: \.self) { Text(L10n.t("transition.\($0.rawValue)")).tag($0) }
                    }
                    TransitionTryout(document: document, talk: document.model.talk)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(L10n.t("common.done")) { close() }.keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 560, height: 620)
        // Esc closes it too (COMFORT 42): its changes are already undoable steps, so nothing is lost. The sheet's
        // window does it (SheetWindow), also from a field with nothing to undo; no hidden button for it, which Full
        // Keyboard Access would land on.
    }

    func resetIntensity(_ a: DrommerCore.Appearance) {
        intensity = nil
        let standard = DrommerCore.Background().intensity
        guard a.background.intensity != standard else { return }
        document.updateAppearance("undo.resetIntensity") { $0.intensity = standard }
    }

    func languagePicker(_ key: String, _ value: String, _ field: WritableKeyPath<SettingsPatch, String?>) -> some View {
        Picker(L10n.t(key), selection: Binding(get: { value }, set: { v in document.updateSettings("undo.language") { $0[keyPath: field] = v } })) {
            ForEach(TalkSettings.languages, id: \.self) { Text(L10n.t("language.\($0)")).tag($0) }
        }
    }
}

// MARK: Share with the Audience

/// The audience handout (presenter-2 "Dela med publiken"): a web page or a PDF with what the audience saw.
struct ShareView: View {
    let document: TalkDocument
    let close: () -> Void
    @State private var language: String
    @State private var includeSummary = false
    @State private var result: String?
    @State private var failed = false
    /// The file just saved: Show in Finder goes to it (COMFORT 56, as Glimmer's exports).
    @State private var saved: URL?
    @State private var working = false

    init(document: TalkDocument, close: @escaping () -> Void) {
        self.document = document
        self.close = close
        _language = State(initialValue: document.model.talk.settings.language)
    }

    var hasSummaries: Bool {
        document.model.talk.slides.flatMap { [$0.content] + $0.subslides.map(\.content) }.contains { !$0.summary.isEmpty || !$0.points.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("share.title")).font(.title2.bold())
            Text(L10n.t("share.explain")).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            Picker(L10n.t("share.language"), selection: $language) {
                ForEach(TalkSettings.languages, id: \.self) { Text(L10n.t("language.\($0)")).tag($0) }
            }
            .frame(maxWidth: 300)
            if hasSummaries {
                Toggle(L10n.t("share.summary"), isOn: $includeSummary)
                Text(L10n.t("share.summaryHelp")).font(.caption).foregroundStyle(Theme.secondary)
            }
            if let result {
                HStack {
                    Label(result, systemImage: failed ? "exclamationmark.triangle" : "checkmark.circle").foregroundStyle(Theme.secondary)
                    if let saved, !failed {
                        Button(L10n.t("share.showInFinder")) { NSWorkspace.shared.activateFileViewerSelecting([saved]) }.buttonStyle(.link)
                    }
                }
            }
            HStack {
                if working { ProgressView().controlSize(.small).accessibilityLabel(L10n.t("share.working")) }
                Spacer()
                Button(L10n.t("common.close"), role: .cancel) { close() }.keyboardShortcut(.cancelAction)
                Button(L10n.t("share.savePDF")) { save(pdf: true) }.disabled(working)
                Button(L10n.t("share.saveWeb")) { save(pdf: false) }.keyboardShortcut(.defaultAction).disabled(working)
            }
        }
        .padding(24)
        .frame(width: 520)
    }

    func save(pdf: Bool) {
        let (html, omitted) = HandoutRenderer.html(for: document, options: Handout.Options(language: language, includeSummary: includeSummary))
        let panel = NSSavePanel()
        panel.allowedContentTypes = [pdf ? .pdf : .html]
        let base = document.model.talk.settings.title.isEmpty ? document.displayName ?? "Talk" : document.model.talk.settings.title
        panel.nameFieldStringValue = SafeName.file(base + (pdf ? ".pdf" : ".html"), fallback: pdf ? "Talk.pdf" : "Talk.html")
        // Each kind of export remembers its own folder (COMFORT 70).
        let key = pdf ? "ShareFolderPDF" : "ShareFolderWeb"
        if let dir = UserDefaults.standard.url(forKey: key) { panel.directoryURL = dir }
        guard let window = NSApp.keyWindow else { return }
        panel.beginSheetModal(for: window) { response in
            MainActor.assumeIsolated {
                guard response == .OK, let url = panel.url else { return }
                UserDefaults.standard.set(url.deletingLastPathComponent(), forKey: key)
                let done = { (ok: Bool) in
                    working = false
                    failed = !ok
                    saved = ok ? url : nil
                    result = ok ? (omitted > 0 ? L10n.f("share.savedOmitted", url.lastPathComponent, L10n.count("share.omittedMedia", omitted)) : L10n.f("share.saved", url.lastPathComponent))
                        : L10n.t("share.failed")
                }
                if pdf {
                    working = true
                    PDFMaker.shared.make(html: html, to: url, done: done)
                } else {
                    done((try? html.write(to: url, atomically: true, encoding: .utf8)) != nil)
                }
            }
        }
    }
}

/// Prints the handout to a 16:9 PDF, one slide per page, off screen.
@MainActor
final class PDFMaker: NSObject, WKNavigationDelegate {
    static let shared = PDFMaker()
    private var web: WKWebView?
    private var job: (url: URL, done: (Bool) -> Void)?
    /// One PDF at a time (one off-screen web view).
    var busy: Bool { job != nil }

    /// The PDF is printed to a hidden name beside the target and moved into place only when it is whole (COMFORT,
    /// Jämmer's lesson): an interrupted export never leaves half a file under the real name.
    func make(html: String, to url: URL, done: @escaping (Bool) -> Void) {
        let w = WKWebView(frame: NSRect(x: 0, y: 0, width: 1152, height: 648))
        w.navigationDelegate = self
        web = w
        let partial = url.deletingLastPathComponent().appending(path: ".\(url.lastPathComponent).partial")
        job = (partial, { ok in
            guard ok else { try? FileManager.default.removeItem(at: partial); done(false); return }
            do {
                if FileManager.default.fileExists(atPath: url.path) { _ = try FileManager.default.replaceItemAt(url, withItemAt: partial) }
                else { try FileManager.default.moveItem(at: partial, to: url) }
                done(true)
            } catch {
                try? FileManager.default.removeItem(at: partial)
                done(false)
            }
        })
        w.loadHTMLString(html, baseURL: nil)
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        MainActor.assumeIsolated {
            guard let job else { return }
            let info = NSPrintInfo()
            info.paperSize = NSSize(width: 1152, height: 648)
            info.topMargin = 0; info.bottomMargin = 0; info.leftMargin = 0; info.rightMargin = 0
            info.jobDisposition = .save
            info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = job.url
            let op = webView.printOperation(with: info)
            op.showsPrintPanel = false
            op.showsProgressPanel = false
            op.view?.frame = webView.bounds
            let ok = op.run()
            self.job = nil
            self.web = nil
            job.done(ok)
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        MainActor.assumeIsolated {
            job?.done(false)
            job = nil
            web = nil
        }
    }
}

/// Try an entrance as the stage will play it: the talk's, between two of its own slides (pictures first), in Talk
/// Settings; or one slide's own, from the step before it, in the inspector (presenter-2's per-slide try, 2026-12-02).
struct TransitionTryout: View {
    /// The step before and the slide to enter, and whether they are one slide's steps and the slide's chapter.
    struct Pair { var from: SlideContent; var to: SlideContent; var sameSlide: Bool; var chapter: Int }

    let document: TalkDocument
    let talk: Talk
    /// nil: two of the talk's own slides, with the talk's entrance.
    var slidePair: Pair? = nil
    /// Narrow (the inspector): the picture above the button and the caption.
    var stacked = false
    var axID = "tryTransition"
    @State private var second = false
    @State private var player = StagePlayer()

    var pair: Pair? {
        if let slidePair { return slidePair }
        let enabled = talk.slides.filter(\.content.enabled)
        let pictures = enabled.filter { if case .image? = $0.content.media { true } else { false } }
        let two = Array((pictures.count >= 2 ? pictures : enabled).prefix(2))
        return two.count == 2 ? Pair(from: two[0].content, to: two[1].content, sameSlide: false, chapter: 1) : nil
    }

    var body: some View {
        if let p = pair {
            // There and back: the entrance into `to` when it comes in, and back to `from` the other way.
            let (shown, other) = second ? (p.to, p.from) : (p.from, p.to)
            let effect = Transitions.resolve(style: p.to.transition ?? talk.appearance.transition, from: other, to: shown,
                                             sameSlide: p.sameSlide, chapter: second ? p.chapter : max(0, p.chapter - 1))
            let stage = StageState(step: second ? 1 : 0, count: 2, epoch: 0, version: 0, blackout: false, insight: "", slide: StageSlide(shown),
                                   videoPlaying: false, videoWaiting: false, background: talk.appearance.background, transition: effect)
            let picture = StageView(stage: stage, transition: effect, media: document.stageMedia(for: stage), player: player, compact: true)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(height: 126)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)   // the caption beside it says what it plays
            let controls = VStack(alignment: .leading, spacing: 6) {
                Button(L10n.t("settings.tryTransition")) {
                    withAnimation(.easeInOut(duration: StageView.duration(effect))) { second.toggle() }
                }
                .accessibilityIdentifier(axID)
                Text(L10n.f("settings.tryBetween", p.from.title, p.to.title)).font(.caption).foregroundStyle(Theme.secondary)
            }
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: 8) { picture; controls }
                } else {
                    HStack(alignment: .center, spacing: 12) { picture; controls }
                }
            }
            // A film side shows its first frame, paused, as the Studio's slide does.
            .onAppear { showFilm(of: shown) }
            .onChange(of: second) { showFilm(of: second ? p.to : p.from) }
        } else {
            Text(L10n.t("settings.tryNeedsTwo")).font(.caption).foregroundStyle(Theme.secondary)
        }
    }

    private func showFilm(of content: SlideContent) {
        if case .video(let a, _, _)? = content.media { player.sync(url: document.mediaURL(for: a), playing: false) } else { player.stop() }
    }
}
