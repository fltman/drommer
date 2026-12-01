import AppKit
import DrommerAI
import DrommerCore
import Foundation

/// Which service and model each AI feature uses, chosen in Settings from the one register (PROVIDERS rule 2): the
/// text service and its model (live analysis, translation, suggestions, the phone's SMS answers) and the chat's model
/// on the same service. Keys are read from the Keychain when a call is made and passed with it (rule 1).
@MainActor
enum AIChoice {
    static let textProviderKey = "TextProvider"

    /// The text service (OpenRouter until the person picks another).
    static var textProvider: Provider {
        get { Provider.named(UserDefaults.standard.string(forKey: textProviderKey) ?? "").flatMap { $0.serves.contains(.text) ? $0 : nil } ?? .openRouter }
        set { UserDefaults.standard.set(newValue.id, forKey: textProviderKey); AIWatch.shared.changed() }
    }

    /// Where a service's chosen model is kept: OpenRouter keeps the names it had ("TextModel", "ChatModel"), so a
    /// model chosen before stays chosen; the others have their own.
    static func modelKey(_ kind: String, _ p: Provider) -> String { p.id == Provider.openRouter.id ? kind : "\(kind).\(p.id)" }

    static func textModelID(_ p: Provider) -> String {
        UserDefaults.standard.string(forKey: modelKey("TextModel", p)).flatMap { $0.isEmpty ? nil : $0 } ?? p.defaultTextModel ?? ""
    }
    static func chatModelID(_ p: Provider) -> String {
        UserDefaults.standard.string(forKey: modelKey("ChatModel", p)).flatMap { $0.isEmpty ? nil : $0 } ?? textModelID(p)
    }
    static func setTextModel(_ id: String, for p: Provider) { UserDefaults.standard.set(id, forKey: modelKey("TextModel", p)); AIWatch.shared.changed() }
    static func setChatModel(_ id: String, for p: Provider) { UserDefaults.standard.set(id, forKey: modelKey("ChatModel", p)); AIWatch.shared.changed() }

    /// The key for a service ("" for a local one, which needs none); nil when a cloud service has none saved.
    static func key(_ p: Provider) -> String? {
        guard p.needsKey else { return "" }
        return Keys.read(p.id).flatMap { $0.isEmpty ? nil : $0 }
    }
    static var hasTextKey: Bool { key(textProvider) != nil }

    /// How a request to this service leaves: a server on this Mac through LocalHTTP (nothing cached, a964872).
    static func send(_ p: Provider) -> Send {
        p.kind == .local ? { r in
            let (d, resp) = try await LocalHTTP.session.data(for: r)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (d, http)
        } : TalkDocument.send
    }
    static var textAccepted: Bool { TextNotice.accepted(textProvider.id) }

    /// The text model for JSON answers, when there is a key (nil: none saved).
    static func textModel() -> (any TextModel)? {
        let p = textProvider
        guard let k = key(p) else { return nil }
        return p.textModel(textModelID(p), key: k, send: send(p))
    }

    /// The chat's model, which calls tools.
    static func toolModel() -> (any ToolModel)? {
        #if DEBUG
        if DrommerTestChat.on { return DrommerTestChat() }
        #endif
        let p = textProvider
        guard let k = key(p) else { return nil }
        return p.toolModel(chatModelID(p), key: k, send: send(p))
    }

    // MARK: Images

    static let imageProviderKey = "ImageProvider"

    /// The image service for Generate Image (OpenRouter until the person picks another).
    static var imageProvider: Provider {
        get { Provider.named(UserDefaults.standard.string(forKey: imageProviderKey) ?? "").flatMap { $0.serves.contains(.image) ? $0 : nil } ?? .openRouter }
        set { UserDefaults.standard.set(newValue.id, forKey: imageProviderKey); AIWatch.shared.changed() }
    }
    static func imageModelID(_ p: Provider) -> String {
        UserDefaults.standard.string(forKey: modelKey("ImageModel", p)).flatMap { $0.isEmpty ? nil : $0 } ?? p.defaultImageModel ?? ""
    }
    static func setImageModel(_ id: String, for p: Provider) { UserDefaults.standard.set(id, forKey: modelKey("ImageModel", p)); AIWatch.shared.changed() }

    /// Why Describe with AI can't run on the chosen text service (no model there sees pictures), naming the ones that
    /// can; nil when it can.
    static var describeRefusal: String? {
        let p = textProvider
        guard p.visionModel == nil else { return nil }
        return L10n.f("ai.cantDescribe", p.name, Provider.forDescribing.map(\.name).formatted(.list(type: .or)))
    }

    /// "This needs a key for Berget AI (Settings › AI Services)."
    static var noKeyMessage: String { L10n.f("ai.noKeyFor", textProvider.name) }

    /// What leaves the Mac is said first, once per service (PROVIDERS rule 7, the text exemption): the person's click.
    /// `title` names the feature asking ("Live analysis sends text to …").
    static func acceptText(title: String, extra: String? = nil) -> Bool {
        let p = textProvider
        if TextNotice.accepted(p.id) { return true }
        let a = NSAlert()
        a.messageText = L10n.f(title, p.name)
        a.informativeText = L10n.f("notice.textBody", p.name, p.name) + (extra.map { "\n\n" + $0 } ?? "")
        a.addCancelButton()
        a.addRiskyButton(L10n.f("notice.textAccept", p.name))   // sends text to a service: the person's click, not Return
        guard a.runModal() == .alertSecondButtonReturn else { return false }
        TextNotice.set(p.id, true)
        return true
    }
}

/// The AI choices as something a window can watch (Flimmer's bug, 2026-12-01: a key added in Settings reached an open
/// project only when it was reopened). A key saved or removed, or a service or model chosen, bumps `revision`; a view
/// that reads `ready` or `chatLine` is drawn again at once, and every open talk drops a note that a key is needed once
/// that key is there.
@MainActor
@Observable
final class AIWatch {
    static let shared = AIWatch()
    private(set) var revision = 0

    func changed() {
        revision += 1
        for case let doc as TalkDocument in NSDocumentController.shared.documents { doc.aiChoiceChanged() }
    }

    /// Whether a service can be called now: a local one needs no key, a cloud one has one saved. Asked without
    /// reading the key (Keys.has), so drawing a window never waits on the Keychain's question.
    func ready(_ p: Provider) -> Bool {
        _ = revision
        return !p.needsKey || Keys.has(p.id)
    }

    /// The chat column's line: the service and model it runs on, or that there is no key.
    var chatLine: String {
        let p = AIChoice.textProvider
        return ready(p) ? L10n.f("chat.runsOn", p.name, AIChoice.chatModelID(p)) : L10n.t("chat.noKeyShort")
    }
}
