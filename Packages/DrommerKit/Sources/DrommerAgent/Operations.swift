import DrommerCore
import Foundation

/// One thing Drömmer can do. The register below is the only list: `GET /api/v1/operations`, the guide, the menus,
/// ⌘K, App Intents and (later) the editor chat's tools are all made from it (PLAN §2.8).
public struct Operation: Sendable {
    public enum Tier: String, Sendable { case core, advanced }

    public var name: String
    /// English, for agents (never translated, SIBLINGS "Språk").
    public var title: String
    public var description: String
    public var params: Schema
    public var paid = false
    public var undoable = true
    public var startsJob = false
    public var tier: Tier = .core
    /// Operations that aren't steps have an endpoint of their own.
    public var call: (method: String, path: String)?

    /// The window's words come from the string catalog under this key, in both languages.
    public var titleKey: String { "op.\(name)" }
}

/// A command in the menus and ⌘K. Each one either runs an operation or is a window action; all come from here.
public struct Command: Sendable, Equatable {
    public enum Modifier: String, Sendable { case command, shift, option, control }

    public var id: String
    /// The menu it lives in.
    public var menu: String
    /// The operation it runs, when it runs one.
    public var operation: String?
    public var key: String?
    public var modifiers: [Modifier]

    public var titleKey: String { "cmd.\(id)" }
}

public enum Operations {
    // MARK: Shared schemas

    static let id = Schema.string("The slide's or subslide's id (from GET /api/v1/documents/{id}).", max: 36, min: 36)
    static let languages = TalkSettings.languages
    static let url = Schema.string("An http or https address.", max: 2_000, min: 1, format: "uri")

    static let mediaSchema = Schema.object(
        "What the slide shows. null removes it.",
        [.init("kind", .string("image, video, web (an embedded page), link (a page opened apart), terminal (the green intro text) or poll (a multiple-choice question for the audience).", max: 16, oneOf: Media.Kind.allCases.map(\.rawValue)))],
        required: ["kind"], nullable: true,
        byType: .init(key: "kind", cases: [
            ("image", [.init("asset", .string("The id of an image asset (POST …/media gives it).", max: 64, min: 1))], ["asset"]),
            ("video", [.init("asset", .string("The id of a video asset.", max: 64, min: 1)),
                       .init("autoplay", .bool("Start when the slide is shown (default true); otherwise the first Next starts it.")),
                       .init("startLabel", .string("Text on the film's start button.", max: 80))], ["asset"]),
            ("web", [.init("url", url)], ["url"]),
            ("link", [.init("url", url)], ["url"]),
            ("terminal", [.init("prompt", .string("The text typed out in green.", max: Limits.longText)),
                          .init("showThinking", .bool("Show Thinking… after the text (default true).")),
                          .init("autoAdvance", .bool("Go on by itself when done (default true)."))], ["prompt"]),
            ("poll", [.init("question", .string("At most 180 characters.", max: Media.pollQuestionLimit, min: 1)),
                      .init("options", .array(description: "2–6 different options of at most 80 characters.",
                                              items: .string(nil, max: Media.pollOptionLimit, min: 1),
                                              minItems: Media.pollOptions.lowerBound, maxItems: Media.pollOptions.upperBound))], ["question", "options"]),
        ]))

    static let slideFields = Schema.object("Fields of a slide; leave a field out to keep it.", [
        .init("title", .string("Title, shown on the stage when showTitle is true.", max: Limits.shortText)),
        .init("accent", .string("The title's second line, in the accent.", max: Limits.shortText)),
        .init("showTitle", .bool("Show the title on the stage.")),
        .init("enabled", .bool("false skips the slide (and its subslides) when presenting.")),
        .init("media", mediaSchema),
        .init("qr", .object("A QR code on the stage. null removes it.", [
            .init("url", url),
            .init("position", .string("Corner (default bottom-right).", max: 16, oneOf: QRPosition.allCases.map(\.rawValue))),
        ], required: ["url"], nullable: true)),
        .init("fullscreenMedia", .bool("The image or film fills the stage.")),
        .init("backgroundFilm", .string("A video asset played silently behind the slide. null removes it.", max: 64, nullable: true)),
        .init("videoBackdrop", .bool("Also show a film enlarged and blurred behind itself.")),
        .init("nextWhenFilmEnds", .bool("A film slide moves on to the next step by itself when its film ends (an intro film).")),
        .init("transition", .string("This slide's entrance; null follows the talk.", max: 16, oneOf: TransitionStyle.allCases.map(\.rawValue), nullable: true)),
        .init("captionTrack", .string("A film slide's captions: \"original\" or a translation's language code; null shows none. The film must have captions (made in the app).", max: 16, nullable: true)),
        .init("notes", .strings("Speaker notes, private.", maxItems: Limits.notes, itemMax: Limits.noteLength)),
        .init("sourceText", .string("Source material, private.", max: Limits.longText)),
        .init("sourceURL", .string("Where the material came from, private.", max: 2_000)),
        .init("mediaDescription", .string("What the image or film shows, private (helps AI later).", max: Limits.longText)),
        .init("summary", .string("A short summary, private.", max: Limits.longText)),
        .init("points", .strings("Key points, private.", maxItems: Limits.listItems, itemMax: Limits.shortText)),
        .init("question", .string("A question to ask the audience, private.", max: Limits.shortText)),
        .init("cue", .string("A phrase that leads into this slide, private.", max: Limits.shortText)),
        .init("keywords", .strings("Words that belong to this slide, private.", maxItems: Limits.listItems, itemMax: 80)),
    ])

    static let translationFields = Schema.object("Another language's version; leave a field out to show the base version. null removes the language.", [
        .init("title", .string(nil, max: Limits.shortText)),
        .init("accent", .string(nil, max: Limits.shortText)),
        .init("notes", .strings(nil, maxItems: Limits.notes, itemMax: Limits.noteLength)),
        .init("sourceText", .string(nil, max: Limits.longText)),
        .init("mediaDescription", .string(nil, max: Limits.longText)),
        .init("summary", .string(nil, max: Limits.longText)),
        .init("points", .strings(nil, maxItems: Limits.listItems, itemMax: Limits.shortText)),
        .init("question", .string(nil, max: Limits.shortText)),
        .init("cue", .string(nil, max: Limits.shortText)),
    ], nullable: true)

    static let placement: [Schema.Property] = [
        .init("after", .string("Put it after this sibling.", max: 36, min: 36)),
        .init("before", .string("Put it before this sibling (not with after). Neither: at the end.", max: 36, min: 36)),
    ]

    // MARK: The register

    /// Step operations: valid in `POST /api/v1/documents/{id}/steps`.
    public static let all: [Operation] = [
        Operation(name: "talk_set", title: "Set talk details",
                  description: "Change the talk's details: title, subtitle, speaker, planned duration in minutes, audience, brief, customer context (private), and its languages.",
                  params: .object(nil, [
                      .init("title", .string(nil, max: Limits.shortText)),
                      .init("subtitle", .string(nil, max: Limits.shortText)),
                      .init("speaker", .string(nil, max: Limits.shortText)),
                      .init("duration", .integer("Minutes.", min: 1, max: 600)),
                      .init("audience", .string(nil, max: Limits.longText)),
                      .init("brief", .string(nil, max: Limits.longText)),
                      .init("context", .string("Private customer context.", max: Limits.longText)),
                      .init("language", .string("The language the stage shows.", max: 2, oneOf: languages)),
                      .init("spokenLanguage", .string("What the speaker speaks.", max: 2, oneOf: languages)),
                      .init("insightLanguage", .string("The language of live insights.", max: 2, oneOf: languages)),
                      .init("transcriptionPrompt", .string("Names and terms that help transcription.", max: Limits.shortText)),
                  ])),
        Operation(name: "appearance_set", title: "Set background and transition",
                  description: "Change the talk's background (style, colour strength 0–100, moving or frozen) and its default transition.",
                  params: .object(nil, [
                      .init("background", .string(nil, max: 16, oneOf: BackgroundStyle.allCases.map(\.rawValue))),
                      .init("intensity", .integer("Colour strength.", min: 0, max: 100)),
                      .init("moving", .bool("false freezes the background.")),
                      .init("transition", .string(nil, max: 16, oneOf: TransitionStyle.allCases.map(\.rawValue))),
                  ]), tier: .advanced),
        Operation(name: "slide_add", title: "Add slide",
                  description: "Add a slide, or a subslide when parent is a main slide's id. Returns its id. Pass id (a UUID you make) to refer to it in later steps of the same request.",
                  params: .object(nil, [
                      .init("id", .string("Optional UUID for the new slide.", max: 36, min: 36)),
                      .init("parent", .string("A main slide's id: the new slide becomes its subslide.", max: 36, min: 36)),
                  ] + placement + [.init("fields", slideFields)])),
        Operation(name: "captions_set", title: "Set film captions",
                  description: "Set a film's captions (an asset of kind video): its original track in `language`, or with `translation` a translated track beside an existing original. Times in milliseconds from the film's start, sorted, not overlapping. An empty `cues` without `translation` removes the film's captions. A film slide shows them when its captionTrack is \"original\" or the translation's language.",
                  params: .object(nil, [
                      .init("asset", .string("The film's asset id.", max: 64, min: 1)),
                      .init("language", .string("The spoken language of the film, e.g. sv or en.", max: 16, min: 2)),
                      .init("translation", .string("Set this translated track instead of the original.", max: 16, min: 2)),
                      .init("cues", .array(description: "The captions.", items: .object(nil, [
                          .init("start", .integer("Milliseconds.", min: 0, max: 86_400_000)),
                          .init("end", .integer("Milliseconds.", min: 0, max: 86_400_000)),
                          .init("text", .string(nil, max: 300, min: 1)),
                      ], required: ["start", "end", "text"]), minItems: 0, maxItems: 5_000)),
                  ], required: ["asset", "cues"])),
        Operation(name: "slide_update", title: "Change slide",
                  description: "Change fields of a slide or subslide. Fields left out stay as they are.",
                  params: .object(nil, [.init("id", id), .init("fields", slideFields)], required: ["id", "fields"])),
        Operation(name: "slide_remove", title: "Delete slide",
                  description: "Delete a slide (with its subslides) or a subslide.",
                  params: .object(nil, [.init("id", id)], required: ["id"])),
        Operation(name: "slide_move", title: "Move slide",
                  description: "Move a slide or subslide. parent: a main slide's id makes it a subslide there, null makes it a main slide, left out keeps its level. A main slide with subslides can't become a subslide.",
                  params: .object(nil, [.init("id", id),
                                        .init("parent", .string("See the description.", max: 36, min: 36, nullable: true))] + placement,
                                  required: ["id"])),
        Operation(name: "slide_copy", title: "Duplicate slide",
                  description: "Copy a slide (with its subslides) or a subslide, right after it unless placed. Returns the copy's id.",
                  params: .object(nil, [.init("id", id)] + placement, required: ["id"])),
        Operation(name: "translation_set", title: "Set translation",
                  description: "Set or remove (fields: null) a slide's version in another language.",
                  params: .object(nil, [.init("id", id),
                                        .init("language", .string(nil, max: 2, oneOf: languages)),
                                        .init("fields", translationFields)], required: ["id", "language", "fields"]),
                  tier: .advanced),
    ]

    /// Calls with an endpoint of their own (not valid in steps).
    public static let endpoints: [Operation] = [
        Operation(name: "document_create", title: "New talk",
                  description: "Open a new, empty talk in a window. Answers 201 with its id.",
                  params: .object(nil, [.init("name", .string("The window's name.", max: Limits.shortText))]),
                  undoable: false, call: ("POST", "/api/v1/documents")),
        Operation(name: "media_add", title: "Add media",
                  description: "Add an image or film to a talk: the raw bytes as the body. Answers 201 with the asset; use its id in a slide's media.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("name", .string("The file's name, for people.", max: Limits.shortText), in: "query")],
                                  required: ["id"]),
                  call: ("POST", "/api/v1/documents/{id}/media")),
        Operation(name: "media_read", title: "Read media",
                  description: "A picture's or film's bytes from a talk, by asset id, with its media type. This is also how an agent edits a slide's picture in Glimmer or film in Flimmer: read it, edit it through that app's own API, add the result with media_add and point the slide at it with slide_update.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("asset", .string("The asset's id (from the talk's assets).", max: 64), in: "path")],
                                  required: ["id", "asset"]),
                  undoable: false, call: ("GET", "/api/v1/documents/{id}/media/{asset}")),
        Operation(name: "presentation_read", title: "Read the presentation",
                  description: "Whether a talk is being presented, and where: step, count, hold, black stage, timer, the current and next titles, and whether the presenter allows agent control.",
                  params: .object(nil, []), undoable: false, call: ("GET", "/api/v1/presentation")),
        Operation(name: "presentation_command", title: "Control the presentation",
                  description: "Move or change the live presentation: next, prev, goto (with step), hold, blackout, timer, video (play or pause the film), clear_insight, confirm (take the next step that listening suggested, as the presenter's Confirm does) and dismiss (turn the suggestion down). Only while a talk is being presented and the presenter has Allow Agent Control on (otherwise 409 with reason not_presenting or agent_control_off). An agent can never start presenting, open the stage or start the microphone. Pass id (any unique string) so a retried command moves only once.",
                  params: .object(nil, [
                      .init("command", .string(nil, max: 16, oneOf: ["next", "prev", "goto", "hold", "blackout", "timer", "video", "clear_insight", "confirm", "dismiss"])),
                      .init("step", .integer("For goto: the step's index, 0 first.", min: 0, max: 100_000)),
                      .init("id", .string("A unique id for this command.", max: 100, min: 8)),
                  ], required: ["command"]),
                  undoable: false, call: ("POST", "/api/v1/presentation/commands")),
        Operation(name: "library_search", title: "Search the slide library",
                  description: "Find reusable slides in the user's library; forgives typos and accents, and looks in titles, notes and sources. An empty q lists them, newest first.",
                  params: .object(nil, [.init("q", .string("Words to look for.", max: Limits.shortText), in: "query")]),
                  undoable: false, call: ("GET", "/api/v1/library")),
        Operation(name: "library_read", title: "Read a library slide",
                  description: "A library slide with its subslides, content and media list.",
                  params: .object(nil, [.init("id", .string("The library slide's id.", max: 36, min: 36), in: "path")], required: ["id"]),
                  undoable: false, call: ("GET", "/api/v1/library/{id}")),
        Operation(name: "library_save", title: "Save slide to library",
                  description: "Save a copy of a talk's slide (with its subslides unless subslides is false) or subslide in the library, with the media it uses. The talk is unchanged.",
                  params: .object(nil, [.init("document", .string("The talk's document id.", max: 64)),
                                        .init("slide", .string("The slide's id in that talk.", max: 36, min: 36)),
                                        .init("subslides", .bool("Bring a main slide's subslides (default true)."))], required: ["document", "slide"]),
                  undoable: false, call: ("POST", "/api/v1/library")),
        Operation(name: "library_remove", title: "Remove slide from library",
                  description: "Take a slide out of the slide library (the talks that used it keep their own copies). Its media is kept until Drömmer quits, so library_restore can put it back until then; after that it is gone.",
                  params: .object(nil, [.init("id", .string("The library slide's id.", max: 36, min: 36), in: "path")], required: ["id"]),
                  undoable: false, call: ("DELETE", "/api/v1/library/{id}")),
        Operation(name: "library_restore", title: "Put slide back in library",
                  description: "Put back a slide that was taken out of the library since Drömmer started.",
                  params: .object(nil, [.init("id", .string("The library slide's id.", max: 36, min: 36), in: "path")], required: ["id"]),
                  undoable: false, call: ("POST", "/api/v1/library/{id}/restore")),
        Operation(name: "slide_from_library", title: "Add slide from library",
                  description: "Place a library slide in a talk as the talk's own copy (new ids, its media copied in, a link to where it came from); changing it never changes the library or another talk. One undo step. Returns the new slide's id.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("library", .string("The library slide's id.", max: 36, min: 36))] + placement,
                                  required: ["id", "library"]),
                  call: ("POST", "/api/v1/documents/{id}/library-slides")),
        Operation(name: "handout_export", title: "Make the audience handout",
                  description: "What the audience saw: images, a still of each film, visible titles, terminal text, polls, QR codes and links. Never speaker notes, the brief, customer context, sources or media descriptions; the summary and points only with includeSummary. format html (default) answers with one self-contained web page; format pdf (16:9, one slide per page, free) starts a job: 202 {job}, follow GET /api/v1/jobs/{id}, then fetch the file once from GET /api/v1/jobs/{id}/result.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("format", .string("html (default) or pdf.", max: 4, oneOf: ["html", "pdf"])),
                                        .init("language", .string("The language version (default: the talk's).", max: 2, oneOf: languages)),
                                        .init("includeSummary", .bool("Include each slide's summary and points (private preparation; default false)."))],
                                  required: ["id"]),
                  undoable: false, call: ("POST", "/api/v1/documents/{id}/handout")),
        Operation(name: "captions_transcribe", title: "Transcribe a film's captions",
                  description: "Jämmer, on this Mac, listens to a slide's film once and returns its captions: a job (202 {job}); the finished job's result is {captions: {language, engine, cues: [{start, end, text}]}} with times in ms, ready for captions_set. Nothing in the talk changes until you call captions_set. The window shows the job with Stop. Free and local. Needs Jämmer running with sibling transcription on: its refusals come back as the job's error with Jämmer's own code (busy, sibling_transcription_off, model_missing with requirement, unavailable when Jämmer isn't running).",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("slide", .string("The slide or subslide whose film to transcribe.", max: 36, min: 36)),
                                        .init("language", .string("What is spoken (default: the talk's spoken language).", max: 2, oneOf: languages)),
                                        .init("engine", .string("auto (default), whisper or pianissimo.", max: 16, oneOf: ["auto", "whisper", "pianissimo"]))],
                                  required: ["id", "slide"]),
                  undoable: false, startsJob: true, call: ("POST", "/api/v1/documents/{id}/captions-transcription")),
        Operation(name: "generate_image", title: "Generate an image",
                  description: "PAID. Makes an image from a prompt (optionally from the slide's current picture) on the image service and model the person chose in Settings (OpenRouter, OpenAI, Google Gemini, fal or Hedra), with their own key, and puts it on the slide as one undo step; what was paid for is kept in the talk's media (paid: true) even when the step is undone. A job (202 {job}); the result is {asset, slide}. Refused before anything is sent: 402 paid_not_allowed without allowPaid true or without a saved key; 422 reason unknown_price without allowUnknownPrice true (the price is never known in advance). Stopping the job after the request left may still be charged (mayHaveBeenCharged).",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("slide", .string("The slide or subslide to put the image on.", max: 36, min: 36)),
                                        .init("prompt", .string("What to make. Sent to the image service.", max: Limits.longText, min: 1)),
                                        .init("fromCurrent", .bool("Start from the slide's current picture (it is sent too). Default false.")),
                                        .init("allowPaid", .bool("Must be true: this costs money on the person's own key for their image service.")),
                                        .init("allowUnknownPrice", .bool("Must be true: Drömmer doesn't know the price in advance. Ask the person before you send it."))],
                                  required: ["id", "slide", "prompt"]),
                  paid: true, undoable: true, startsJob: true, call: ("POST", "/api/v1/documents/{id}/image-generation")),
        Operation(name: "describe_image", title: "Describe an image",
                  description: "PAID. Sends the slide's picture to a model that sees pictures on the person's chosen text service (Settings › AI Services; GET /api/v1/status says which), on their own key, and writes what it shows as the slide's media description (private; for the speaker and screen readers, never on the stage), one undo step; the text is also kept on the picture (aiDescription) whatever undo does. A job (202 {job}); the result is {description}. Refused like generate_image: 402 paid_not_allowed, 422 unknown_price; 422 cant_describe when that service has no model that sees pictures. Stopping after the request left may still be charged.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path"),
                                        .init("slide", .string("The slide or subslide whose picture to describe.", max: 36, min: 36)),
                                        .init("allowPaid", .bool("Must be true: this costs money on the person's own key for their text service.")),
                                        .init("allowUnknownPrice", .bool("Must be true: Drömmer doesn't know the price in advance. Ask the person before you send it."))],
                                  required: ["id", "slide"]),
                  paid: true, undoable: true, startsJob: true, call: ("POST", "/api/v1/documents/{id}/image-description")),
        Operation(name: "job_read", title: "Follow a job",
                  description: "A job's status (queued, running, done, failed, canceled) and progress (0…1). A JSON result comes with the first read that says done, and is then gone (result.gone, why fetched); a file result names its URL. An unread result expires 10 minutes after the job ends. A canceled paid job says mayHaveBeenCharged.",
                  params: .object(nil, [.init("id", .string("The job's id.", max: 64), in: "path")], required: ["id"]),
                  undoable: false, call: ("GET", "/api/v1/jobs/{id}")),
        Operation(name: "job_result", title: "Fetch a job's file",
                  description: "The file a finished job made (a PDF), once; then it is gone.",
                  params: .object(nil, [.init("id", .string("The job's id.", max: 64), in: "path")], required: ["id"]),
                  undoable: false, call: ("GET", "/api/v1/jobs/{id}/result")),
        Operation(name: "job_cancel", title: "Stop a job",
                  description: "Stop a running job. What it was making is not used. 409 when it had already ended.",
                  params: .object(nil, [.init("id", .string("The job's id.", max: 64), in: "path")], required: ["id"]),
                  undoable: false, call: ("DELETE", "/api/v1/jobs/{id}")),
        Operation(name: "undo", title: "Undo",
                  description: "Undo the last change in a talk (a whole steps request is one).",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path")], required: ["id"]),
                  undoable: false, call: ("POST", "/api/v1/documents/{id}/undo")),
        Operation(name: "redo", title: "Redo",
                  description: "Redo the change undo took back last in a talk.",
                  params: .object(nil, [.init("id", .string("The document's id.", max: 64), in: "path")], required: ["id"]),
                  undoable: false, call: ("POST", "/api/v1/documents/{id}/redo")),
    ]

    public static func named(_ name: String) -> Operation? { all.first { $0.name == name } }

    /// The menus' commands. Shortcuts follow Keynote where it has one and never take a system shortcut (COMFORT 14).
    public static let commands: [Command] = [
        Command(id: "slide.add", menu: "slide", operation: "slide_add", key: "n", modifiers: [.command, .shift]),
        Command(id: "slide.addSubslide", menu: "slide", operation: "slide_add", key: "n", modifiers: [.command, .option, .shift]),
        Command(id: "slide.duplicate", menu: "slide", operation: "slide_copy", key: "d", modifiers: [.command]),
        Command(id: "slide.delete", menu: "slide", operation: "slide_remove", key: "\u{8}", modifiers: [.command]),
        Command(id: "slide.moveUp", menu: "slide", operation: "slide_move", key: "\u{F700}", modifiers: [.command, .option]),
        Command(id: "slide.moveDown", menu: "slide", operation: "slide_move", key: "\u{F701}", modifiers: [.command, .option]),
        Command(id: "slide.skip", menu: "slide", operation: "slide_update", key: "h", modifiers: [.command, .shift]),
        Command(id: "slide.saveToLibrary", menu: "slide", operation: "library_save", key: nil, modifiers: []),
        // The person's own choice to open a sibling with the slide's picture or film (SIBLINGS §6); never from the API.
        Command(id: "media.editInGlimmer", menu: "slide", operation: nil, key: nil, modifiers: []),
        Command(id: "media.editInFlimmer", menu: "slide", operation: nil, key: nil, modifiers: []),
        Command(id: "library.show", menu: "window", operation: nil, key: "l", modifiers: [.command, .shift]),
        // Keynote's Show Inspector is ⌥⌘I. A view, never an undo step (COMFORT 11).
        Command(id: "view.inspector", menu: "view", operation: nil, key: "i", modifiers: [.command, .option]),
        // The main slides large, to see and order the story (presenter-2's slide sorter, 2026-12-02); a view, its moves
        // are slide_move.
        Command(id: "view.overview", menu: "view", operation: nil, key: nil, modifiers: []),
        // Every command in the menus, found by typing (COMFORT 5).
        Command(id: "app.palette", menu: "view", operation: nil, key: "k", modifiers: [.command]),
        // The line to give an AI agent (the splash), and the guide it fetches (GET /drommer).
        Command(id: "help.agentAccess", menu: "help", operation: nil, key: nil, modifiers: []),
        Command(id: "help.agentGuide", menu: "help", operation: nil, key: nil, modifiers: []),
        Command(id: "talk.settings", menu: "file", operation: "talk_set", key: nil, modifiers: []),
        Command(id: "file.share", menu: "file", operation: "handout_export", key: nil, modifiers: []),
        Command(id: "file.importPresenter2", menu: "file", operation: nil, key: nil, modifiers: []),
        // Keynote's Play Slideshow is ⌥⌘P.
        Command(id: "present.start", menu: "play", operation: nil, key: "p", modifiers: [.command, .option]),
        Command(id: "present.stop", menu: "play", operation: nil, key: ".", modifiers: [.command]),
        // The phone as a remote over the person's own relay; never from the API.
        Command(id: "present.phone", menu: "play", operation: nil, key: nil, modifiers: []),
        // The presenter's keys, also in the menu bar (COMFORT 36). The keys themselves (→ ← H B T K 1) work in the
        // presenter and stage windows; the menu shows no single-letter shortcut, which would take letters from fields.
        Command(id: "present.next", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.prev", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.hold", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.blackout", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.timer", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.film", menu: "play", operation: "presentation_command", key: nil, modifiers: []),
        Command(id: "present.listen", menu: "play", operation: nil, key: nil, modifiers: []),
    ]

    /// Shortcuts macOS or every Mac app reserves (COMFORT 14): a command may never take one.
    public static let reservedShortcuts: Set<String> = [
        "cmd+q", "cmd+w", "cmd+h", "cmd+m", "cmd+option+h", "cmd+option+m", "cmd+control+f", "cmd+comma", "cmd+n", "cmd+o",
        "cmd+s", "cmd+shift+s", "cmd+p", "cmd+z", "cmd+shift+z", "cmd+x", "cmd+c", "cmd+v", "cmd+a", "cmd+f", "cmd+g",
        "cmd+shift+g", "cmd+e", "cmd+j", "cmd+t", "cmd+shift+slash", "cmd+space", "cmd+tab", "cmd+grave", "cmd+option+esc",
        "cmd+shift+3", "cmd+shift+4", "cmd+shift+5", "cmd+control+q",
        // Find Next/Previous, Use Selection for Find, Jump to Selection (above), and the Dock's Show/Hide (Flimmer K2a).
        "cmd+option+d",
    ]

    /// Keys a view takes by itself (the list, a field, the presenter): never a menu's key equivalent without ⌘, ⌥ or ⌃,
    /// or the menu would take them from the view (Flimmer K2a).
    public static let viewKeys: Set<String> = [" ", "\u{8}", "\u{7F}", "\u{F700}", "\u{F701}", "\u{F702}", "\u{F703}", "\r", "\t", "\u{1B}"]

    public static func shortcutName(_ c: Command) -> String? {
        guard let key = c.key else { return nil }
        let names: [String: String] = ["\u{8}": "delete", "\u{F700}": "up", "\u{F701}": "down", ",": "comma", "/": "slash", "`": "grave", ".": "period"]
        let mods = [Command.Modifier.command, .control, .option, .shift].filter(c.modifiers.contains).map { $0 == .command ? "cmd" : $0.rawValue }
        return (mods + [names[key] ?? key]).joined(separator: "+")
    }

    // MARK: From parameters to edits

    /// The edits one step makes against `talk` (the talk as earlier steps of the same request left it), and the
    /// id it created. Parameters are checked against the schema first, so what follows only reads known names.
    public static func edits(for op: Operation, params: [String: Any], talk: Talk) throws(Schema.Failure) -> (edits: [TalkEdit], created: UUID?) {
        try op.params.check(params, topLevel: true)
        let p = Params(params)
        switch op.name {
        case "talk_set":
            var s = SettingsPatch()
            s.title = p.string("title"); s.subtitle = p.string("subtitle"); s.speaker = p.string("speaker")
            s.duration = p.int("duration"); s.audience = p.string("audience"); s.brief = p.string("brief")
            s.context = p.string("context"); s.language = p.string("language"); s.spokenLanguage = p.string("spokenLanguage")
            s.insightLanguage = p.string("insightLanguage"); s.transcriptionPrompt = p.string("transcriptionPrompt")
            guard s != SettingsPatch() else { throw Schema.Failure(path: "", message: "Give at least one field to change.") }
            return ([.setSettings(s)], nil)
        case "appearance_set":
            var a = AppearancePatch()
            a.background = p.string("background").flatMap(BackgroundStyle.init(rawValue:))
            a.intensity = p.int("intensity"); a.moving = p.bool("moving")
            a.transition = p.string("transition").flatMap(TransitionStyle.init(rawValue:))
            guard a != AppearancePatch() else { throw Schema.Failure(path: "", message: "Give at least one field to change.") }
            return ([.setAppearance(a)], nil)
        case "slide_add":
            let newID = try p.uuid("id") ?? UUID()
            let patch = try slidePatch(p.object("fields") ?? [:], path: "fields")
            return ([.addSlide(id: newID, parent: try p.uuid("parent"), placement: try placement(p), patch: patch)], newID)
        case "captions_set":
            let asset = p.string("asset") ?? ""
            guard let film = talk.asset(asset) else { throw Schema.Failure(path: "asset", message: "no asset with this id") }
            guard film.kind == .video else { throw Schema.Failure(path: "asset", message: "captions belong to films; this is an image") }
            var cues: [Cue] = []
            for (i, c) in ((p.d["cues"] as? [[String: Any]]) ?? []).enumerated() {
                let q = Params(c)
                let start = Double(q.int("start") ?? 0) / 1000, end = Double(q.int("end") ?? 0) / 1000
                guard end > start else { throw Schema.Failure(path: "cues[\(i)].end", message: "must be after start") }
                if let last = cues.last, start < last.end { throw Schema.Failure(path: "cues[\(i)].start", message: "overlaps the cue before it; cues are sorted and don't overlap") }
                cues.append(Cue(start: start, end: end, text: q.string("text") ?? ""))
            }
            if let lang = p.string("translation") {
                guard var set = film.captions else { throw Schema.Failure(path: "translation", message: "the film has no original captions yet") }
                set.translations[lang] = cues.isEmpty ? nil : cues
                return ([.setCaptions(asset: asset, captions: set)], nil)
            }
            if cues.isEmpty { return ([.setCaptions(asset: asset, captions: nil)], nil) }
            guard let lang = p.string("language") else { throw Schema.Failure(path: "language", message: "is required for the original track") }
            return ([.setCaptions(asset: asset, captions: CaptionSet(language: lang, engine: "agent", cues: cues, translations: film.captions?.translations ?? [:]))], nil)
        case "slide_update":
            guard let id = try p.uuid("id") else { throw Schema.Failure(path: "id", message: "is required") }
            return ([.updateSlide(id: id, patch: try slidePatch(p.object("fields") ?? [:], path: "fields"))], nil)
        case "slide_remove":
            guard let id = try p.uuid("id") else { throw Schema.Failure(path: "id", message: "is required") }
            return ([.removeSlide(id: id)], nil)
        case "slide_move":
            guard let id = try p.uuid("id") else { throw Schema.Failure(path: "id", message: "is required") }
            let parent: UUID?
            if p.has("parent") {
                parent = p.isNull("parent") ? nil : try p.uuid("parent")
            } else {
                // Left out: the level it is at now.
                switch talk.locate(id) {
                case .subslide(let i, _): parent = talk.slides[i].id
                default: parent = nil
                }
            }
            return ([.moveSlide(id: id, parent: parent, placement: try placement(p))], nil)
        case "slide_copy":
            guard let id = try p.uuid("id") else { throw Schema.Failure(path: "id", message: "is required") }
            let newID = UUID()
            let place: Placement? = p.has("after") || p.has("before") ? try placement(p) : nil
            return ([.copySlide(id: id, newID: newID, placement: place)], newID)
        case "translation_set":
            guard let id = try p.uuid("id"), let language = p.string("language") else { throw Schema.Failure(path: "id", message: "is required") }
            if p.isNull("fields") { return ([.setTranslation(id: id, language: language, translation: nil)], nil) }
            let f = Params(p.object("fields") ?? [:])
            let t = SlideTranslation(title: f.string("title"), accent: f.string("accent"), notes: f.strings("notes"),
                                     sourceText: f.string("sourceText"), mediaDescription: f.string("mediaDescription"),
                                     summary: f.string("summary"), points: f.strings("points"), question: f.string("question"), cue: f.string("cue"))
            return ([.setTranslation(id: id, language: language, translation: t)], nil)
        default:
            throw Schema.Failure(path: "", message: "\(op.name) isn't a step.")
        }
    }

    static func placement(_ p: Params) throws(Schema.Failure) -> Placement {
        if p.has("after"), p.has("before") { throw Schema.Failure(path: "before", message: "give after or before, not both") }
        if let a = try p.uuid("after") { return .after(a) }
        if let b = try p.uuid("before") { return .before(b) }
        return .end
    }

    static func slidePatch(_ d: [String: Any], path: String) throws(Schema.Failure) -> SlidePatch {
        let f = Params(d)
        var s = SlidePatch()
        s.title = f.string("title"); s.accent = f.string("accent"); s.showTitle = f.bool("showTitle"); s.enabled = f.bool("enabled")
        s.fullscreenMedia = f.bool("fullscreenMedia"); s.videoBackdrop = f.bool("videoBackdrop"); s.nextWhenFilmEnds = f.bool("nextWhenFilmEnds")
        s.notes = f.strings("notes"); s.sourceText = f.string("sourceText"); s.mediaDescription = f.string("mediaDescription")
        s.summary = f.string("summary"); s.points = f.strings("points"); s.question = f.string("question"); s.cue = f.string("cue")
        s.keywords = f.strings("keywords")
        if let u = f.string("sourceURL") {
            guard u.isEmpty || isWebURL(u) else { throw Schema.Failure(path: "\(path).sourceURL", message: "must be an http or https address") }
            s.sourceURL = u
        }
        if f.has("transition") { s.transition = .some(f.string("transition").flatMap(TransitionStyle.init(rawValue:))) }
        if f.has("captionTrack") { s.captionTrack = .some(f.string("captionTrack")) }
        if f.has("backgroundFilm") { s.backgroundFilm = .some(f.string("backgroundFilm")) }
        if f.has("qr") {
            if let q = f.object("qr") {
                let qp = Params(q)
                let url = qp.string("url") ?? ""
                guard isWebURL(url) else { throw Schema.Failure(path: "\(path).qr.url", message: "must be an http or https address") }
                s.qr = .some(QRCode(url: url, position: qp.string("position").flatMap(QRPosition.init(rawValue:)) ?? .bottomRight))
            } else {
                s.qr = .some(nil)
            }
        }
        if f.has("media") {
            if let m = f.object("media") {
                s.media = .some(try media(Params(m), path: "\(path).media"))
            } else {
                s.media = .some(nil)
            }
        }
        return s
    }

    static func media(_ m: Params, path: String) throws(Schema.Failure) -> Media {
        switch m.string("kind") {
        case "image": return .image(asset: m.string("asset") ?? "")
        case "video": return .video(asset: m.string("asset") ?? "", autoplay: m.bool("autoplay") ?? true, startLabel: m.string("startLabel") ?? "")
        case "web", "link":
            let url = m.string("url") ?? ""
            guard isWebURL(url) else { throw Schema.Failure(path: "\(path).url", message: "must be an http or https address") }
            return m.string("kind") == "web" ? .web(url: url) : .link(url: url)
        case "terminal":
            return .terminal(prompt: m.string("prompt") ?? "", showThinking: m.bool("showThinking") ?? true, autoAdvance: m.bool("autoAdvance") ?? true)
        case "poll":
            let question = (m.string("question") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let options = (m.strings("options") ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard !question.isEmpty else { throw Schema.Failure(path: "\(path).question", message: "can't be empty") }
            guard !options.contains(where: \.isEmpty) else { throw Schema.Failure(path: "\(path).options", message: "can't have an empty option") }
            guard Set(options.map { $0.lowercased() }).count == options.count else { throw Schema.Failure(path: "\(path).options", message: "must all be different") }
            return .poll(question: question, options: options)
        default:
            throw Schema.Failure(path: "\(path).kind", message: "is unknown")
        }
    }

    static func isWebURL(_ s: String) -> Bool {
        guard let u = URL(string: s), let scheme = u.scheme?.lowercased(), ["http", "https"].contains(scheme), u.host?.isEmpty == false else { return false }
        return true
    }
}

/// Reads checked parameters.
struct Params {
    let d: [String: Any]
    init(_ d: [String: Any]) { self.d = d }
    func has(_ k: String) -> Bool { d[k] != nil }
    func isNull(_ k: String) -> Bool { d[k] is NSNull }
    func string(_ k: String) -> String? { d[k] as? String }
    func int(_ k: String) -> Int? { (d[k] as? NSNumber).flatMap { $0.isBool ? nil : $0.intValue } }
    func bool(_ k: String) -> Bool? { (d[k] as? NSNumber).flatMap { $0.isBool ? $0.boolValue : nil } }
    func strings(_ k: String) -> [String]? { d[k] as? [String] }
    func object(_ k: String) -> [String: Any]? { d[k] as? [String: Any] }
    func uuid(_ k: String) throws(Schema.Failure) -> UUID? {
        guard let s = d[k] as? String else { return nil }
        guard let u = UUID(uuidString: s) else { throw Schema.Failure(path: k, message: "isn't an id (a UUID like 3F2A…-…)") }
        return u
    }
}
