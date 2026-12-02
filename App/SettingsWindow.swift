import AppKit
import DrommerCore
import DrommerAI
import DrommerVoice
import SwiftUI
import DrommerStage

/// Drömmer › Settings… (⌘,): the AI services and their keys, and the speech engines.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    enum Tab: String { case services, voice, material, relay }

    /// Opens Settings on the tab that the asking feature needs (COMFORT 68): a missing key lands on AI Services, a
    /// missing relay or SMS bridge on Relay.
    static func show(_ tab: Tab? = nil) {
        if let tab { SettingsModel.shared.tab = tab }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 580), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = L10n.t("settings.windowTitle")
            w.isReleasedWhenClosed = false
            w.contentViewController = hostingController(SettingsView(), .system)
            w.center()
            window = w
        }
        window?.makeKeyAndOrderFront(nil)
    }
}

@MainActor
@Observable
final class SettingsModel {
    static let shared = SettingsModel()
    var tab: SettingsWindow.Tab = .services
}

struct SettingsView: View {
    @State private var model = SettingsModel.shared
    var body: some View {
        TabView(selection: $model.tab) {
            ServicesTab().tabItem { Label(L10n.t("settings.tabServices"), systemImage: "key") }.tag(SettingsWindow.Tab.services)
            VoiceTab().tabItem { Label(L10n.t("settings.tabVoice"), systemImage: "waveform") }.tag(SettingsWindow.Tab.voice)
            MaterialTab().tabItem { Label(L10n.t("settings.tabMaterial"), systemImage: "archivebox") }.tag(SettingsWindow.Tab.material)
            RelayTab().tabItem { Label(L10n.t("settings.tabRelay"), systemImage: "antenna.radiowaves.left.and.right") }.tag(SettingsWindow.Tab.relay)
        }
        .padding(20)
        .frame(width: 560, height: 580)
    }
}

/// Every service from the register (PROVIDERS rule 2), with its key field, its terms, and what is true about it (rule 3);
/// above them, which service and model the text features use.
struct ServicesTab: View {
    @State private var textID = AIChoice.textProvider.id
    @State private var imageID = AIChoice.imageProvider.id

    var body: some View {
        let p = Provider.named(textID) ?? .openRouter
        Form {
            Section(L10n.t("settings.textService")) {
                Picker(L10n.t("settings.textProvider"), selection: Binding(get: { textID }, set: { textID = $0; AIChoice.textProvider = Provider.named($0) ?? .openRouter })) {
                    ForEach(Provider.forText) { Text($0.name).tag($0.id) }
                }
                ModelField(title: L10n.t("settings.model"), provider: p, read: AIChoice.textModelID, write: AIChoice.setTextModel).id("text-\(p.id)")
                ModelField(title: L10n.t("settings.chatModel"), provider: p, read: AIChoice.chatModelID, write: AIChoice.setChatModel).id("chat-\(p.id)")
                if !AIWatch.shared.ready(p) {
                    Label(L10n.f("settings.needsKeyBelow", p.name), systemImage: "key").font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            Section(L10n.t("settings.imageService")) {
                Picker(L10n.t("settings.imageProvider"), selection: Binding(get: { imageID }, set: { imageID = $0; AIChoice.imageProvider = Provider.named($0) ?? .openRouter })) {
                    ForEach(Provider.forImages) { Text($0.name).tag($0.id) }
                }
                let ip = Provider.named(imageID) ?? .openRouter
                ModelField(title: L10n.t("settings.imageModel"), provider: ip, read: AIChoice.imageModelID, write: AIChoice.setImageModel, listable: false).id("image-\(ip.id)")
                Text(L10n.t("settings.imageHelp")).font(.caption).foregroundStyle(Theme.secondary)
                if !AIWatch.shared.ready(ip) {
                    Label(L10n.f("settings.needsKeyBelow", ip.name), systemImage: "key").font(.caption).foregroundStyle(Theme.secondary)
                }
            }
            ForEach(Provider.all) { ProviderSection(provider: $0) }
        }
        .formStyle(.grouped)
    }
}

/// A model: typed, or picked from the service's own list (`GET /models`, on the person's click; the key goes with it
/// where the list needs one).
struct ModelField: View {
    let title: String
    let provider: Provider
    let read: (Provider) -> String
    let write: (String, Provider) -> Void
    /// Whether the service's model list applies (it lists text models; image models are typed).
    var listable = true
    @State private var text = ""
    @State private var listed: [String] = []
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, text: $text).followsAccessibilityValue($text).labelsHidden()
                    .onSubmit { write(text.trimmingCharacters(in: .whitespaces), provider) }
                if !listable {
                    EmptyView()
                } else if listed.isEmpty {
                    Button(L10n.t("settings.listModels")) { load() }.disabled(loading).help(L10n.f("settings.listModelsHelp", provider.name))
                } else {
                    Menu(L10n.t("settings.pickModel")) {
                        ForEach(listed, id: \.self) { id in Button(id) { text = id; write(id, provider) } }
                    }
                    .fixedSize()
                }
                if loading { ProgressView().controlSize(.small).accessibilityLabel(L10n.t("settings.listing")) }
            }
        }
        .onAppear { text = read(provider) }
        if let problem { StatusLine(.error, problem).font(.caption) }
    }

    func load() {
        loading = true; problem = nil
        let key = AIChoice.key(provider)
        let p = provider
        Task {
            do throws(AIError) {
                listed = try await p.models(key: key, send: AIChoice.send(p))
                if listed.isEmpty { problem = L10n.t("settings.noModels") }
            } catch {
                problem = error.message
            }
            loading = false
        }
    }
}

/// One service: its key (or that it's saved), what is true about it, its terms in short, and the text consent.
struct ProviderSection: View {
    let provider: Provider
    @State private var draft = ""
    @State private var saved = false
    @State private var accepted = false
    @State private var problem: String?

    var body: some View {
        let p = provider
        Section(p.name) {
            if saved {
                LabeledContent(L10n.t("settings.key")) {
                    HStack {
                        Label(L10n.t("settings.keySaved"), systemImage: "checkmark.circle")
                        Button(L10n.t("settings.removeKey")) { Keys.remove(p.id); saved = false }
                            .accessibilityLabel(L10n.f("settings.removeKeyFor", p.name))
                    }
                }
            } else {
                SecureField(L10n.f("settings.keyFor", p.name), text: $draft).followsAccessibilityValue($draft)
                    .accessibilityLabel(L10n.f("settings.keyFor", p.name))   // a grouped form gives it no name of its own
                    .onSubmit { save() }
                    .accessibilityIdentifier("key-\(p.id)")
                Button(L10n.t("settings.saveKey")) { save() }.disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel(L10n.f("settings.saveKeyFor", p.name))
                if let problem { StatusLine(.error, problem).font(.caption) }
            }
            if !p.triedWithRealCall {
                Label(L10n.t("settings.notTried"), systemImage: "info.circle").font(.caption).foregroundStyle(Theme.secondary)
            }
            Text(L10n.t(p.termsKey)).font(.caption).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            Text(L10n.t("settings.ownKey")).font(.caption).foregroundStyle(Theme.secondary)
            HStack {
                Link(L10n.t("settings.getKey"), destination: URL(string: p.keysURL)!)
                Link(L10n.t("settings.terms"), destination: URL(string: p.termsURL)!)
            }
            if p.serves.contains(.text) {
                Toggle(L10n.t("settings.textAccepted"), isOn: Binding(get: { accepted }, set: { accepted = $0; TextNotice.set(p.id, $0) }))
            }
        }
        .onAppear { saved = Keys.has(p.id); accepted = TextNotice.accepted(p.id) }
    }

    func save() {
        let k = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { NSSound.beep(); return }
        guard Keys.save(k, for: provider.id) else { NSSound.beep(); problem = L10n.t("settings.keyNotSaved"); Announce.say(problem ?? ""); return }
        draft = ""
        problem = nil
        saved = true
    }
}

/// The LinkedIn archive's folder (read where it lies, read only) and the unknown-price ticks, which can be taken back.
struct MaterialTab: View {
    @State private var folder = ArchiveAccess.folder?.path
    /// The tick for the image service chosen now: each service's unknown price is understood on its own.
    @State private var image = PaidAsk.accepted("\(AIChoice.imageProvider.id)-image")
    @State private var vision = PaidAsk.accepted("\(AIChoice.textProvider.id)-vision")

    var body: some View {
        Form {
            Section(L10n.t("settings.archive")) {
                LabeledContent(L10n.t("settings.archiveFolder")) { Text(verbatim: folder ?? L10n.t("inspector.none")).foregroundStyle(Theme.secondary) }
                HStack {
                    Button(L10n.t("settings.archiveChoose")) { ArchiveAccess.choose(); folder = ArchiveAccess.folder?.path }
                    if folder != nil { Button(L10n.t("settings.archiveForget")) { ArchiveAccess.forget(); folder = nil } }
                }
                Text(L10n.t("settings.archiveHelp")).font(.caption).foregroundStyle(Theme.secondary)
            }
            Section(L10n.t("settings.paid")) {
                Toggle(L10n.f("settings.paidImage", AIChoice.imageProvider.name), isOn: Binding(get: { image }, set: { image = $0; PaidAsk.set("\(AIChoice.imageProvider.id)-image", $0) }))
                Toggle(L10n.f("settings.paidVision", AIChoice.textProvider.name), isOn: Binding(get: { vision }, set: { vision = $0; PaidAsk.set("\(AIChoice.textProvider.id)-vision", $0) }))
                Text(L10n.t("settings.paidHelp")).font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Which engine listens for each language, and why one isn't there (local first; PLAN §2.5).
struct VoiceTab: View {
    @State private var rows: [(String, String)] = []
    @State private var missing: [(code: String, name: String)] = []
    @State private var downloading: String?
    @State private var failed: String?

    var body: some View {
        Form {
            Section(L10n.t("settings.enginesTitle")) {
                ForEach(rows, id: \.0) { r in LabeledContent(r.0) { Text(verbatim: r.1).foregroundStyle(Theme.secondary) } }
                // Apple's model is fetched by macOS, only on this click (requirement apple-speech-<language>).
                ForEach(missing, id: \.code) { m in
                    HStack {
                        Button(L10n.f("settings.downloadApple", m.name)) { download(m.code) }.disabled(downloading != nil)
                        if downloading == m.code { ProgressView().controlSize(.small).accessibilityLabel(L10n.f("settings.downloadApple", m.name)) }
                    }
                }
                if let failed { StatusLine(.error, failed).font(.caption) }
                Text(L10n.t("settings.enginesHelp")).font(.caption).foregroundStyle(Theme.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await refresh() }
    }

    func download(_ code: String) {
        downloading = code
        failed = nil
        Task {
            do { try await AppleTranscriber().install(language: code) } catch { failed = L10n.f("settings.downloadFailed", error.localizedDescription) }
            downloading = nil
            await refresh()
        }
    }

    func refresh() async {
        var out: [(String, String)] = []
        var lacking: [(code: String, name: String)] = []
        for (code, name) in [("sv-SE", L10n.t("language.sv")), ("en-US", L10n.t("language.en"))] {
            let apple = await AppleTranscriber().status(for: code)
            RequirementStatus.shared.installed["apple-speech-\(code)"] = apple?.installed
            if let apple, !apple.installed { lacking.append((code, name)) }
            let mac: String = switch apple {
            case .some(let s) where s.installed: L10n.f("settings.engineMac", s.engine)
            case .some(let s): L10n.f("settings.engineMacMissing", s.engine)
            case nil: L10n.t("settings.engineMacNone")
            }
            out.append((name, mac))
        }
        let jammer = JammerTranscriber(ownBundleID: Bundle.main.bundleIdentifier ?? "com.brattoo.drommer") { r in
            let (d, resp) = try await LocalHTTP.session.data(for: r)   // Jämmer on 127.0.0.1: nothing cached (COMFORT 620092e)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (d, http)
        }
        out.append((L10n.t("settings.engineJammer"), await jammer.findPort() == nil ? L10n.t("settings.jammerNotRunning") : L10n.t("settings.jammerRunning")))
        rows = out
        missing = lacking
    }
}

/// What the agent API's requirements say is installed, refreshed at launch and whenever Settings › Speech looks.
@MainActor
final class RequirementStatus {
    static let shared = RequirementStatus()
    var installed: [String: Bool] = [:]

    func refresh() {
        Task {
            for code in ["sv-SE", "en-US"] { installed["apple-speech-\(code)"] = await AppleTranscriber().status(for: code)?.installed }
        }
    }
}
