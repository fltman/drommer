import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import SwiftUI
import DrommerStage

/// A paid step never starts without a question that shows the price — here always "not known in advance", with the
/// rule and the source — and the person's own yes (SIBLINGS "Betalt kräver alltid en fråga", "Okänt pris"). Cancel is
/// the default, so Return never pays (COMFORT 60). The unknown-price tick is made once per service and stays in
/// Settings, where it can be taken back; the unknown-price line shows every time.
@MainActor
enum PaidAsk {
    static func key(_ service: String) -> String { "UnknownPriceAccepted.\(service)" }
    static func accepted(_ service: String) -> Bool { UserDefaults.standard.bool(forKey: key(service)) }
    static func set(_ service: String, _ on: Bool) { UserDefaults.standard.set(on, forKey: key(service)) }

    /// `service` e.g. "openrouter-image". Returns true only on the person's yes.
    static func confirm(title: String, what: String, service: String, button: String) -> Bool {
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = title
        a.informativeText = what + "\n\n" + L10n.t("paid.unknownPrice")
        let cancel = a.addCancelButton()
        cancel.setAccessibilityIdentifier("paidCancel")
        a.addRiskyButton(button)   // it costs money: never on Return
        if !accepted(service) {
            a.showsSuppressionButton = true
            a.suppressionButton?.title = L10n.t("paid.understandUnknown")
        }
        guard a.runModal() == .alertSecondButtonReturn else { return false }
        if !accepted(service) {
            guard a.suppressionButton?.state == .on else {
                let n = NSAlert()
                n.messageText = L10n.t("paid.tickFirst")
                n.addButton(withTitle: L10n.t("common.ok"))
                n.runModal()
                return false
            }
            set(service, true)
        }
        return true
    }
}

@MainActor
extension TalkDocument {
    /// Every request to an AI service goes through here (OpenRouter: text, images, vision, credits).
    static func send(_ r: URLRequest) async throws -> (Data, HTTPURLResponse) {
        #if DEBUG
        if PaidStub.on { return PaidStub.answer(r) }
        #endif
        let (d, resp) = try await URLSession.shared.data(for: r)
        guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (d, http)
    }

    /// One AI step per window; Stop in the footer cancels that step and nothing else (COMFORT 7): not the chat, not
    /// captions, not another window. A plain Task, never detached, so the cancel reaches URLSession's request.
    func runAI(_ label: String, paid: Bool, _ work: @escaping @MainActor () async -> Void) {
        guard model.aiWork == nil else { model.status = L10n.t("ai.busy"); NSSound.beep(); return }
        let step = AIWork(label: label, paid: paid)
        model.aiWork = step
        model.status = L10n.t(label)
        model.aiTask = Task { [weak self] in
            await work()
            // Only this step's own end clears the footer: after Stop, a newer step may already be running (S1).
            guard let self else { return }
            model.aiWork = WindowStep.after(step, current: model.aiWork)
            if model.aiWork == nil { model.aiTask = nil }
        }
    }

    func stopAI() {
        guard let work = model.aiWork else { return }
        model.aiTask?.cancel()
        model.aiTask = nil
        model.aiWork = nil
        // A paid request that already left may be charged; whatever comes back is not used.
        model.status = L10n.t(work.paid ? "ai.stoppedPaid" : "ai.stopped")
    }

    /// Generate Image… : asks with the price, makes the image, puts it on the slide as one step (what was paid for stays).
    func generateImage(for id: UUID, prompt: String, fromCurrent: Bool) {
        let service = AIChoice.imageProvider, modelID = AIChoice.imageModelID(service)
        guard let key = AIChoice.key(service) else { model.needsKey(L10n.f("ai.noKeyFor", service.name), for: service); return }
        // What leaves the Mac is said first (rule 7): Hedra keeps an uploaded picture in its file storage.
        let upload = fromCurrent && service.id == Provider.hedra.id ? " " + L10n.t("paid.hedraUpload") : ""
        guard PaidAsk.confirm(title: L10n.f("paid.imageTitle", service.name), what: L10n.f("paid.imageWhat", service.name, modelID) + upload,
                              service: "\(service.id)-image", button: L10n.t("paid.generate")) else { return }
        let base: Data? = fromCurrent ? model.talk.content(of: id)?.media?.assetID.flatMap(imageData(for:)) : nil
        runAI("ai.generating", paid: true) { [self] in
            do throws(AIError) {
                let data = try await service.generateImage(prompt: prompt, base: base, model: modelID, key: key, send: Self.send)
                // Paid for: kept in the talk even if this is stopped now or undone later (COMFORT 59).
                if let asset = try? TalkPackage.asset(for: data, name: "generated.png") { keepPaid(data, asset: asset) }
                guard !Task.isCancelled else { return }
                setMedia(data, name: "generated.png", on: id)
                model.receipt(L10n.t("ai.generated"))
            } catch {
                if !Task.isCancelled { model.failed(error.message) { [weak self] in self?.generateImage(for: id, prompt: prompt, fromCurrent: fromCurrent) } }
            }
        }
    }

    /// Describe with AI on the chosen text service, by its model that sees pictures (Glimmer's check of the siblings,
    /// 2026-12-01: it always went to OpenRouter). The picture goes to the service, so it asks every time, with the price.
    func describeImage(for id: UUID) {
        let service = AIChoice.textProvider
        if let refusal = AIChoice.describeRefusal {
            model.status = refusal
            model.statusAction = TalkModel.StatusAction(title: L10n.t("ai.openSettings")) { SettingsWindow.show(.services) }
            return
        }
        guard let key = AIChoice.key(service) else { model.needsKey(L10n.f("ai.noKeyFor", service.name), for: service); return }
        guard let data = model.talk.content(of: id)?.media?.assetID.flatMap(imageData(for:)) else { NSSound.beep(); return }
        guard PaidAsk.confirm(title: L10n.f("paid.describeTitle", service.name), what: L10n.f("paid.describeWhat", service.name, service.visionModel ?? ""),
                              service: "\(service.id)-vision", button: L10n.t("paid.describe")) else { return }
        let language = model.talk.settings.language
        runAI("ai.describing", paid: true) { [self] in
            do throws(AIError) {
                let text = try await service.describe(data, language: language, key: key, send: AIChoice.send(service))
                if let assetID = model.talk.content(of: id)?.media?.assetID { keepPaid(description: text, for: assetID) }
                guard !Task.isCancelled else { return }
                var p = SlidePatch()
                p.mediaDescription = text
                try? apply([.updateSlide(id: id, patch: p)], actionName: L10n.t("undo.mediaDescription"), separate: true)
                model.status = nil
            } catch {
                if !Task.isCancelled { model.failed(error.message) { [weak self] in self?.describeImage(for: id) } }
            }
        }
    }

    /// Translate with AI: a paid text request under the text exemption (the notice once per service, no price
    /// question). What comes back is kept (S2): a Stop after it came doesn't apply it, and asking again for the same
    /// text uses it instead of paying again.
    func translate(_ id: UUID, to language: String) {
        guard let content = model.talk.content(of: id) else { return }
        if let kept = keptTranslation(of: content, slide: id, language: language) {
            try? apply([.setTranslation(id: id, language: language, translation: kept)], actionName: L10n.t("undo.translate"), separate: true)
            model.receipt(L10n.t("ai.translationKept"))
            return
        }
        guard let textModel = AIChoice.textModel() else { model.needsKey(AIChoice.noKeyMessage, for: AIChoice.textProvider); return }
        guard ChatNotice.accept() else { return }
        runAI("ai.translating", paid: true) { [self] in
            do throws(AIError) {
                let t = try await Translation.translate(content, to: language, model: textModel)
                keepPaid(translation: t, of: content, slide: id, language: language)
                guard !Task.isCancelled else { return }
                try? apply([.setTranslation(id: id, language: language, translation: t)], actionName: L10n.t("undo.translate"), separate: true)
                model.status = nil
            } catch {
                if !Task.isCancelled { model.failed(error.message) { [weak self] in self?.translate(id, to: language) } }
            }
        }
    }

    /// A slide from one of the speaker's own posts: its text as the source, its link, its stored media (the first as
    /// the slide's picture, the rest as subslides), all as one step (presenter-2 `LinkedInArchive.actions`).
    func addSlide(fromPost id: String, archive: LinkedInArchive, after: UUID?) {
        guard let post = try? archive.post(id) else { NSSound.beep(); return }
        var edits: [TalkEdit] = []
        var talk = model.talk
        var media: [Media] = []
        for url in post.media.prefix(20) {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let asset = try? TalkPackage.asset(for: data, name: url.lastPathComponent) else { continue }
            storeMedia(data, file: asset.file)
            if talk.asset(asset.id) == nil { edits.append(.addAsset(asset)); talk.assets.append(asset) }
            media.append(asset.kind == .image ? .image(asset: asset.id) : .video(asset: asset.id, autoplay: true, startLabel: ""))
        }
        let main = UUID()
        var p = SlidePatch()
        p.title = String(post.title.prefix(100)); p.sourceText = String(post.body.prefix(Limits.longText)); p.sourceURL = post.url
        p.showTitle = media.isEmpty; p.media = .some(media.first)
        edits.append(.addSlide(id: main, parent: nil, placement: after.map { .after($0) } ?? .end, patch: p))
        for (i, m) in media.dropFirst().enumerated() {
            var sp = SlidePatch()
            sp.title = "\(post.title.prefix(80)) · \(i + 2)"; sp.showTitle = false; sp.media = .some(m); sp.sourceURL = post.url
            edits.append(.addSlide(id: UUID(), parent: main, placement: .end, patch: sp))
        }
        do {
            try apply(edits, actionName: L10n.t("undo.fromPost"), separate: false)
            model.selection = main
        } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }
}

/// Generate Image… : a prompt, optionally from the slide's current picture. Generate isn't the default (Return never
/// starts a paid step); the price question comes after.
struct GenerateImageView: View {
    let document: TalkDocument
    let id: UUID
    let hasImage: Bool
    let close: () -> Void
    @State private var prompt = ""
    @State private var fromCurrent = false
    @FocusState private var promptFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("ai.imageSheetTitle")).font(.title2.bold())
            TextField(L10n.t("ai.imagePrompt"), text: $prompt, axis: .vertical).followsAccessibilityValue($prompt).lineLimit(3...8)
                .accessibilityLabel(L10n.t("ai.imagePromptLabel"))
                .accessibilityIdentifier("imagePrompt")
                .focused($promptFocused)
                .onAppear { promptFocused = true }   // the sheet exists to type into it
            if hasImage { Toggle(L10n.t("ai.fromCurrent"), isOn: $fromCurrent) }
            Text(L10n.t("paid.unknownPrice")).font(.caption).foregroundStyle(Theme.secondary)
            HStack {
                Spacer()
                Button(L10n.t("common.cancel"), role: .cancel) { close() }.keyboardShortcut(.cancelAction)
                Button(L10n.t("paid.generate")) {
                    close()
                    document.generateImage(for: id, prompt: prompt, fromCurrent: fromCurrent)
                }
                .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("paidGenerate")
            }
        }
        .padding(24)
        .frame(width: 480)
    }
}

/// AI credits in the presenter window (presenter-2 "Krediter"): what is left at OpenRouter, read every minute while a
/// talk runs and a key is saved. Two free reads; nothing is spent. Click opens the account's billing page.
@MainActor
@Observable
final class CreditsController {
    static let shared = CreditsController()
    private(set) var balance: CreditBalance?
    @ObservationIgnored private var task: Task<Void, Never>?

    func start() {
        guard task == nil else { return }
        #if DEBUG
        // The paid stub's placeholder key has no account: nothing to read, so no badge (it read "Credits unknown").
        if PaidStub.on { return }
        #endif
        task = Task {
            while !Task.isCancelled {
                if let key = Keys.read(Provider.openRouter.id), !key.isEmpty {
                    balance = await CreditBalance.fetch(key: key, send: TalkDocument.send)
                } else {
                    balance = nil
                }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    var text: String? {
        guard let b = balance else { return nil }
        switch b.status {
        case .balance, .keyLimit: return b.remainingUSD.map { L10n.f("credits.left", $0) }
        case .unverified: return L10n.t("credits.unverified")
        case .unavailable, .notConfigured: return L10n.t("credits.unknown")
        }
    }

    var help: String {
        guard let b = balance else { return "" }
        if b.limitedByKey, let a = b.accountUSD { return L10n.f("credits.keyLimitHelp", a) }
        return b.status == .keyLimit ? L10n.t("credits.keyOnlyHelp") : L10n.t("credits.help")
    }
}

struct CreditsBadge: View {
    @State private var credits = CreditsController.shared
    var body: some View {
        if let t = credits.text {
            Button { NSWorkspace.shared.open(CreditBalance.billingPage) } label: {
                Label(t, systemImage: "creditcard").monospacedDigit()
            }
            .buttonStyle(.borderless)
            .hoverHighlight()
            .help(credits.help)
            .accessibilityHint(L10n.t("credits.opensBilling"))
        }
    }
}
