import AppKit
import DrommerAgent
import DrommerAI
import DrommerCore
import Observation

/// One talk's editor chat (PLAN §2.6): the model builds and changes the talk with the register's operations; the
/// whole build is one undo step. A message that can't be sent stays in the field (COMFORT 8); Stop stops only the
/// chat (COMFORT 7); the reply passes the series' checks before it is shown.
@MainActor
@Observable
final class ChatController {
    struct Turn: Identifiable, Equatable {
        enum Role { case user, assistant, app }
        let id = UUID()
        var role: Role
        var text: String
        /// The operations done in this turn, by their undo names.
        var done: [String] = []
        var heldBack = 0
        /// An answer that came after Stop (S3): its edits, offered with Apply, never applied by themselves.
        var offered: [TalkEdit] = []
        var offeredNames: [String] = []
        /// For the conversation's history once the offered edits are applied.
        var message = ""
        var modelReply = ""
    }

    private(set) var turns: [Turn] = []
    var draft = ""
    private(set) var running = false
    private(set) var error: String?
    /// The error is a missing key: the way on is Settings, not Try Again (COMFORT 50).
    private(set) var errorNeedsKey = false
    @ObservationIgnored private var history: [[String: Any]] = []
    @ObservationIgnored private var canceled = CancelFlag()
    /// The request in flight: Stop cancels it, so it stops at once (S3), not only before the next round.
    @ObservationIgnored private var task: Task<Void, Never>?
    weak var document: TalkDocument?

    /// Kept for the next round of the conversation (presenter-2 kept 60 messages per talk).
    static let keptMessages = 60

    final class CancelFlag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool { lock.withLock { value } }
        func set() { lock.withLock { value = true } }
    }

    /// A key saved in Settings since the chat said one was needed: that line is no longer true, so it goes.
    func aiChoiceChanged() {
        guard errorNeedsKey, AIWatch.shared.ready(AIChoice.textProvider) else { return }
        error = nil
        errorNeedsKey = false
    }

    func stop() {
        canceled.set()
        task?.cancel()
    }

    func send() {
        let message = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !running, let doc = document else { return }
        guard let model = AIChoice.toolModel() else { error = AIChoice.noKeyMessage; errorNeedsKey = true; SettingsWindow.show(.services); return }
        var noticeNeeded = true
        #if DEBUG
        if DrommerTestChat.on { noticeNeeded = false }   // nothing leaves the Mac: no notice
        #endif
        guard !noticeNeeded || ChatNotice.accept() else { return }
        error = nil
        errorNeedsKey = false
        running = true
        turns.append(Turn(role: .user, text: message))
        let flag = CancelFlag()
        canceled = flag
        let talk = doc.model.talk
        let selectedAtSend = doc.model.selected
        let language = talk.settings.language
        // Made here and handed over, never shared: the JSON isn't Sendable, nothing else holds it.
        nonisolated(unsafe) let operations = EditorChat.operationTools(Operations.all.map { ($0.name, $0.description, $0.params.json) })
        let readers = ChatReaders.app(library: LibraryController.shared.library, archive: ArchiveAccess.archive)
        nonisolated(unsafe) let history = self.history
        task = Task {
            do throws(AIError) {
                let outcome = try await EditorChat.run(message: message, history: history, talk: talk, language: language, model: model,
                                                       operations: operations, readers: readers, toEdits: Self.toEdits, isCanceled: { flag.isSet })
                finish(outcome, message: message, doc: doc, selectedAtSend: selectedAtSend)
            } catch {
                running = false
                task = nil
                if error.kind == .canceled {
                    turns.append(Turn(role: .app, text: L10n.t("chat.stopped")))
                } else {
                    // Not sent: the message goes back into the field (nothing typed is lost) and out of the list.
                    self.error = error.message
                    Announce.say(error.message)
                    if let i = turns.lastIndex(where: { $0.role == .user }) { turns.remove(at: i) }
                    if draft.isEmpty { draft = message }
                }
            }
        }
        draft = ""
    }

    private func finish(_ o: EditorChat.Outcome, message: String, doc: TalkDocument, selectedAtSend: Set<UUID>) {
        running = false
        task = nil
        let names = o.done.map { L10n.t("op.\($0)") }
        if o.stopped {
            // The answer came after Stop: shown as stopped; its changes wait for Apply (or nothing, if it made none).
            guard !o.edits.isEmpty else { turns.append(Turn(role: .app, text: L10n.t("chat.stopped"))); return }
            turns.append(Turn(role: o.reply.isEmpty ? .app : .assistant, text: o.reply.isEmpty ? L10n.count("chat.didChanges", names.count) : o.reply,
                              heldBack: o.heldBack.count, offered: o.edits, offeredNames: names, message: message, modelReply: o.modelReply))
            Announce.say(L10n.t("chat.stoppedOffered"))
            return
        }
        if !o.edits.isEmpty {
            let before = doc.model.talk
            do { try doc.apply(o.edits, actionName: L10n.t("undo.chatBuild"), separate: true) } catch {
                self.error = L10n.f("status.refused", error.message)
                turns.append(Turn(role: .app, text: L10n.t("chat.nothingChanged")))
                return
            }
            Self.focus(doc, before: before, selectedAtRequest: selectedAtSend)
        }
        // The model's words when they pass the checks; otherwise the app's own line about what was (not) done.
        let text = o.reply.isEmpty ? (o.edits.isEmpty ? L10n.t("chat.nothingChanged") : L10n.count("chat.didChanges", names.count)) : o.reply
        turns.append(Turn(role: o.reply.isEmpty ? .app : .assistant, text: text, done: names, heldBack: o.heldBack.count))
        Announce.say(text)
        history.append(["role": "user", "content": message])
        history.append(["role": "assistant", "content": o.modelReply])
        if history.count > Self.keptMessages { history.removeFirst(history.count - Self.keptMessages) }
    }

    /// Apply on an answer that came after Stop: its changes as one step now, if they still fit the talk.
    func applyOffered(_ id: UUID) {
        guard let i = turns.firstIndex(where: { $0.id == id }), !turns[i].offered.isEmpty, let doc = document else { return }
        let t = turns[i]
        let before = doc.model.talk, selected = doc.model.selected   // Apply is the request: the selection as it is now
        do {
            try doc.apply(t.offered, actionName: L10n.t("undo.chatBuild"), separate: true)
        } catch {
            self.error = L10n.f("status.refused", error.message)
            return
        }
        Self.focus(doc, before: before, selectedAtRequest: selected)
        turns[i].done = t.offeredNames
        turns[i].offered = []
        history.append(["role": "user", "content": t.message])
        history.append(["role": "assistant", "content": t.modelReply])
        if history.count > Self.keptMessages { history.removeFirst(history.count - Self.keptMessages) }
    }

    /// What the chat added, or else changed, is selected and shown on the canvas and in the list (COMFORT 56), unless the
    /// person chose something else while it worked (COMFORT 77).
    private static func focus(_ doc: TalkDocument, before: Talk, selectedAtRequest: Set<UUID>) {
        if let id = ChangeFocus.select(before: before, after: doc.model.talk, selectedAtRequest: selectedAtRequest, selectedNow: doc.model.selected) {
            doc.model.show(id)
        }
    }

    /// The agent API's own conversion: the chat follows exactly the same rules as the window and agents.
    nonisolated static let toEdits: @Sendable (String, [String: Any], Talk) throws -> (edits: [TalkEdit], created: UUID?) = { name, args, talk in
        guard let op = Operations.named(name) else { throw EditError("unknown_op", "\(name) isn't an operation.") }
        do throws(Schema.Failure) { return try Operations.edits(for: op, params: args, talk: talk) } catch { throw EditError("bad_params", error.description) }
    }
}

/// The text notice for the chat says that excerpts from the LinkedIn archive go with it when the archive is chosen
/// (the coordinator's rule, 2026-11-25). Asked once per service; taken back in Settings.
@MainActor
enum ChatNotice {
    /// Text to the chosen service, once per service; the archive's excerpts said too when an archive is chosen.
    static func accept() -> Bool {
        let archiveSaid = ArchiveAccess.archive == nil || UserDefaults.standard.bool(forKey: "ArchiveNoticeAccepted")
        if AIChoice.textAccepted && archiveSaid { return true }
        if AIChoice.textAccepted {   // the service was accepted elsewhere; the archive is new
            TextNotice.set(AIChoice.textProvider.id, false)
        }
        guard AIChoice.acceptText(title: "notice.chatTitle", extra: ArchiveAccess.archive == nil ? nil : L10n.t("notice.archive")) else { return false }
        if ArchiveAccess.archive != nil { UserDefaults.standard.set(true, forKey: "ArchiveNoticeAccepted") }
        return true
    }
}

/// The LinkedIn archive's folder, chosen in Settings and kept as a security-scoped bookmark (never a fixed path).
@MainActor
enum ArchiveAccess {
    static let key = "LinkedInArchiveBookmark"

    static var folder: URL? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        _ = url.startAccessingSecurityScopedResource()
        return url
    }

    static var archive: LinkedInArchive? { folder.map(LinkedInArchive.init(folder:)).flatMap { $0.available ? $0 : nil } }

    static func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = L10n.t("archive.choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard LinkedInArchive(folder: url).available else {
            let a = NSAlert()
            a.messageText = L10n.t("archive.notThere")
            a.addButton(withTitle: L10n.t("common.ok"))
            a.runModal()
            return
        }
        if let data = try? url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(data, forKey: key)
            UserDefaults.standard.set(false, forKey: "ArchiveNoticeAccepted")
        }
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.set(false, forKey: "ArchiveNoticeAccepted")
    }
}

extension ChatReaders {
    /// The chat's read tools: the slide library and, when chosen, the speaker's own LinkedIn posts.
    static func app(library: Library, archive: LinkedInArchive?) -> ChatReaders {
        func tool(_ name: String, _ description: String, _ props: [String: Any], _ required: [String]) -> [String: Any] {
            ["type": "function", "function": ["name": name, "description": description,
                                              "parameters": ["type": "object", "properties": props, "required": required, "additionalProperties": false]]]
        }
        var tools = [tool("library_search", "Search the speaker's reusable slides (forgives typos). Empty q lists them.", ["q": ["type": "string"]], []),
                     tool("library_read", "Read a library slide with its subslides.", ["id": ["type": "string"]], ["id"])]
        if archive != nil {
            tools += [tool("linkedin_search", "Search the speaker's own LinkedIn posts and articles.", ["q": ["type": "string"]], []),
                      tool("linkedin_read", "Read one of the speaker's own posts or articles.", ["id": ["type": "string"]], ["id"])]
        }
        return ChatReaders(tools: tools) { name, args in
            func json(_ o: Any) -> String { String(decoding: (try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])) ?? Data(), as: UTF8.self) }
            switch name {
            case "library_search":
                return json(["slides": library.search(args["q"] as? String ?? "").prefix(20).map { ["id": $0.id.uuidString, "title": $0.title, "subslides": $0.subslideCount] }])
            case "library_read":
                guard let id = (args["id"] as? String).flatMap(UUID.init(uuidString:)), let s = library.slide(id) else { return json(["error": "No such library slide."]) }
                return json(["title": s.title, "accent": s.slide.content.accent, "notes": s.slide.content.notes, "summary": s.slide.content.summary,
                             "subslides": s.slide.subslides.map(\.content.title)])
            case "linkedin_search":
                guard let archive, let hits = try? archive.search(args["q"] as? String ?? "") else { return json(["error": "The archive couldn't be read."]) }
                return json(["posts": hits.map { ["id": $0.id, "kind": $0.kind.rawValue, "title": $0.title, "date": $0.date, "snippet": $0.snippet] }])
            case "linkedin_read":
                guard let archive, let id = args["id"] as? String, let p = try? archive.post(id) else { return json(["error": "No such post among the speaker's own."]) }
                return json(["title": p.title, "body": String(p.body.prefix(8_000)), "url": p.url, "date": p.date, "media": p.media.count])
            default:
                return json(["error": "Unknown tool."])
            }
        }
    }
}
