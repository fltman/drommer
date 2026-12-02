import Foundation

/// A talk: its settings, its look, its media and its ordered slides (docs/PLAN.md §2.2).
///
/// Values all the way down, so an edit is a new value and undo keeps the old one. Decoding is
/// tolerant: a field that is missing takes its default, so a newer file with fewer fields still opens.
public struct Talk: Codable, Equatable, Sendable {
    public var id: UUID
    public var settings: TalkSettings
    public var appearance: Appearance
    public var assets: [MediaAsset]
    public var slides: [Slide]

    public init(id: UUID = UUID(), settings: TalkSettings = TalkSettings(), appearance: Appearance = Appearance(),
                assets: [MediaAsset] = [], slides: [Slide] = []) {
        self.id = id
        self.settings = settings
        self.appearance = appearance
        self.assets = assets
        self.slides = slides
    }

    enum CodingKeys: String, CodingKey { case id, settings, appearance, assets, slides }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        settings = try c.decode(TalkSettings.self, forKey: .settings, default: TalkSettings())
        appearance = try c.decode(Appearance.self, forKey: .appearance, default: Appearance())
        assets = try c.decode([MediaAsset].self, forKey: .assets, default: [])
        slides = try c.decode([Slide].self, forKey: .slides, default: [])
    }

    /// The slide or subslide with this id, wherever it is.
    public func content(of id: UUID) -> SlideContent? {
        switch locate(id) {
        case .slide(let i): slides[i].content
        case .subslide(let i, let j): slides[i].subslides[j].content
        case nil: nil
        }
    }

    public enum Location: Equatable, Sendable {
        case slide(Int)
        case subslide(Int, Int)
    }

    public func locate(_ id: UUID) -> Location? {
        for (i, slide) in slides.enumerated() {
            if slide.id == id { return .slide(i) }
            if let j = slide.subslides.firstIndex(where: { $0.id == id }) { return .subslide(i, j) }
        }
        return nil
    }

    /// Main slides and subslides together.
    public var stepCount: Int { slides.reduce(0) { $0 + 1 + $1.subslides.count } }

    public func asset(_ id: String) -> MediaAsset? { assets.first { $0.id == id } }
}

public struct TalkSettings: Codable, Equatable, Sendable {
    public var title: String
    public var subtitle: String
    public var speaker: String
    /// Planned length in minutes.
    public var duration: Int
    public var audience: String
    public var brief: String
    /// Customer context: private, never on the stage.
    public var context: String
    /// The talk's language (`en`, `sv`); the stage uses this translation.
    public var language: String
    /// What the speaker speaks, for transcription.
    public var spokenLanguage: String
    /// The language live insights are written in.
    public var insightLanguage: String
    /// Names and terms that help transcription.
    public var transcriptionPrompt: String

    public init(title: String = "", subtitle: String = "", speaker: String = "", duration: Int = 20, audience: String = "",
                brief: String = "", context: String = "", language: String = "en", spokenLanguage: String = "en",
                insightLanguage: String = "en", transcriptionPrompt: String = "") {
        self.title = title
        self.subtitle = subtitle
        self.speaker = speaker
        self.duration = duration
        self.audience = audience
        self.brief = brief
        self.context = context
        self.language = language
        self.spokenLanguage = spokenLanguage
        self.insightLanguage = insightLanguage
        self.transcriptionPrompt = transcriptionPrompt
    }

    enum CodingKeys: String, CodingKey {
        case title, subtitle, speaker, duration, audience, brief, context, language, spokenLanguage, insightLanguage, transcriptionPrompt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = TalkSettings()
        title = try c.decode(String.self, forKey: .title, default: d.title)
        subtitle = try c.decode(String.self, forKey: .subtitle, default: d.subtitle)
        speaker = try c.decode(String.self, forKey: .speaker, default: d.speaker)
        duration = try c.decode(Int.self, forKey: .duration, default: d.duration)
        audience = try c.decode(String.self, forKey: .audience, default: d.audience)
        brief = try c.decode(String.self, forKey: .brief, default: d.brief)
        context = try c.decode(String.self, forKey: .context, default: d.context)
        language = try c.decode(String.self, forKey: .language, default: d.language)
        spokenLanguage = try c.decode(String.self, forKey: .spokenLanguage, default: d.spokenLanguage)
        insightLanguage = try c.decode(String.self, forKey: .insightLanguage, default: d.insightLanguage)
        transcriptionPrompt = try c.decode(String.self, forKey: .transcriptionPrompt, default: d.transcriptionPrompt)
    }

    /// Languages a talk can be in today (PLAN §0: English and Swedish).
    public static let languages = ["en", "sv"]
}

/// The look of the whole talk: background and default transition (presenter-2 `shared/backgrounds.ts`, `transitions.ts`).
public struct Appearance: Codable, Equatable, Sendable {
    public var background: Background
    public var transition: TransitionStyle

    public init(background: Background = Background(), transition: TransitionStyle = .auto) {
        self.background = background
        self.transition = transition
    }

    enum CodingKeys: String, CodingKey { case background, transition }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        background = try c.decode(Background.self, forKey: .background, default: Background())
        transition = try c.decode(TransitionStyle.self, forKey: .transition, default: .auto)
    }
}

public struct Background: Codable, Equatable, Sendable {
    public var style: BackgroundStyle
    /// Colour strength, 0–100.
    public var intensity: Int
    /// False freezes the background as a still.
    public var moving: Bool

    public init(style: BackgroundStyle = .mist, intensity: Int = 35, moving: Bool = true) {
        self.style = style
        self.intensity = intensity
        self.moving = moving
    }
}

public enum BackgroundStyle: String, Codable, CaseIterable, Sendable {
    case mist, aurora, ocean, dusk, graphite, black
}

/// `auto` follows the story; `dissolve` is Dream Light, also the quiet fade around the terminal intro and web pages.
public enum TransitionStyle: String, Codable, CaseIterable, Sendable {
    case auto, morph, particles, dissolve, glide, portal, prism, cinema
}

/// Where a slide came from when it was placed from the library: the copy is the talk's own.
public struct SlideOrigin: Codable, Equatable, Sendable {
    public var librarySlide: UUID
    public var revision: String?

    public init(librarySlide: UUID, revision: String? = nil) {
        self.librarySlide = librarySlide
        self.revision = revision
    }
}

public struct Slide: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var origin: SlideOrigin?
    public var content: SlideContent
    public var subslides: [Subslide]

    public init(id: UUID = UUID(), origin: SlideOrigin? = nil, content: SlideContent = SlideContent(), subslides: [Subslide] = []) {
        self.id = id
        self.origin = origin
        self.content = content
        self.subslides = subslides
    }

    enum CodingKeys: String, CodingKey { case id, origin, content, subslides }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        origin = try c.decodeIfPresent(SlideOrigin.self, forKey: .origin)
        content = try c.decode(SlideContent.self, forKey: .content, default: SlideContent())
        subslides = try c.decode([Subslide].self, forKey: .subslides, default: [])
    }
}

/// A step inside a slide. Same content, never children of its own.
public struct Subslide: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var content: SlideContent

    public init(id: UUID = UUID(), content: SlideContent = SlideContent()) {
        self.id = id
        self.content = content
    }
}

/// What a slide or subslide holds. The stage shows only media, QR, the optional title and live insights;
/// everything from `notes` down is private and never reaches the audience (PLAN §1).
public struct SlideContent: Codable, Equatable, Sendable {
    public var title: String
    /// The second line of the title, set off in the accent.
    public var accent: String
    public var showTitle: Bool
    /// A disabled slide stays in the talk but is skipped when presenting.
    public var enabled: Bool
    public var media: Media?
    public var qr: QRCode?
    public var fullscreenMedia: Bool
    /// A silent film behind the slide (an asset id).
    public var backgroundFilm: String?
    /// A non-fullscreen film also shown enlarged and blurred behind itself.
    public var videoBackdrop: Bool
    /// nil follows the talk's transition.
    public var transition: TransitionStyle?
    /// Which captions a film slide shows: nil none, "original", or a translation's language.
    public var captionTrack: String?
    /// A film slide moves on to the next step by itself when its film ends (presenter-2's intro film, `opening`).
    public var nextWhenFilmEnds: Bool

    // Private: the presenter view, the phone and AI only.
    public var notes: [String]
    public var sourceText: String
    public var sourceURL: String
    public var mediaDescription: String
    public var summary: String
    public var points: [String]
    public var question: String
    public var cue: String
    public var keywords: [String]

    /// Other languages' versions, by language code. A field that is missing shows the base version.
    public var translations: [String: SlideTranslation]

    public init(title: String = "", accent: String = "", showTitle: Bool = true, enabled: Bool = true, media: Media? = nil,
                qr: QRCode? = nil, fullscreenMedia: Bool = false, backgroundFilm: String? = nil, videoBackdrop: Bool = false,
                transition: TransitionStyle? = nil, notes: [String] = [], sourceText: String = "", sourceURL: String = "",
                mediaDescription: String = "", summary: String = "", points: [String] = [], question: String = "",
                cue: String = "", keywords: [String] = [], translations: [String: SlideTranslation] = [:]) {
        self.title = title
        self.accent = accent
        self.showTitle = showTitle
        self.enabled = enabled
        self.media = media
        self.qr = qr
        self.fullscreenMedia = fullscreenMedia
        self.backgroundFilm = backgroundFilm
        self.videoBackdrop = videoBackdrop
        self.transition = transition
        self.captionTrack = nil
        self.nextWhenFilmEnds = false
        self.notes = notes
        self.sourceText = sourceText
        self.sourceURL = sourceURL
        self.mediaDescription = mediaDescription
        self.summary = summary
        self.points = points
        self.question = question
        self.cue = cue
        self.keywords = keywords
        self.translations = translations
    }

    enum CodingKeys: String, CodingKey {
        case title, accent, showTitle, enabled, media, qr, fullscreenMedia, backgroundFilm, videoBackdrop, transition, captionTrack, nextWhenFilmEnds
        case notes, sourceText, sourceURL, mediaDescription, summary, points, question, cue, keywords, translations
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title, default: "")
        accent = try c.decode(String.self, forKey: .accent, default: "")
        showTitle = try c.decode(Bool.self, forKey: .showTitle, default: true)
        enabled = try c.decode(Bool.self, forKey: .enabled, default: true)
        media = try c.decodeIfPresent(Media.self, forKey: .media)
        qr = try c.decodeIfPresent(QRCode.self, forKey: .qr)
        fullscreenMedia = try c.decode(Bool.self, forKey: .fullscreenMedia, default: false)
        backgroundFilm = try c.decodeIfPresent(String.self, forKey: .backgroundFilm)
        videoBackdrop = try c.decode(Bool.self, forKey: .videoBackdrop, default: false)
        transition = try c.decodeIfPresent(TransitionStyle.self, forKey: .transition)
        captionTrack = try c.decodeIfPresent(String.self, forKey: .captionTrack)
        nextWhenFilmEnds = try c.decode(Bool.self, forKey: .nextWhenFilmEnds, default: false)
        notes = try c.decode([String].self, forKey: .notes, default: [])
        sourceText = try c.decode(String.self, forKey: .sourceText, default: "")
        sourceURL = try c.decode(String.self, forKey: .sourceURL, default: "")
        mediaDescription = try c.decode(String.self, forKey: .mediaDescription, default: "")
        summary = try c.decode(String.self, forKey: .summary, default: "")
        points = try c.decode([String].self, forKey: .points, default: [])
        question = try c.decode(String.self, forKey: .question, default: "")
        cue = try c.decode(String.self, forKey: .cue, default: "")
        keywords = try c.decode([String].self, forKey: .keywords, default: [])
        translations = try c.decode([String: SlideTranslation].self, forKey: .translations, default: [:])
    }
}

public struct SlideTranslation: Codable, Equatable, Sendable {
    public var title: String?
    public var accent: String?
    public var notes: [String]?
    public var sourceText: String?
    public var mediaDescription: String?
    public var summary: String?
    public var points: [String]?
    public var question: String?
    public var cue: String?

    public init(title: String? = nil, accent: String? = nil, notes: [String]? = nil, sourceText: String? = nil,
                mediaDescription: String? = nil, summary: String? = nil, points: [String]? = nil,
                question: String? = nil, cue: String? = nil) {
        self.title = title
        self.accent = accent
        self.notes = notes
        self.sourceText = sourceText
        self.mediaDescription = mediaDescription
        self.summary = summary
        self.points = points
        self.question = question
        self.cue = cue
    }
}

public struct QRCode: Codable, Equatable, Sendable {
    public var url: String
    public var position: QRPosition

    public init(url: String, position: QRPosition = .bottomRight) {
        self.url = url
        self.position = position
    }
}

public enum QRPosition: String, Codable, CaseIterable, Sendable {
    case topLeft = "top-left", topRight = "top-right", bottomLeft = "bottom-left", bottomRight = "bottom-right"
}

extension KeyedDecodingContainer {
    func decode<T: Decodable>(_ type: T.Type, forKey key: Key, default value: T) throws -> T {
        try decodeIfPresent(type, forKey: key) ?? value
    }
}
