import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerSession
import DrommerStage
import Network
import Observation

/// The local HTTP server for agents: the guide at `/drommer` and the API under `/api/v1`. Loopback only, on 9004 or
/// the first free port in 9401–9419 (SIBLINGS §1). The routing is DrommerAgent's, tested without a socket.
@MainActor
@Observable
final class AgentServer {
    static let shared = AgentServer()

    private(set) var port: UInt16?
    private(set) var failed = false
    @ObservationIgnored private var listener: NWListener?
    nonisolated static let queue = DispatchQueue(label: "drommer.agent-server")

    var agentPrompt: String? { port.map(AgentAPI.agentPrompt) }

    /// Long work agents follow at /api/v1/jobs; every talk window's footer shows what runs, with Stop.
    @ObservationIgnored let jobs = JobBoard()
    private(set) var agentJobs: [(id: String, label: String)] = []

    func start() {
        jobs.changed = { [weak self] in
            guard let self else { return }
            self.agentJobs = self.jobs.running.map { ($0.id, $0.label) }
        }
        guard listener == nil else { return }
        Task {
            for candidate in AgentAPI.ports {
                if let l = await Self.listen(on: candidate) {
                    listener = l
                    port = candidate
                    return
                }
            }
            failed = true
        }
    }

    nonisolated private static func listen(on port: UInt16) async -> NWListener? {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = false
        params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: NWEndpoint.Port(rawValue: port)!)
        guard let listener = try? NWListener(using: params) else { return nil }
        listener.newConnectionHandler = { connection in Self.handle(connection, port: port) }
        final class Once: @unchecked Sendable { var done = false }
        let once = Once()
        return await withCheckedContinuation { (continuation: CheckedContinuation<NWListener?, Never>) in
            listener.stateUpdateHandler = { state in
                guard !once.done else { return }
                switch state {
                case .ready:
                    once.done = true
                    continuation.resume(returning: listener)
                case .failed, .cancelled:
                    once.done = true
                    listener.cancel()
                    continuation.resume(returning: nil)
                default:
                    break
                }
            }
            listener.start(queue: queue)
        }
    }

    /// Connections being served; only touched on `queue` (the listener's and every connection's).
    nonisolated(unsafe) private static var open = 0

    nonisolated private static func handle(_ connection: NWConnection, port: UInt16) {
        guard open < AgentAPI.maxConnections else {
            connection.start(queue: queue)
            send(.error(AgentAPI.busy), on: connection)
            return
        }
        open += 1
        connection.stateUpdateHandler = { state in
            switch state {
            case .cancelled: open -= 1
            case .failed: connection.cancel()
            default: break
            }
        }
        connection.start(queue: queue)
        receive(connection, buffer: Data(), port: port)
    }

    /// Whether a connection's wait has been answered: set and read only on `queue` (the timer below and the receive
    /// callback both run there), so it needs no lock. It replaces a DispatchWorkItem, which isn't Sendable.
    final class Waiting: @unchecked Sendable { var answered = false }

    nonisolated private static func receive(_ connection: NWConnection, buffer: Data, port: UInt16) {
        let waiting = Waiting()
        // A connection that sends nothing for idleSeconds is closed.
        queue.asyncAfter(deadline: .now() + AgentAPI.idleSeconds) { if !waiting.answered { connection.cancel() } }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8 << 20) { data, _, isComplete, error in
            waiting.answered = true
            var buffer = buffer
            if let data { buffer.append(data) }
            switch AgentAPI.parse(buffer) {
            case .incomplete:
                if isComplete || error != nil { connection.cancel() } else { receive(connection, buffer: buffer, port: port) }
            case .invalid(let message):
                let tooLarge = message.contains("too large")
                send(.error(AgentAPI.APIError(tooLarge ? 413 : 400, tooLarge ? "too_large" : "bad_request", message)), on: connection)
            case .request(let request):
                if let refusal = AgentAPI.check(request, port: port) {
                    send(.error(refusal), on: connection)
                    return
                }
                Task { @MainActor in
                    send(AgentRouter.route(request, port: port, host: AppAgentHost.shared), on: connection)
                }
            }
        }
    }

    nonisolated private static func send(_ response: AgentAPI.Response, on connection: NWConnection) {
        connection.send(content: response.serialized, completion: .contentProcessed { _ in connection.cancel() })
    }
}

/// The app as DrommerAgent sees it.
@MainActor
final class AppAgentHost: AgentHost {
    static let shared = AppAgentHost()

    var appVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    var bundleID: String { Bundle.main.bundleIdentifier ?? "com.brattoo.drommer" }
    var processID: Int32 { ProcessInfo.processInfo.processIdentifier }
    #if DEBUG
    var debugStatus: [String: Any]? { DrommerTestHitchMeter.shared.status }

    /// e2e-perf's first write of a new talk: saves it (Save As) to a fixed file in this app's own container, without a
    /// panel, through the same save path a person's save takes (on another thread). Debug only.
    func debugAction(_ name: String, document: AgentDocument?) -> [String: Any]? {
        switch name {
        case "prefetch-off", "prefetch-on":
            PresentationController.DrommerTestPrefetchOff = name == "prefetch-off"
            return ["prefetch": name == "prefetch-on"]
        case "drop-on-selected":   // e2e-stage: three invented pictures dropped on the chosen slide, as a drag from Finder ends
            guard let doc = document as? TalkDocument, let id = doc.model.selection else { return nil }
            let folder = FileManager.default.temporaryDirectory.appending(path: "drop-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let urls = ["first", "second", "third"].enumerated().compactMap { i, name -> URL? in
                let image = NSImage(size: NSSize(width: 64, height: 36), flipped: false) { r in
                    NSColor(hue: CGFloat(i) / 3, saturation: 0.6, brightness: 0.8, alpha: 1).setFill(); r.fill(); return true
                }
                guard let tiff = image.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return nil }
                let url = folder.appending(path: "\(name).png")
                return (try? png.write(to: url)) != nil ? url : nil
            }
            doc.dropFiles(urls, as: .onSlide(id))
            try? FileManager.default.removeItem(at: folder)
            return ["dropped": urls.count]
        case "appearances":   // e2e-a11y: every visible window and whether it is dark (always dark since 2026-12-02)
            return ["windows": NSApp.windows.filter(\.isVisible).map { w -> [String: Any] in
                ["title": w.title, "dark": w.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua]
            }]
        case "stage-tuck":   // e2e-present: the stage window wholly under the presenter's
            return PresentationController.shared.debugTuckStage()
        case "film-state":   // e2e-present: the stage's film player as it is now, to find a film that doesn't start
            let c = PresentationController.shared, p = c.player.player
            let wait: String = switch p.timeControlStatus { case .paused: "paused"; case .waitingToPlayAtSpecifiedRate: "waiting"; case .playing: "playing"; @unknown default: "?" }
            let item: String = switch p.currentItem?.status { case .readyToPlay?: "ready"; case .failed?: "failed"; case .unknown?: "unknown"; default: "none" }
            return ["rate": Double(p.rate), "control": wait, "reason": p.reasonForWaitingToPlay?.rawValue ?? "", "item": item,
                    "error": p.currentItem?.error?.localizedDescription ?? "", "time": p.currentTime().seconds.isFinite ? p.currentTime().seconds : -1,
                    "file": c.player.url?.lastPathComponent ?? "", "cue": c.lastFilmCue.map { ["asset": $0.asset, "playing": $0.playing] as [String: Any] } ?? NSNull(), "trail": PacedStage.trail, "stageVisible": c.debugStageVisible]
        case "terminal-clicks":   // e2e-stage: the terminal intro's key clicks played so far
            return ["clicks": PresentationController.shared.terminalClicks]
        case "phone-off", "phone-on":   // e2e-probe's bisect: the phone, polls, SMS and credits, from the next Present on
            PresentationController.DrommerTestNoPhone = name == "phone-off"
            return ["phone": name == "phone-on"]
        case "presenter-off", "presenter-on":   // e2e-probe's bisect: no presenter window, from the next Present on
            PresentationController.DrommerTestNoPresenter = name == "presenter-off"
            return ["presenter": name == "presenter-on"]
        case "agent-control-on":   // what the presenter's Allow Agent Control does, for a run without the presenter window
            guard PresentationController.shared.isPresenting else { return ["allowAgentControl": false] }
            PresentationController.shared.allowAgentControl = true
            return ["allowAgentControl": true]
        case "insight":   // e2e-insight: the insight on the stage, its kind, this step's history, why Insight Now is off (read only)
            guard let s = PresentationController.shared.session else { return ["text": "", "kind": "", "shown": [String](), "now": ""] }
            return ["text": s.state.insight, "kind": s.state.insightKind?.rawValue ?? "", "shown": s.state.shownInsights ?? [],
                    "now": VoiceController.shared.insightNowUnavailable ?? ""]
        case "announced":   // what was last said to VoiceOver (read only)
            return ["text": Announce.DrommerTestLast]
        case "menu-shortcuts":   // check-shortcuts.py: every menu item as the menu bar has it, with its key and modifiers
            NSApp.mainMenu?.update()
            var items: [[String: Any]] = []
            func walk(_ menu: NSMenu, _ path: [String]) {
                menu.update()
                for item in menu.items where !item.isSeparatorItem && !item.isHidden {
                    let here = path + [item.title]
                    if let sub = item.submenu { walk(sub, here); continue }
                    let m = item.keyEquivalentModifierMask
                    items.append(["path": here.joined(separator: " › "), "key": item.keyEquivalent, "alternate": item.isAlternate,
                                  "mods": [(m.contains(.control), "control"), (m.contains(.option), "option"),
                                           (m.contains(.shift), "shift"), (m.contains(.command), "command")].filter(\.0).map(\.1)])
                }
            }
            for top in NSApp.mainMenu?.items ?? [] { if let sub = top.submenu { walk(sub, [top.title]) } }
            return ["items": items]
        case "presenter-same-turn", "presenter-after-commit":   // e2e-present-frame's A/B, from the next Present on
            PresentationController.DrommerTestPresenterSameTurn = name == "presenter-same-turn"
            return ["sameTurn": name == "presenter-same-turn"]
        case "next-preview-off", "next-preview-on":   // seen from the next Present on (the window is made then)
            PresenterView.DrommerTestNoNextPreview = name == "next-preview-off"
            return ["nextPreview": name == "next-preview-on"]
        case "insight-sv", "insight-en":   // e2e-insight: an invented live insight through live analysis's own path, no call
            let c = PresentationController.shared
            guard let s = c.session else { return ["insight": false] }
            let line = name == "insight-sv" ? "AI kan hjälpa, men har inte **alltid rätt**." : "The agent does the steps; you decide **what ships**."
            c.applyAnalysis(Analysis(advance: false, insight: line), epoch: s.state.epoch, utterance: "")
            return ["insight": line]
        case "timings-reset":   // e2e-present-frame: the frame gaps and step timings from now on only
            DrommerTestHitchMeter.shared.reset()
            return ["reset": true]
        case "slow-save-on", "slow-save-off":
            TalkDocument.DrommerTestSlowSave = name == "slow-save-on"
            return ["slowSave": name == "slow-save-on"]
        case "save":   // what ⌘S does: File › Save, at once
            guard let doc = document as? TalkDocument else { return nil }
            doc.save(nil)
            return ["saving": doc.fileURL?.lastPathComponent ?? ""]
        case "autosave":   // a timed autosave, as AppKit asks for one (held while a talk is presented and moving)
            guard let doc = document as? TalkDocument else { return nil }
            doc.autosave(withImplicitCancellability: true) { _ in }
            return ["asked": true]
        case "select-first", "select-last":   // e2e-chat-focus, e2e-stage: the first or last slide selected, as a click would
            guard let doc = document as? TalkDocument, let s = name == "select-first" ? doc.model.talk.slides.first : doc.model.talk.slides.last else { return nil }
            doc.model.selection = s.id
            return ["selected": s.id.uuidString]
        case "menu-state":   // the Slide menu's Save Slide to Library as AppKit last left it, and after a validation now
            let item = NSApp.mainMenu?.items.lazy.compactMap(\.submenu).flatMap(\.items)
                .first { $0.representedObject as? String == "slide.saveToLibrary" }
            let before = item?.isEnabled
            let target = item.flatMap { NSApp.target(forAction: $0.action!, to: nil, from: $0) }
            item?.menu?.update()
            return ["key": NSApp.keyWindow?.title ?? "", "main": NSApp.mainWindow?.title ?? "",
                    "responder": NSApp.keyWindow?.firstResponder.map { String(describing: type(of: $0)) } ?? "",
                    "target": target.map { String(describing: type(of: $0)) } ?? "", "before": before ?? false, "after": item?.isEnabled ?? false]
        case "selection":   // e2e-chat-focus: what the window has selected (read only)
            guard let doc = document as? TalkDocument else { return nil }
            return ["selected": doc.model.selected.map(\.uuidString)]
        case "select-last":   // the film's "window after": the slide an agent just added, selected as a click would
            guard let doc = document as? TalkDocument, let last = doc.model.talk.slides.last else { return nil }
            doc.model.selection = last.id
            return ["selected": last.id.uuidString]
        case "mark-generated":   // e2e-a11y: the talk's pictures as if Generate Image had made them (its own keep path), no call
            guard let doc = document as? TalkDocument else { return nil }
            let pictures = doc.model.talk.assets.filter { $0.kind == .image }
            for a in pictures { if let data = doc.imageData(for: a.id) { doc.keepPaid(data, asset: a) } }
            return ["generated": pictures.map(\.id)]
        case "import-list":   // e2e-a11y: the import list on an invented presenter-2 folder, without the system's open panel
            return (NSApp.delegate as? AppDelegate)?.debugShowImportList()
        case "key-tab", "key-backtab", "key-return", "key-escape", "key-1":
            // e2e-keyboard: one key as the keyboard gives it, to this app only: an NSEvent through NSApp.sendEvent to its
            // key window (key equivalents, the default and cancel buttons, then the first responder), nothing system-wide.
            guard let window = NSApp.keyWindow else { return ["sent": false] }
            let (chars, code, flags): (String, UInt16, NSEvent.ModifierFlags) = switch name {
            case "key-tab": ("\t", 48, [])
            case "key-backtab": ("\u{19}", 48, [.shift])
            case "key-return": ("\r", 36, [])
            case "key-1": ("1", 18, [])   // the presenter's easter egg key
            default: ("\u{1b}", 53, [])
            }
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: window.windowNumber, context: nil, characters: chars,
                                            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) {
                    NSApp.sendEvent(e)
                }
            }
            return ["sent": true, "window": window.title, "fullKeyboardAccess": NSApp.isFullKeyboardAccessEnabled]
        case "key-state":   // e2e-keyboard: where the keys go now (read only)
            let key = NSApp.keyWindow
            return ["key": key?.title ?? "", "isSheet": key?.isSheet ?? false,
                    "sheetOnMain": NSApp.mainWindow?.attachedSheet != nil,
                    "responder": key?.firstResponder.map { String(describing: type(of: $0)) } ?? "",
                    "fullKeyboardAccess": NSApp.isFullKeyboardAccessEnabled]
        case "pressure-relief":
            return DrommerTestHitchMeter.pressureRelief()
        case "duplicate":   // File › Duplicate (it goes through writeSafely too)
            guard let doc = document as? TalkDocument else { return nil }
            let copy = try? doc.duplicate()
            return ["duplicated": (copy as? TalkDocument)?.agentID ?? ""]
        default: break
        }
        guard name == "save-to-container", let doc = document as? TalkDocument, let type = doc.fileType else { return nil }
        let url = FileManager.default.temporaryDirectory.appending(path: "first-write-\(doc.agentID).drommer")
        try? FileManager.default.removeItem(at: url)
        doc.save(to: url, ofType: type, for: .saveAsOperation) { error in
            if let error { NSLog("debug save-to-container failed: %@", error.localizedDescription) }
        }
        return ["saving": url.lastPathComponent]
    }
    #endif

    /// Talk documents, frontmost first.
    var talks: [TalkDocument] {
        let ordered = NSApp.orderedDocuments.compactMap { $0 as? TalkDocument }
        let rest = NSDocumentController.shared.documents.compactMap { $0 as? TalkDocument }.filter { d in !ordered.contains { $0 === d } }
        return ordered + rest
    }

    var openDocuments: [AgentDocument] { talks }
    var frontmostDocumentID: String? { talks.first?.agentID }

    func createDocument(name: String?, requestedBy: String?) -> AgentDocument {
        let doc: TalkDocument
        if let start = talks.first(where: \.isUntouchedStart) {
            doc = start
            doc.openedAtLaunch = false
        } else {
            doc = TalkDocument()
            NSDocumentController.shared.addDocument(doc)
            doc.makeWindowControllers()
        }
        if let name, !name.isEmpty { doc.requestedName = name }
        doc.model.status = requestedBy.map { L10n.f("status.requestedBy", $0) }
        doc.windowControllers.forEach { $0.synchronizeWindowTitleWithDocumentName() }
        doc.showWindows()
        return doc
    }

    func actionName(for operations: [String]) -> String {
        operations.count == 1 ? L10n.t("op.\(operations[0])") : L10n.t("undo.agentChanges")
    }

    var presentation: PresentationInfo? { PresentationController.shared.info }
    /// Apple's speech models as Settings last saw them; the relay and its SMS bridge as set up in Settings › Relay (an
    /// address and a key, a bridge address), whether or not the server answers now (2026-12-02: they were left out, so
    /// an agent couldn't tell whether a relay was set up).
    var installedRequirements: [String: Bool] {
        var r = RequirementStatus.shared.installed
        r["relay"] = PhoneController.origin != nil && PhoneController.secret != nil
        r["sms-bridge"] = SMSController.bridge != nil
        return r
    }

    func presentationCommand(_ command: SessionCommand, id: String?, requestedBy: String?) throws(SessionError) -> Bool {
        let c = PresentationController.shared
        guard c.allowAgentControl else { throw SessionError("agent_control_off", "The presenter hasn't allowed agent control.") }
        // What the command changes and who asked, said as one announcement (PresentationController.collectedSpeech).
        c.collectedSpeech = []
        defer { c.collectedSpeech = nil }
        let ran = try c.command(command, id: id)
        if ran {
            c.lastRequest = L10n.f("status.requestedBy", requestedBy ?? L10n.t("presenter.anAgent"))
            Announce.say(PresentationController.sentences((c.collectedSpeech ?? []) + [c.lastRequest ?? ""]))
        }
        return ran
    }

    var library: Library { LibraryController.shared.library }

    func saveToLibrary(_ entry: LibrarySlide, from document: AgentDocument) throws(EditError) {
        guard let doc = document as? TalkDocument else { throw EditError("not_found", "That talk isn't open.") }
        try LibraryController.shared.save(entry, from: doc)
        libraryChanged("status.agentSavedToLibrary", entry)
    }

    func removeFromLibrary(_ id: UUID) throws(EditError) -> LibrarySlide {
        let entry = try LibraryController.shared.removeForAgent(id)
        libraryChanged("status.agentRemovedFromLibrary", entry)
        return entry
    }

    func restoreToLibrary(_ id: UUID) throws(EditError) -> LibrarySlide {
        let entry = try LibraryController.shared.restoreForAgent(id)
        libraryChanged("status.agentRestoredToLibrary", entry)
        return entry
    }

    /// An agent changed the library, which is out of sight unless its window is open: the talk window that can be
    /// seen says so, with Show Library (COMFORT 56).
    private func libraryChanged(_ key: String, _ entry: LibrarySlide) {
        guard let front = TalkDocument.frontInSight() else { return }
        front.model.receipt(L10n.f(key, entry.title.isEmpty ? L10n.t("studio.untitledSlide") : entry.title),
                            action: .init(title: L10n.t("status.showLibrary")) { LibraryWindow.show() })
    }

    func placeFromLibrary(_ id: UUID, in document: AgentDocument, placement: Placement, newID: UUID, requestedBy: String?) throws(EditError) {
        guard let doc = document as? TalkDocument else { throw EditError("not_found", "That talk isn't open.") }
        try LibraryController.shared.place(id, in: doc, placement: placement, newID: newID, separate: true)
        if let requestedBy {
            doc.model.receipt(L10n.f("status.requestedBy", requestedBy))
            doc.announceElsewhere(requestedBy)
        }
    }

    var jobs: JobBoard { AgentServer.shared.jobs }

    func paidService(generate: Bool) -> (name: String, keySaved: Bool, refusal: String?) {
        let p = generate ? AIChoice.imageProvider : AIChoice.textProvider
        let refusal = generate || p.visionModel != nil ? nil
            : "The text service chosen in Drömmer, \(p.name), can't describe pictures; the person can choose one that can in Settings › AI Services: \(Provider.forDescribing.map(\.name).joined(separator: ", "))."
        return (p.name, !p.needsKey || Keys.has(p.id), refusal)
    }

    /// The agent API's key status, from the register: saved or not, never the key itself.
    var providerKeys: [String: Any] {
        Dictionary(uniqueKeysWithValues: Provider.all.map { p in
            (p.id, ["name": p.name, "saved": Keys.has(p.id), "serves": p.serves.map(\.rawValue).sorted(),
                    "triedWithRealCall": p.triedWithRealCall, "usedForText": AIChoice.textProvider.id == p.id] as [String: Any])
        })
    }

    func generateImage(_ document: AgentDocument, slide: UUID, prompt: String, fromCurrent: Bool, handle: JobBoard.Handle) async throws(EditError) -> MediaAsset {
        guard let doc = document as? TalkDocument else { throw EditError("not_found", "That talk isn't open.") }
        let service = AIChoice.imageProvider
        guard let key = AIChoice.key(service) else { throw EditError("paid_not_allowed", "No \(service.name) key is saved in Drömmer.") }
        let base: Data? = fromCurrent ? doc.model.talk.content(of: slide)?.media?.assetID.flatMap(doc.imageData(for:)) : nil
        handle.requestLeft()
        let data: Data
        do throws(AIError) { data = try await service.generateImage(prompt: prompt, base: base, model: AIChoice.imageModelID(service), key: key, send: TalkDocument.send) }
        catch { throw EditError("service_failed", error.message) }
        // Paid for: kept in the talk even if the job is stopped now or the step undone later (COMFORT 59).
        let asset = try TalkPackage.asset(for: data, name: "generated.png")
        doc.keepPaid(data, asset: asset)
        guard !handle.isCanceled else { throw EditError("canceled", "Stopped; the picture is kept in the talk's media but not put on the slide.") }
        // On the slide as one step: undo takes it off the slide, never out of the talk.
        var patch = SlidePatch()
        patch.media = .some(.image(asset: asset.id))
        let add: [TalkEdit] = doc.model.talk.asset(asset.id) == nil ? [.addAsset(asset)] : []
        try doc.apply(add + [.updateSlide(id: slide, patch: patch)], actionName: L10n.t("op.generate_image"), requestedBy: L10n.t("presenter.anAgent"))
        return asset
    }

    func describeImage(_ document: AgentDocument, slide: UUID, handle: JobBoard.Handle) async throws(EditError) -> String {
        guard let doc = document as? TalkDocument else { throw EditError("not_found", "That talk isn't open.") }
        // The text service, by its model that sees pictures (the router refused one without such a model already).
        let service = AIChoice.textProvider
        guard let key = AIChoice.key(service) else { throw EditError("paid_not_allowed", "No \(service.name) key is saved in Drömmer.") }
        guard let data = doc.model.talk.content(of: slide)?.media?.assetID.flatMap(doc.imageData(for:)) else { throw EditError("not_an_image", "That slide doesn't show a picture.") }
        handle.requestLeft()
        let text: String
        do throws(AIError) { text = try await service.describe(data, language: doc.model.talk.settings.language, key: key, send: AIChoice.send(service)) }
        catch { throw EditError("service_failed", error.message) }
        if let assetID = doc.model.talk.content(of: slide)?.media?.assetID { doc.keepPaid(description: text, for: assetID) }
        guard !handle.isCanceled else { throw EditError("canceled", "Stopped; what came back isn't used.") }
        var patch = SlidePatch()
        patch.mediaDescription = text
        try doc.apply([.updateSlide(id: slide, patch: patch)], actionName: L10n.t("undo.mediaDescription"), requestedBy: L10n.t("presenter.anAgent"))
        return text
    }

    func transcribeFilm(_ document: AgentDocument, asset: String, language: String, engine: String,
                        progress: @escaping @MainActor (Double) -> Void) async throws(EditError) -> CaptionSet {
        guard let doc = document as? TalkDocument, let file = doc.model.talk.asset(asset)?.file, let data = doc.mediaData(file: file) else {
            throw EditError("not_found", "That film isn't in the talk any more.")
        }
        do {
            return try await FilmCaptions.captions(of: data, language: language == "en" ? "en-US" : "sv-SE", engine: engine, progress: progress)
        } catch {
            if case .modelMissing(let requirement, let message) = error { throw EditError("model_missing", "\(message) (requirement \(requirement))") }
            throw EditError(error.code, error.message)
        }
    }

    func handoutPDF(_ document: AgentDocument, options: Handout.Options) async throws(EditError) -> Data {
        guard let doc = document as? TalkDocument else { throw EditError("not_found", "That talk isn't open.") }
        guard !PDFMaker.shared.busy else { throw EditError("busy", "Another PDF is being made; try again in a moment.") }
        let (html, _) = HandoutRenderer.html(for: doc, options: options)
        let url = FileManager.default.temporaryDirectory.appending(path: "handout-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in PDFMaker.shared.make(html: html, to: url) { c.resume(returning: $0) } }
        guard ok, let data = try? Data(contentsOf: url) else { throw EditError("pdf_failed", "The PDF couldn't be made.") }
        return data
    }

    func handout(_ document: AgentDocument, options: Handout.Options) -> (html: String, omitted: Int) {
        guard let doc = document as? TalkDocument else { return ("", 0) }
        return HandoutRenderer.html(for: doc, options: options)
    }
}
