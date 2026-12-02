/// "The agent reaches everything the window does" (SIBLINGS, 2026-11-25): every command in the menus, and every
/// action in the window's own panels, either has an operation or a route an agent can use, or a reason from the
/// accepted list why not. `CoverageTests` fails on a command without one; `knownGaps` may only shrink.
public enum Coverage {
    /// The reasons the series accepts (SIBLINGS "Agenten når allt som fönstret gör"; Drömmer's reviewed 2026-11-25).
    public enum Reason: String, Sendable, CaseIterable {
        /// It reaches the audience or a device (§5): the stage, the phone, the microphone, polls, SMS. The live control
        /// that exists is presentation_command, only with Allow Agent Control on.
        case audienceOrDevice = "audience_or_device"
        /// A view only: nothing changes that the agent works with.
        case viewOnly = "view_only"
        /// Keys never go through the API.
        case keys
        /// A folder or file the person picks in a panel (the sandbox; never a path).
        case personPicksFiles = "person_picks_files"
        /// The editor chat: the agent is itself the assistant.
        case assistant
        /// Opens another app's window on the person's screen; the agent's way is media_read, that app's API, media_add.
        case siblingWindow = "sibling_window"
        /// A paid text question the agent asks itself (translate, suggestions); the result goes in with an operation.
        case paidTextQuestion = "paid_text_question"
        /// Writes the clipboard; GET of the document returns the content instead.
        case clipboard
        /// Installs something (Apple's speech model): the API never installs; GET /api/v1/requirements says what is missing.
        case installs
        /// Consent and safety (SIBLINGS "samtycke och säkerhet", 62e1ddb): a consent only the person gives (text may go
        /// to a service, a price not known in advance is understood; an agent never widens its own access), and
        /// removing paid work that can only be got back by paying again (Remove Unused: unused generated pictures).
        case consent
    }

    public enum Reach: Sendable, Equatable {
        case operation(String)
        case reason(Reason)
    }

    /// Every register command (menus and ⌘K).
    public static let commands: [String: Reach] = [
        "slide.add": .operation("slide_add"),
        "slide.addSubslide": .operation("slide_add"),
        "slide.duplicate": .operation("slide_copy"),
        "slide.delete": .operation("slide_remove"),
        "slide.moveUp": .operation("slide_move"),
        "slide.moveDown": .operation("slide_move"),
        "slide.skip": .operation("slide_update"),
        "slide.saveToLibrary": .operation("library_save"),
        "media.editInGlimmer": .reason(.siblingWindow),
        "media.editInFlimmer": .reason(.siblingWindow),
        "library.show": .operation("library_search"),
        "view.inspector": .reason(.viewOnly),
        "view.overview": .reason(.viewOnly),
        "app.palette": .reason(.viewOnly),
        "help.agentAccess": .reason(.viewOnly),
        "help.agentGuide": .operation("guide"),
        "talk.settings": .operation("talk_set"),
        "file.share": .operation("handout_export"),
        "file.importPresenter2": .reason(.personPicksFiles),
        "present.start": .reason(.audienceOrDevice),
        "present.stop": .reason(.audienceOrDevice),
        "present.phone": .reason(.audienceOrDevice),
        "present.next": .operation("presentation_command"),
        "present.prev": .operation("presentation_command"),
        "present.hold": .operation("presentation_command"),
        "present.blackout": .operation("presentation_command"),
        "present.timer": .operation("presentation_command"),
        "present.film": .operation("presentation_command"),
        "present.listen": .reason(.audienceOrDevice),
    ]

    /// The window's own actions that aren't register commands (inspector, Talk Settings, library, presenter, Settings).
    public static let windowActions: [String: Reach] = [
        "edit.undo": .operation("undo"),
        "edit.redo": .operation("redo"),
        "edit.copyPaste": .reason(.clipboard),
        "inspector.fields": .operation("slide_update"),
        "inspector.chooseMedia": .operation("media_add"),
        "inspector.removeMedia": .operation("slide_update"),
        "inspector.generateImage": .operation("generate_image"),
        "inspector.describeImage": .operation("describe_image"),
        "inspector.translate": .reason(.paidTextQuestion),
        "inspector.transcribeFilm": .operation("captions_transcribe"),
        "inspector.captionTrack": .operation("slide_update"),
        "inspector.captions": .operation("captions_set"),
        "talkSettings.appearance": .operation("appearance_set"),
        "talkSettings.tryTransition": .reason(.viewOnly),
        "share.saveWeb": .operation("handout_export"),
        "share.savePDF": .operation("handout_export"),
        "library.add": .operation("slide_from_library"),
        "library.delete": .operation("library_remove"),
        "library.suggest": .reason(.paidTextQuestion),
        "studio.pasteHere": .reason(.clipboard),
        "studio.dropFiles": .operation("media_add"),
        "presenter.allowAgentControl": .reason(.audienceOrDevice),
        "presenter.clearInsight": .operation("presentation_command"),
        "presenter.confirmSuggestion": .operation("presentation_command"),   // command "confirm"
        "presenter.dismissSuggestion": .operation("presentation_command"),   // command "dismiss"
        "presenter.backToTalk": .operation("presentation_command"),          // command "prev" ends a library slide
        "presenter.voice": .reason(.audienceOrDevice),
        "presenter.poll": .reason(.audienceOrDevice),
        "presenter.sms": .reason(.audienceOrDevice),
        "settings.keys": .reason(.keys),
        "settings.archiveFolder": .reason(.personPicksFiles),
        "settings.downloadSpeech": .reason(.installs),
        "chat": .reason(.assistant),
        "studio.omnibar": .reason(.assistant),        // Return runs a menu command; ⌘Return asks the editor chat
        "studio.chipSlides": .reason(.viewOnly),
        "studio.chipInspector": .reason(.viewOnly),
        "studio.chipChat": .reason(.assistant),
        "studio.chipLibrary": .operation("library_search"),
        "studio.chipPresent": .reason(.audienceOrDevice),
        "studio.chipPalette": .reason(.viewOnly),
        "generated.use": .operation("slide_update"),
        "generated.removeUnused": .reason(.consent),           // paid work, got back only by paying again; free media isn't touched
        "generated.show": .reason(.viewOnly),                 // the Generated Pictures sheet; the assets say "paid"
        "footer.stop": .operation("job_cancel"),              // the window's Stop for its AI step; an agent's jobs stop with DELETE
        "captions.stop": .operation("job_cancel"),
        "chat.applyOffered": .reason(.assistant),             // an answer that came after Stop: the chat's own
        "inspector.version": .operation("translation_set"),   // the slide's language versions
        "inspector.section": .reason(.viewOnly),              // which part of the inspector shows
        "presenter.voiceMode": .reason(.audienceOrDevice),    // manual or assisted: how listening moves the talk
        "presenter.liveAnalysis": .reason(.audienceOrDevice), // what the speaker says goes to a service: voice is the speaker's
        "presenter.typedLine": .reason(.audienceOrDevice),    // a rehearsal line in place of the microphone
        "settings.consent": .reason(.consent),                // text to a service; unknown prices understood
        "splash.showAtLaunch": .reason(.viewOnly),
    ]

    /// What is still missing. May only shrink (CoverageTests): empty since 2026-11-25.
    public static let knownGaps: [String] = []

    /// Names an agent can use that aren't in the register's operations: the guide itself.
    public static let otherRoutes: Set<String> = ["guide"]

    /// What an agent can't do from the window, and why: written into the guide from the same table the test reads.
    static var guideSection: String {
        let why: [Reason: String] = [
            .audienceOrDevice: "It reaches the audience or a device, which stays the speaker's: start or stop presenting, the phone, the microphone and voice, polls, SMS, Allow Agent Control itself. While a talk runs, presentation_command moves it, only with Allow Agent Control on.",
            .viewOnly: "A view only; nothing changes that you work with.",
            .keys: "Keys never go through the API.",
            .personPicksFiles: "A folder or file the person picks in a panel (Drömmer is sandboxed; the API never takes a path).",
            .assistant: "The editor chat: you are the assistant.",
            .siblingWindow: "It opens another app's window on the person's screen. Your way: media_read, that app's own API, then media_add and slide_update.",
            .paidTextQuestion: "A paid text question you can answer yourself; the result goes in with an operation (translation_set, slide_from_library).",
            .clipboard: "It writes the person's clipboard; GET /api/v1/documents/{id} gives you the content instead.",
            .installs: "It installs something (consent and safety: installing or removing models is the person's); GET /api/v1/requirements says what is missing.",
            .consent: "Consent and safety, the person's alone: that text may go to a service, that a price isn't known in advance (you never widen your own access; paid calls ask with allowPaid and allowUnknownPrice instead), and removing paid work that can only be got back by paying again (Remove Unused takes out unused generated pictures, after a question; they are in the talk's assets with \"paid\": true, and you can use one with slide_update).",
        ]
        var byReason: [Reason: [String]] = [:]
        for (item, reach) in commands.merging(windowActions, uniquingKeysWith: { a, _ in a }) {
            if case .reason(let r) = reach { byReason[r, default: []].append(item) }
        }
        var out = "\n## What the window does that you can't, and why\n\n"
        for r in Reason.allCases {
            guard let items = byReason[r]?.sorted(), !items.isEmpty, let line = why[r] else { continue }
            out += "- **\(r.rawValue)** (" + items.map { "`\($0)`" }.joined(separator: ", ") + "): \(line)\n"
        }
        return out
    }
}
