import Foundation

/// Where a slide goes among its siblings.
public enum Placement: Equatable, Sendable {
    case end
    case after(UUID)
    case before(UUID)
}

/// Fields to change on a slide or subslide; nil leaves a field as it is. `media`, `qr`, `backgroundFilm` and
/// `transition` are double optionals: `.some(nil)` clears them.
public struct SlidePatch: Equatable, Sendable {
    public var title: String?
    public var accent: String?
    public var showTitle: Bool?
    public var enabled: Bool?
    public var media: Media??
    public var qr: QRCode??
    public var fullscreenMedia: Bool?
    public var backgroundFilm: String??
    public var videoBackdrop: Bool?
    public var transition: TransitionStyle??
    public var captionTrack: String??
    public var nextWhenFilmEnds: Bool?
    public var notes: [String]?
    public var sourceText: String?
    public var sourceURL: String?
    public var mediaDescription: String?
    public var summary: String?
    public var points: [String]?
    public var question: String?
    public var cue: String?
    public var keywords: [String]?

    public init() {}

    public func applied(to c: SlideContent) -> SlideContent {
        var c = c
        if let title { c.title = title }
        if let accent { c.accent = accent }
        if let showTitle { c.showTitle = showTitle }
        if let enabled { c.enabled = enabled }
        if let media { c.media = media }
        if let qr { c.qr = qr }
        if let fullscreenMedia { c.fullscreenMedia = fullscreenMedia }
        if let backgroundFilm { c.backgroundFilm = backgroundFilm }
        if let videoBackdrop { c.videoBackdrop = videoBackdrop }
        if let transition { c.transition = transition }
        if let captionTrack { c.captionTrack = captionTrack }
        if let nextWhenFilmEnds { c.nextWhenFilmEnds = nextWhenFilmEnds }
        if let notes { c.notes = notes }
        if let sourceText { c.sourceText = sourceText }
        if let sourceURL { c.sourceURL = sourceURL }
        if let mediaDescription { c.mediaDescription = mediaDescription }
        if let summary { c.summary = summary }
        if let points { c.points = points }
        if let question { c.question = question }
        if let cue { c.cue = cue }
        if let keywords { c.keywords = keywords }
        return c
    }
}

public struct SettingsPatch: Equatable, Sendable {
    public var title: String?
    public var subtitle: String?
    public var speaker: String?
    public var duration: Int?
    public var audience: String?
    public var brief: String?
    public var context: String?
    public var language: String?
    public var spokenLanguage: String?
    public var insightLanguage: String?
    public var transcriptionPrompt: String?

    public init() {}

    public func applied(to s: TalkSettings) -> TalkSettings {
        var s = s
        if let title { s.title = title }
        if let subtitle { s.subtitle = subtitle }
        if let speaker { s.speaker = speaker }
        if let duration { s.duration = duration }
        if let audience { s.audience = audience }
        if let brief { s.brief = brief }
        if let context { s.context = context }
        if let language { s.language = language }
        if let spokenLanguage { s.spokenLanguage = spokenLanguage }
        if let insightLanguage { s.insightLanguage = insightLanguage }
        if let transcriptionPrompt { s.transcriptionPrompt = transcriptionPrompt }
        return s
    }
}

public struct AppearancePatch: Equatable, Sendable {
    public var background: BackgroundStyle?
    public var intensity: Int?
    public var moving: Bool?
    public var transition: TransitionStyle?

    public init() {}
}

/// Every change to a talk. The window, the agent API and (later) the chat all go through these, so the
/// same operation follows the same rules everywhere (COMFORT 39).
public enum TalkEdit: Equatable, Sendable {
    case setSettings(SettingsPatch)
    case setAppearance(AppearancePatch)
    /// `parent` makes it a subslide of that main slide. The id is chosen by the caller, so an agent learns it.
    case addSlide(id: UUID, parent: UUID?, placement: Placement, patch: SlidePatch)
    case updateSlide(id: UUID, patch: SlidePatch)
    case removeSlide(id: UUID)
    /// Moves a slide or subslide; `parent` nil puts it among the main slides. A main slide with subslides of
    /// its own can't become a subslide (subslides have no children).
    case moveSlide(id: UUID, parent: UUID?, placement: Placement)
    /// Copies a slide (with its subslides, all with new ids) or a subslide, next to the original unless placed.
    case copySlide(id: UUID, newID: UUID, placement: Placement?)
    case setTranslation(id: UUID, language: String, translation: SlideTranslation?)
    case addAsset(MediaAsset)
    /// Takes assets no slide uses out of the talk (the person's Remove Unused…, never an agent's). Refused for one in use.
    case removeUnusedAssets([String])
    /// A film's captions set (nil removes them); every slide showing that film can then pick a track.
    case setCaptions(asset: String, captions: CaptionSet?)
    /// Puts in a whole main slide with its subslides (from the library, or pasted). Every id must be new to the talk.
    case insertSlide(Slide, placement: Placement)
}

/// Why an edit was refused, in English (agents get it as is; the window shows its own words).
public struct EditError: Error, Equatable, Sendable, CustomStringConvertible {
    public var code: String
    public var message: String
    public init(_ code: String, _ message: String) {
        self.code = code
        self.message = message
    }
    public var description: String { message }
}

/// Limits a talk keeps, so a file or a caller can't make one that the app can't show.
public enum Limits {
    public static let slides = 2_000
    public static let subslidesPerSlide = 200
    public static let shortText = 500
    public static let longText = 20_000
    public static let notes = 100
    public static let noteLength = 10_000
    public static let listItems = 100
}

extension Talk {
    /// The talk after these edits, all or none: the first that fails throws and nothing is changed.
    public func applying(_ edits: [TalkEdit]) throws(EditError) -> Talk {
        var talk = self
        for edit in edits { talk = try talk.applying(edit) }
        return talk
    }

    public func applying(_ edit: TalkEdit) throws(EditError) -> Talk {
        var t = self
        switch edit {
        case .setSettings(let p):
            t.settings = p.applied(to: t.settings)
        case .setAppearance(let p):
            if let v = p.background { t.appearance.background.style = v }
            if let v = p.intensity { t.appearance.background.intensity = v }
            if let v = p.moving { t.appearance.background.moving = v }
            if let v = p.transition { t.appearance.transition = v }
        case .addSlide(let id, let parent, let placement, let patch):
            guard locate(id) == nil else { throw EditError("duplicate_id", "A slide with id \(id) already exists.") }
            let content = patch.applied(to: SlideContent())
            if let parent {
                guard case .slide(let i) = locate(parent) else { throw EditError("not_found", "No main slide with id \(parent).") }
                guard t.slides[i].subslides.count < Limits.subslidesPerSlide else { throw EditError("too_many", "A slide can have at most \(Limits.subslidesPerSlide) subslides.") }
                let at = try Self.index(placement, in: t.slides[i].subslides.map(\.id))
                t.slides[i].subslides.insert(Subslide(id: id, content: content), at: at)
            } else {
                guard t.slides.count < Limits.slides else { throw EditError("too_many", "A talk can have at most \(Limits.slides) slides.") }
                let at = try Self.index(placement, in: t.slides.map(\.id))
                t.slides.insert(Slide(id: id, content: content), at: at)
            }
        case .updateSlide(let id, let patch):
            switch locate(id) {
            case .slide(let i): t.slides[i].content = patch.applied(to: t.slides[i].content)
            case .subslide(let i, let j): t.slides[i].subslides[j].content = patch.applied(to: t.slides[i].subslides[j].content)
            case nil: throw EditError("not_found", "No slide with id \(id).")
            }
        case .removeSlide(let id):
            switch locate(id) {
            case .slide(let i): t.slides.remove(at: i)
            case .subslide(let i, let j): t.slides[i].subslides.remove(at: j)
            case nil: throw EditError("not_found", "No slide with id \(id).")
            }
        case .moveSlide(let id, let parent, let placement):
            guard let from = locate(id) else { throw EditError("not_found", "No slide with id \(id).") }
            if parent == id { throw EditError("invalid_move", "A slide can't be placed inside itself.") }
            for anchor in [placement.anchor].compactMap({ $0 }) where anchor == id {
                throw EditError("invalid_move", "A slide can't be placed next to itself.")
            }
            // Take it out, then put it back where asked.
            var moved: Slide
            switch from {
            case .slide(let i):
                moved = t.slides.remove(at: i)
                if parent != nil, !moved.subslides.isEmpty {
                    throw EditError("invalid_move", "This slide has subslides of its own, so it can't become a subslide. Move its subslides first.")
                }
            case .subslide(let i, let j):
                let sub = t.slides[i].subslides.remove(at: j)
                moved = Slide(id: sub.id, content: sub.content)
            }
            if let parent {
                guard let i = t.slides.firstIndex(where: { $0.id == parent }) else { throw EditError("not_found", "No main slide with id \(parent).") }
                let at = try Self.index(placement, in: t.slides[i].subslides.map(\.id))
                t.slides[i].subslides.insert(Subslide(id: moved.id, content: moved.content), at: at)
            } else {
                let at = try Self.index(placement, in: t.slides.map(\.id))
                t.slides.insert(moved, at: at)
            }
        case .copySlide(let id, let newID, let placement):
            guard locate(newID) == nil else { throw EditError("duplicate_id", "A slide with id \(newID) already exists.") }
            switch locate(id) {
            case .slide(let i):
                var copy = t.slides[i]
                copy.id = newID
                copy.subslides = copy.subslides.map { Subslide(content: $0.content) }
                let at = try placement.map { p throws(EditError) in try Self.index(p, in: t.slides.map(\.id)) } ?? i + 1
                t.slides.insert(copy, at: at)
            case .subslide(let i, let j):
                let copy = Subslide(id: newID, content: t.slides[i].subslides[j].content)
                let at = try placement.map { p throws(EditError) in try Self.index(p, in: t.slides[i].subslides.map(\.id)) } ?? j + 1
                t.slides[i].subslides.insert(copy, at: at)
            case nil: throw EditError("not_found", "No slide with id \(id).")
            }
        case .setTranslation(let id, let language, let translation):
            guard TalkSettings.languages.contains(language) else {
                throw EditError("invalid_language", "Language must be one of \(TalkSettings.languages.joined(separator: ", ")).")
            }
            switch locate(id) {
            case .slide(let i): t.slides[i].content.translations[language] = translation
            case .subslide(let i, let j): t.slides[i].subslides[j].content.translations[language] = translation
            case nil: throw EditError("not_found", "No slide with id \(id).")
            }
        case .setCaptions(let id, let captions):
            guard let i = t.assets.firstIndex(where: { $0.id == id }) else { throw EditError("not_found", "No asset with id \(id).") }
            guard t.assets[i].kind == .video else { throw EditError("not_a_film", "Captions belong to films; \(id) is an image.") }
            t.assets[i].captions = captions
        case .addAsset(let asset):
            guard t.asset(asset.id) == nil else { throw EditError("duplicate_id", "An asset with id \(asset.id) already exists.") }
            t.assets.append(asset)
        case .removeUnusedAssets(let ids):
            let used = t.usedAssetIDs
            if let busy = ids.first(where: used.contains) { throw EditError("asset_in_use", "Asset \(busy) is used by a slide.") }
            t.assets.removeAll { ids.contains($0.id) }
        case .insertSlide(let slide, let placement):
            for id in [slide.id] + slide.subslides.map(\.id) where locate(id) != nil {
                throw EditError("duplicate_id", "A slide with id \(id) already exists.")
            }
            guard Set(slide.subslides.map(\.id)).count == slide.subslides.count, !slide.subslides.contains(where: { $0.id == slide.id }) else {
                throw EditError("duplicate_id", "The slide's ids aren't all different.")
            }
            guard t.slides.count < Limits.slides else { throw EditError("too_many", "A talk can have at most \(Limits.slides) slides.") }
            guard slide.subslides.count <= Limits.subslidesPerSlide else { throw EditError("too_many", "A slide can have at most \(Limits.subslidesPerSlide) subslides.") }
            t.slides.insert(slide, at: try Self.index(placement, in: t.slides.map(\.id)))
        }
        try t.validateReferences()
        return t
    }

    static func index(_ placement: Placement, in ids: [UUID]) throws(EditError) -> Int {
        switch placement {
        case .end: return ids.count
        case .after(let a):
            guard let i = ids.firstIndex(of: a) else { throw EditError("not_found", "No slide with id \(a) at that level.") }
            return i + 1
        case .before(let b):
            guard let i = ids.firstIndex(of: b) else { throw EditError("not_found", "No slide with id \(b) at that level.") }
            return i
        }
    }

    /// Every image and film a slide uses must be one of the talk's assets of the right kind.
    func validateReferences() throws(EditError) {
        for slide in slides {
            for content in [slide.content] + slide.subslides.map(\.content) {
                if let id = content.media?.assetID {
                    guard let asset = asset(id) else { throw EditError("unknown_asset", "No media asset with id \(id). Add it first (POST …/media).") }
                    let wanted: MediaAsset.Kind = content.media?.kind == .video ? .video : .image
                    guard asset.kind == wanted else { throw EditError("wrong_asset_kind", "Asset \(id) is a \(asset.kind.rawValue), not a \(wanted.rawValue).") }
                }
                if let film = content.backgroundFilm {
                    guard asset(film)?.kind == .video else { throw EditError("unknown_asset", "backgroundFilm must be the id of a video asset.") }
                }
            }
        }
    }
}

extension Placement {
    var anchor: UUID? {
        switch self {
        case .end: nil
        case .after(let id), .before(let id): id
        }
    }
}
