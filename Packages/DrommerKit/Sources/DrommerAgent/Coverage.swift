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
        "presenter.voice": .reason(.audienceOrDevice),
        "presenter.poll": .reason(.audienceOrDevice),
        "presenter.sms": .reason(.audienceOrDevice),
        "settings.keys": .reason(.keys),
        "settings.archiveFolder": .reason(.personPicksFiles),
        "settings.downloadSpeech": .reason(.installs),
        "chat": .reason(.assistant),
    ]

    /// What is still missing. May only shrink (CoverageTests): empty since 2026-11-25.
    public static let knownGaps: [String] = []

    /// Names an agent can use that aren't in the register's operations: the guide itself.
    public static let otherRoutes: Set<String> = ["guide"]
}
