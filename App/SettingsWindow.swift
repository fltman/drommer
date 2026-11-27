import AppKit
import DrommerCore
import DrommerAI
import DrommerVoice
import SwiftUI

/// Drömmer › Settings… (⌘,): the AI services and their keys, and the speech engines.
@MainActor
enum SettingsWindow {
    private static var window: NSWindow?

    enum Tab: String { case services, voice, material, phone }

    /// Opens Settings on the tab that the asking feature needs (COMFORT 68): a missing key lands on AI Services, a
    /// missing relay or SMS bridge on Phone.
    static func show(_ tab: Tab? = nil) {
        if let tab { SettingsModel.shared.tab = tab }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 460), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = L10n.t("settings.windowTitle")
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: SettingsView())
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
            PhoneTab().tabItem { Label(L10n.t("settings.tabPhone"), systemImage: "iphone") }.tag(SettingsWindow.Tab.phone)
        }
        .padding(20)
        .frame(width: 560, height: 460)
    }
}

/// Every service from the register (PROVIDERS rule 2), with its key field, its terms, and what is true about it (rule 3).
struct ServicesTab: View {
    @State private var draft = ""
    @State private var saved = Keys.has(Provider.openRouter.id)
    @State private var accepted = TextNotice.accepted(Provider.openRouter.id)
    @State private var model = UserDefaults.standard.string(forKey: "TextModel") ?? (Provider.openRouter.defaultTextModel ?? "")
    @State private var problem: String?

    var body: some View {
        let p = Provider.openRouter
        Form {
            Section(p.name) {
                if saved {
                    LabeledContent(L10n.t("settings.key")) {
                        HStack {
                            Label(L10n.t("settings.keySaved"), systemImage: "checkmark.circle")
                            Button(L10n.t("settings.removeKey")) { Keys.remove(p.id); saved = false }
                        }
                    }
                } else {
                    SecureField(L10n.t("settings.key"), text: $draft)
                        .onSubmit { save() }
                    Button(L10n.t("settings.saveKey")) { save() }.disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    if let problem { StatusLine(.error, problem).font(.caption) }
                }
                if !p.triedWithRealCall {
                    Label(L10n.t("settings.notTried"), systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                }
                Text(L10n.t("settings.ownKey")).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Link(L10n.t("settings.getKey"), destination: URL(string: p.keysURL)!)
                    Link(L10n.t("settings.terms"), destination: URL(string: p.termsURL)!)
                }
                TextField(L10n.t("settings.model"), text: $model)
                    .onSubmit { UserDefaults.standard.set(model, forKey: "TextModel") }
                Toggle(L10n.t("settings.textAccepted"), isOn: Binding(get: { accepted }, set: { accepted = $0; TextNotice.set(p.id, $0) }))
                Text(L10n.t("notice.textBody")).font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    func save() {
        let k = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !k.isEmpty else { NSSound.beep(); return }
        guard Keys.save(k, for: Provider.openRouter.id) else { NSSound.beep(); problem = L10n.t("settings.keyNotSaved"); Announce.say(problem ?? ""); return }
        draft = ""
        problem = nil
        saved = true
    }
}

/// The LinkedIn archive's folder (read where it lies, read only) and the unknown-price ticks, which can be taken back.
struct MaterialTab: View {
    @State private var folder = ArchiveAccess.folder?.path
    @State private var image = PaidAsk.accepted("openrouter-image")
    @State private var vision = PaidAsk.accepted("openrouter-vision")

    var body: some View {
        Form {
            Section(L10n.t("settings.archive")) {
                LabeledContent(L10n.t("settings.archiveFolder"), value: folder ?? L10n.t("inspector.none"))
                HStack {
                    Button(L10n.t("settings.archiveChoose")) { ArchiveAccess.choose(); folder = ArchiveAccess.folder?.path }
                    if folder != nil { Button(L10n.t("settings.archiveForget")) { ArchiveAccess.forget(); folder = nil } }
                }
                Text(L10n.t("settings.archiveHelp")).font(.caption).foregroundStyle(.secondary)
            }
            Section(L10n.t("settings.paid")) {
                Toggle(L10n.t("settings.paidImage"), isOn: Binding(get: { image }, set: { image = $0; PaidAsk.set("openrouter-image", $0) }))
                Toggle(L10n.t("settings.paidVision"), isOn: Binding(get: { vision }, set: { vision = $0; PaidAsk.set("openrouter-vision", $0) }))
                Text(L10n.t("settings.paidHelp")).font(.caption).foregroundStyle(.secondary)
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
                ForEach(rows, id: \.0) { r in LabeledContent(r.0, value: r.1) }
                // Apple's model is fetched by macOS, only on this click (requirement apple-speech-<language>).
                ForEach(missing, id: \.code) { m in
                    HStack {
                        Button(L10n.f("settings.downloadApple", m.name)) { download(m.code) }.disabled(downloading != nil)
                        if downloading == m.code { ProgressView().controlSize(.small).accessibilityLabel(L10n.f("settings.downloadApple", m.name)) }
                    }
                }
                if let failed { StatusLine(.error, failed).font(.caption) }
                Text(L10n.t("settings.enginesHelp")).font(.caption).foregroundStyle(.secondary)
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
