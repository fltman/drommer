import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerSession
import DrommerStage
import Observation

/// What the talk window shows: the talk and what is selected. The document owns it.
@MainActor
@Observable
final class TalkModel {
    var talk = Talk()
    /// The selected slides and subslides (the list allows several, COMFORT 32).
    var selected: Set<UUID> = []
    /// The one selected step, when exactly one is (the inspector and the canvas show it).
    var selection: UUID? {
        get { selected.count == 1 ? selected.first : nil }
        set { selected = newValue.map { [$0] } ?? [] }
    }
    /// A request to scroll the slide list to a step selected out of the person's hands (the chat's change, COMFORT 56);
    /// a count, so the same step can be asked for twice. A click never sets it: the list doesn't jump under the pointer.
    private(set) var reveal: (id: UUID?, count: Int) = (nil, 0)
    func show(_ id: UUID) { selection = id; reveal = (id, reveal.count + 1) }
    /// A line in the window's footer, e.g. "Requested by Flimmer". A new line drops the old one's way on.
    var status: String? { didSet { if status != oldValue { statusAction = nil } } }
    /// The footer line's way on, when what it reports changed out of sight (COMFORT 56).
    var statusAction: StatusAction?
    /// The service a footer line says needs a key, and that line (`needsKey`).
    @ObservationIgnored var keyNeeded: (service: String, message: String)?
    /// The AI step this window is waiting for (Generate Image, Describe, Translate), with Stop in the footer.
    var aiWork: AIWork?
    @ObservationIgnored var aiTask: Task<Void, Never>?
    /// The floating panels the toolbar's chips turn on and off (the series' shape): the slide list, the inspector, and
    /// the assistant, which takes the inspector's place on the right.
    var showSlides = true
    var showInspector = true
    var showChat = false
    /// A narrow window: the chips show their icons only (their names stay for VoiceOver).
    var narrow = false
    /// A save is writing on another thread and has taken a moment (the footer says "Saving…").
    var saving = false
    /// Films checked for flashing (F4), by asset id: the inspector and the preflight check say when one may flash.
    var filmFlashes: [String: FilmFlashCheck.Finding] = [:]
    @ObservationIgnored var filmChecks: Set<String> = []
}

extension TalkModel {
    /// A receipt in the footer ("Saved to the library", "A new version came back"): it goes away by itself after six
    /// seconds unless something else was said since (COMFORT 55). Errors are set on `status` and stay until the next.
    @MainActor
    /// A way on from the status line ("Show Library", "Show"): the change it reports happened out of sight (COMFORT 56).
    struct StatusAction {
        let title: String
        let run: @MainActor () -> Void
    }

    /// A failure in the footer with its way on (COMFORT 50): Try Again reruns the same step (a paid one asks again); it
    /// stays until the next line.
    func failed(_ message: String, retry: @escaping @MainActor () -> Void) {
        status = L10n.f("ai.failed", message)
        statusAction = StatusAction(title: L10n.t("ai.tryAgain"), run: retry)
        Announce.say(status ?? "")
    }

    /// A step that needs a key: the line says which, with Open Settings on the right tab (Settings opens too). The
    /// line goes by itself once that service's key is saved (`aiChoiceChanged`).
    func needsKey(_ message: String, for service: Provider) {
        status = message
        statusAction = StatusAction(title: L10n.t("ai.openSettings")) { SettingsWindow.show(.services) }
        keyNeeded = (service.id, message)
        SettingsWindow.show(.services)
    }

    /// The AI choices changed (AIWatch): a footer line that a key is needed goes once that key is there.
    func aiChoiceChanged() {
        guard let needed = keyNeeded else { return }
        guard status == needed.message else { keyNeeded = nil; return }
        guard let service = Provider.named(needed.service), AIWatch.shared.ready(service) else { return }
        status = nil
        keyNeeded = nil
    }

    /// A line in the footer for six seconds, read out by VoiceOver; with a way to what changed out of sight, twelve.
    func receipt(_ text: String, action: StatusAction? = nil) {
        status = text
        statusAction = action
        Announce.say(text)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(action == nil ? 6 : 12))
            if self?.status == text { self?.status = nil; self?.statusAction = nil }
        }
    }
}

/// The window's one AI step (DrommerAgent `WindowStep`: each step is itself, so a stopped one ending late leaves a
/// newer one alone).
typealias AIWork = WindowStep

/// A talk on disk: a `.drommer` package (DrommerCore `TalkPackage`). Every change goes through `apply`, whether it
/// comes from a menu, the slide list or the agent API, so the same operation follows the same rules (COMFORT 39).
@MainActor
final class TalkDocument: NSDocument, AgentDocument {
    let model = TalkModel()
    /// This talk's editor chat.
    let chat = ChatController()

    /// A key saved or removed, or a service or model chosen, in Settings (AIWatch): what this window says about it.
    func aiChoiceChanged() {
        model.aiChoiceChanged()
        chat.aiChoiceChanged()
    }
    /// The package's media files, by file name.
    private(set) var media: [String: FileWrapper] = [:]
    let agentID = UUID().uuidString
    /// The name an agent gave a new talk, until it is saved.
    var requestedName: String?
    /// The empty talk opened at launch: an agent's first new talk replaces it while it is untouched.
    var openedAtLaunch = false
    /// Paid work kept whatever undo does (COMFORT 59): generated pictures and AI descriptions.
    private(set) var paid = PaidResults()

    override class var autosavesInPlace: Bool { true }

    override init() {
        super.init()
        chat.document = self
        #if DEBUG
        // e2e-perf's probe for the NSTableView reentrancy warning at open: the slide list or the inspector (a Form, a
        // table too) hidden from the start, to see which table it is.
        if UserDefaults.standard.bool(forKey: "DrommerTestHideSlides") { model.showSlides = false }
        if UserDefaults.standard.bool(forKey: "DrommerTestHideInspector") { model.showInspector = false }
        #endif
    }

    override func makeWindowControllers() {
        addWindowController(TalkWindowController(document: self))
    }

    override func fileWrapper(ofType typeName: String) throws -> FileWrapper {
        try TalkPackage.wrapper(for: model.talk, media: media)
    }

    // MARK: Autosave while presenting

    /// A timed autosave waits while a talk is presented and moving (AutosaveHold): AppKit is told it was cancelled, and
    /// the presentation controller asks again at Stop or after a quiet minute. An autosave AppKit needs (closing,
    /// quitting, keeping a version: not implicitly cancellable) goes at once, and ⌘S is a save, not an autosave.
    override func autosave(withImplicitCancellability autosavingIsImplicitlyCancellable: Bool, completionHandler: @escaping (Error?) -> Void) {
        let c = PresentationController.shared
        if AutosaveHold.holds(presenting: c.isPresenting && !c.quitting, lastStepChange: c.lastStepChange, now: Date(),
                              implicitlyCancellable: autosavingIsImplicitlyCancellable) {
            c.holdAutosave(of: self)
            StepTimings.shared.record("autosave.held", ms: 0)
            completionHandler(CocoaError(.userCancelled))
            return
        }
        super.autosave(withImplicitCancellability: autosavingIsImplicitlyCancellable, completionHandler: completionHandler)
    }

    // MARK: Saving on another thread

    /// The talk and its media as the save found them, taken on the main thread (canAsynchronouslyWrite runs there just
    /// before the write starts) and used by the write on the other thread.
    final class SaveSnapshot: @unchecked Sendable {
        private let lock = NSLock()
        private var value: (talk: Talk, media: [String: FileWrapper])?
        func set(_ talk: Talk, _ media: [String: FileWrapper]) { lock.withLock { value = (talk, media) } }
        func take() -> (talk: Talk, media: [String: FileWrapper])? { lock.withLock { defer { value = nil }; return value } }
        var isTaken: Bool { lock.withLock { value != nil } }
    }
    nonisolated let saveSnapshot = SaveSnapshot()
    /// When the save started, for the step timer's "save.held".
    final class SaveStart: @unchecked Sendable {
        private let lock = NSLock()
        private var value: ContinuousClock.Instant?
        func set(_ v: ContinuousClock.Instant) { lock.withLock { value = v } }
        func take() -> ContinuousClock.Instant? { lock.withLock { defer { value = nil }; return value } }
    }
    nonisolated let saveStarted = SaveStart()
    @ObservationIgnored private var savingToken: UUID?

    /// Every save writes on another thread: a new talk's first write (every byte new: 3.4–4.4 s for 250 photos) used
    /// to freeze the window. The snapshot is taken here, on the main thread; "Saving…" shows if it takes a moment.
    override func canAsynchronouslyWrite(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType) -> Bool {
        StepTimings.shared.measure("save.snapshot") { saveSnapshot.set(model.talk, media) }
        saveStarted.set(ContinuousClock.now)
        let token = UUID()
        savingToken = token
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            if let self, savingToken == token { model.saving = true }
        }
        return true
    }

    /// On the other thread, first: the snapshot is already taken (canAsynchronouslyWrite), so the window is let go at
    /// once, before NSDocument's file coordination and the rest (an autosave held the window 239 ms in the A/B run).
    /// An edit made from here on isn't in this save, and NSDocument's change count keeps the talk edited for the next.
    nonisolated override func writeSafely(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType) throws {
        if saveSnapshot.isTaken {
            if let start = saveStarted.take() {
                let d = ContinuousClock.now - start
                StepTimings.shared.record("save.held", ms: Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15)
            }
            unblockUserInteraction()
        }
        try super.writeSafely(to: url, ofType: typeName, for: saveOperation)
    }

    #if DEBUG
    /// Debug only: a save waits 2 s before its bytes, so e2e-perf can edit during it (POST /api/v1/debug/slow-save-on).
    nonisolated(unsafe) static var DrommerTestSlowSave = false
    #endif

    /// On the other thread: the wrapper tree from the snapshot, then the bytes, linking unchanged media from the old
    /// package (originalContentsURL).
    nonisolated override func write(to url: URL, ofType typeName: String, for saveOperation: NSDocument.SaveOperationType,
                                    originalContentsURL absoluteOriginalContentsURL: URL?) throws {
        defer { DispatchQueue.main.async { [weak self] in self?.savingEnded() } }
        guard let snapshot = saveSnapshot.take() else {
            // No snapshot: a write that didn't come through canAsynchronouslyWrite. Done the plain way.
            try super.write(to: url, ofType: typeName, for: saveOperation, originalContentsURL: absoluteOriginalContentsURL)
            return
        }
        try TalkPackage.write(snapshot.talk, media: snapshot.media, to: url, originalContentsURL: absoluteOriginalContentsURL) {
            unblockUserInteraction()   // already done in writeSafely; harmless when it was
            #if DEBUG
            if Self.DrommerTestSlowSave { Thread.sleep(forTimeInterval: 2) }
            #endif
        }
    }

    private func savingEnded() {
        savingToken = nil
        model.saving = false
    }

    override func read(from fileWrapper: FileWrapper, ofType typeName: String) throws {
        do {
            let (talk, media) = try TalkPackage.read(fileWrapper)
            // Drömmer doesn't read documents concurrently (canConcurrentlyReadDocuments is false), so this is the main
            // thread, and the wrappers never leave it.
            nonisolated(unsafe) let wrappers = media
            MainActor.assumeIsolated {
                model.talk = talk
                self.media = wrappers
                paid = PaidResults(from: talk)
            }
        } catch {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadCorruptFileError,
                          userInfo: [NSLocalizedDescriptionKey: L10n.t("error.read"), NSLocalizedFailureReasonErrorKey: error.message])
        }
    }

    override var displayName: String! {
        get { fileURL == nil ? (requestedName ?? super.displayName) : super.displayName }
        set { super.displayName = newValue }
    }

    var isUntouchedStart: Bool { openedAtLaunch && fileURL == nil && !isDocumentEdited && model.talk == Talk(id: model.talk.id) }

    // MARK: Changing the talk

    /// Applies edits as one named undo step. `separate` keeps steps that arrive without a user event (the API, a
    /// sibling) from merging into one another (SIBLINGS §2, Glimmer's `UndoManager.separateStep`).
    func apply(_ edits: [TalkEdit], actionName: String, separate: Bool) throws(EditError) {
        let next = try model.talk.applying(edits)
        guard next != model.talk else { return }
        if separate, let um = undoManager {
            um.separateStep { setTalk(next, actionName: actionName) }
        } else {
            setTalk(next, actionName: actionName)
        }
    }

    private func setTalk(_ new: Talk, actionName: String) {
        // Undo restores whole earlier talks; paid work goes back in, so undo takes it off a slide, never out of the talk.
        let talk = new.keeping(paid)
        let old = model.talk
        model.talk = talk
        // The selection is set only when it changes: setting it to the same set still told the slide list it changed,
        // and the list's table then updated during its own update.
        var selected = model.selected.filter { talk.locate($0) != nil }
        // A talk with slides always has one selected (as in Keynote): the first slide an agent adds, or what remains
        // after the selected slide is deleted, so the inspector and the Slide menu have something to work on.
        if selected.isEmpty, let first = talk.slides.first { selected = [first.id] }
        if selected != model.selected { model.selected = selected }
        undoManager?.registerUndo(withTarget: self) { doc in
            MainActor.assumeIsolated { doc.setTalk(old, actionName: actionName) }
        }
        undoManager?.setActionName(actionName)
    }

    // MARK: AgentDocument

    var agentName: String { displayName }
    var talk: Talk { model.talk }
    var hasUnsavedChanges: Bool { isDocumentEdited }

    func apply(_ edits: [TalkEdit], actionName: String, requestedBy: String?) throws(EditError) {
        try apply(edits, actionName: actionName, separate: true)
        if let requestedBy {
            model.receipt(L10n.f("status.requestedBy", requestedBy))
            announceElsewhere(requestedBy)
        }
    }

    func undoLast() -> String? {
        guard let um = undoManager, um.canUndo else { return nil }
        let name = um.undoActionName
        um.undo()
        return name.isEmpty ? "Change" : name
    }

    func redoLast() -> String? {
        guard let um = undoManager, um.canRedo else { return nil }
        let name = um.redoActionName
        um.redo()
        return name.isEmpty ? "Change" : name
    }

    func mediaBytes(_ assetID: String) -> Data? { model.talk.asset(assetID).flatMap { mediaData(file: $0.file) } }

    /// Whether this talk's window can be seen now: not minimised, not a background tab, not covered, the app not hidden.
    var inSight: Bool {
        guard !NSApp.isHidden, let w = windowControllers.first?.window else { return false }
        return w.isVisible && !w.isMiniaturized && w.occlusionState.contains(.visible)
    }

    /// An agent changed this talk while its window is out of sight: the talk window that can be seen says so, with
    /// Show (COMFORT 56). The change itself is already in this window's own footer and its undo.
    func announceElsewhere(_ requestedBy: String) {
        guard !inSight, let front = Self.frontInSight(besides: self) else { return }
        front.model.receipt(L10n.f("status.changedElsewhere", requestedBy, displayName ?? ""),
                            action: .init(title: L10n.t("status.show")) { [weak self] in self?.showWindows() })
    }

    /// The talk window that can be seen, the key one first (nil: none can be seen).
    static func frontInSight(besides other: TalkDocument? = nil) -> TalkDocument? {
        let shown = NSDocumentController.shared.documents.compactMap { $0 as? TalkDocument }.filter { $0 !== other && $0.inSight }
        return shown.first(where: { $0.windowControllers.first?.window?.isKeyWindow == true }) ?? shown.first
    }

    func addMedia(_ data: Data, name: String, requestedBy: String?) throws(EditError) -> MediaAsset {
        let asset = try TalkPackage.asset(for: data, name: name)
        if media[asset.file] == nil { media[asset.file] = TalkPackage.mediaWrapper(data, file: asset.file) }
        if model.talk.asset(asset.id) == nil {
            try apply([.addAsset(asset)], actionName: L10n.t("op.media_add"), requestedBy: requestedBy)
        }
        return asset
    }

    /// Keeps a paid picture in the talk from now on (its bytes, and the asset even when no slide uses it).
    func keepPaid(_ data: Data, asset: MediaAsset) {
        storeMedia(data, file: asset.file)
        paid.keep(asset)
        model.talk = model.talk.keeping(paid)
        updateChangeCount(.changeDone)
    }

    /// The person removed these (Remove Unused…): no longer kept.
    func forgetPaid(_ ids: [String]) { paid.forget(ids) }

    /// Keeps a translation the paid text service sent (S2), for the same text: not applied by itself.
    func keepPaid(translation: SlideTranslation, of source: SlideContent, slide: UUID, language: String) {
        paid.keep(translation, of: source, slide: slide, language: language)
    }

    /// A translation already paid for, of exactly this slide text.
    func keptTranslation(of source: SlideContent, slide: UUID, language: String) -> SlideTranslation? {
        paid.translation(of: source, slide: slide, language: language)
    }

    /// Keeps what a paid vision call said with its picture.
    func keepPaid(description: String, for assetID: String) {
        paid.keep(description: description, for: assetID)
        model.talk = model.talk.keeping(paid)
        updateChangeCount(.changeDone)
    }

    /// A talk made elsewhere (the presenter-2 import), with its media; it counts as a change, so it is saved.
    func load(_ talk: Talk, media: [String: Data]) {
        model.talk = talk
        self.media = Dictionary(uniqueKeysWithValues: media.map { ($0.key, TalkPackage.mediaWrapper($0.value, file: $0.key)) })
        updateChangeCount(.changeDone)
    }

    /// Keeps a media file (from the library, a drop, the API) in the package; the asset itself is an edit.
    func storeMedia(_ data: Data, file: String) {
        if media[file] == nil { media[file] = TalkPackage.mediaWrapper(data, file: file) }
    }

    /// The talk's media as files, for the Studio's stage preview, film stills and the handout: put once into this
    /// window's cache folder when first asked for (removed when the document closes).
    var mediaCache: URL { FileManager.default.temporaryDirectory.appending(path: "studio-\(agentID)") }

    /// The saved package's media folder: media already saved is copied from there (a clone on APFS) rather than read
    /// into memory and written again (MediaFiles).
    var packageMedia: [URL] { fileURL.map { [$0.appending(path: TalkPackage.mediaFolder)] } ?? [] }

    func mediaURL(for assetID: String) -> URL? {
        guard let asset = model.talk.asset(assetID) else { return nil }
        let url = mediaCache.appending(path: asset.file)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        try? FileManager.default.createDirectory(at: mediaCache, withIntermediateDirectories: true)
        let placed = MediaFiles.place(asset.file, in: mediaCache, from: packageMedia) { mediaData(file: asset.file) }
        return placed == .missing ? nil : url
    }

    /// The media one stage state shows, as files, for a `StageView` in the Studio. Only that slide's files are put
    /// in the cache: the 250-photo run wrote all of them (130 MB, read into memory first) at the Studio's first
    /// drawing, on the main thread (heavy point #2).
    func stageMedia(for stage: StageState) -> StageMediaFiles {
        for id in stage.slide?.assetIDs ?? [] { _ = mediaURL(for: id) }
        return StageMediaFiles(folder: mediaCache, files: Dictionary(model.talk.assets.map { ($0.id, $0.file) }, uniquingKeysWith: { a, _ in a }))
    }

    override func close() {
        try? FileManager.default.removeItem(at: mediaCache)
        super.close()
    }

    /// Whether a film may flash more than three times a second (F4): checked once per film, in the background, from
    /// its file in the cache; the answer lands in `model.filmFlashes`. Only said, never blocked: it is the person's film.
    func checkFilm(_ assetID: String) {
        guard model.filmFlashes[assetID] == nil, !model.filmChecks.contains(assetID), model.talk.asset(assetID)?.kind == .video,
              let url = mediaURL(for: assetID) else { return }
        model.filmChecks.insert(assetID)
        Task { [weak self] in
            let finding = await Task.detached(priority: .utility) { await FilmFlashCheck.check(url) }.value
            guard let self else { return }
            model.filmChecks.remove(assetID)
            if let finding { model.filmFlashes[assetID] = finding }
        }
    }

    /// Whether the package has this media file, without reading its bytes (the preflight check counts with it).
    func hasMedia(file: String) -> Bool { media[file] != nil }

    /// A media file's bytes, by its name in the package.
    func mediaData(file: String) -> Data? { media[file]?.regularFileContents }

    func imageData(for assetID: String) -> Data? {
        guard let asset = model.talk.asset(assetID) else { return nil }
        return media[asset.file]?.regularFileContents
    }
}

extension UndoManager {
    /// One step of its own, even when no user event closes a group around it.
    @MainActor
    func separateStep(_ body: () -> Void) {
        let grouped = groupsByEvent
        groupsByEvent = false
        beginUndoGrouping()
        body()
        endUndoGrouping()
        groupsByEvent = grouped
    }
}
