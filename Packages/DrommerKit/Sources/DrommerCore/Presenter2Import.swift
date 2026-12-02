import Foundation

/// Reads a talk from presenter-2 (PLAN §2.11), only when the user chooses to import one: the user picks presenter-2's
/// folder, picks a talk, and the talk becomes a new Drömmer talk with its media copied in. presenter-2 is never changed.
///
/// Written from presenter-2's code, not its data: `server/library.ts` (`.local/library.json`: imported decks and the
/// media table), `server/editor.ts` (`.local/editor.json`: edited versions, which win over the import) and
/// `server/editor-assets.ts` (`.local/editor-media/index.json`: media added in the editor). Steps are presenter-2's
/// `shared/types.ts` `Step`.
// Immutable after init (lets of JSON values only), so it can be read on another thread while a film is mapped in.
public struct Presenter2Import: @unchecked Sendable {
    public struct ImportError: Error, Equatable, CustomStringConvertible {
        public var message: String
        public var description: String { message }
    }

    public struct Entry: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var slides: Int
        public var subslides: Int
        /// There is an edited version (it is the one imported).
        public var edited: Bool
    }

    public struct Result: Sendable {
        public var talk: Talk
        /// The media's bytes by asset file name, to put in the package.
        public var media: [String: Data]
        /// What was left out or changed, in English (the window shows the count and the list).
        public var warnings: [String]
    }

    public let root: URL
    let decks: [String: [String: Any]]
    let edited: [String: [String: Any]]
    let assets: [String: String]
    let editorMedia: [String: [String: Any]]

    var local: URL { root.appending(path: ".local") }

    /// Opens presenter-2's folder (the one with `package.json` and `.local/`).
    public init(root: URL) throws(ImportError) {
        self.root = root.standardizedFileURL
        let local = self.root.appending(path: ".local")
        func json(_ name: String) -> [String: Any]? {
            (try? Data(contentsOf: local.appending(path: name))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        }
        let library = json("library.json")
        let editor = json("editor.json")
        guard library != nil || editor != nil else {
            throw ImportError(message: "This folder has no presenter-2 talks (no .local/library.json or .local/editor.json). Choose the presenter-2 folder itself.")
        }
        if let library, library["version"] as? Int != 1 { throw ImportError(message: "presenter-2's library.json is a version this Drömmer doesn't know.") }
        if let editor, ![1, 2].contains(editor["version"] as? Int ?? 0) { throw ImportError(message: "presenter-2's editor.json is a version this Drömmer doesn't know.") }
        var decks: [String: [String: Any]] = [:]
        for d in library?["decks"] as? [[String: Any]] ?? [] {
            if let id = (d["deck"] as? [String: Any])?["id"] as? String { decks[id] = d }
        }
        self.decks = decks
        edited = editor?["presentations"] as? [String: [String: Any]] ?? [:]
        assets = library?["assets"] as? [String: String] ?? [:]
        editorMedia = json("editor-media/index.json") as? [String: [String: Any]] ?? [:]
    }

    /// The talks there are, edited versions first, then by title.
    public var entries: [Entry] {
        Set(decks.keys).union(edited.keys).compactMap { id -> Entry? in
            guard let doc = edited[id] ?? decks[id], let deck = doc["deck"] as? [String: Any] else { return nil }
            let steps = Self.grouped(doc["steps"] as? [[String: Any]] ?? [])
            return Entry(id: id, title: (deck["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id,
                         slides: steps.count, subslides: steps.reduce(0) { $0 + $1.children.count }, edited: edited[id] != nil)
        }
        .sorted { ($0.edited ? 0 : 1, $0.title.lowercased()) < ($1.edited ? 0 : 1, $1.title.lowercased()) }
    }

    /// The talk as a Drömmer talk. `load` reads a media file (mapped, so films aren't copied into memory).
    public func convert(_ id: String, load: (URL) throws -> Data = { try Data(contentsOf: $0, options: .mappedIfSafe) }) throws(ImportError) -> Result {
        guard let doc = edited[id] ?? decks[id], let deck = doc["deck"] as? [String: Any] else {
            throw ImportError(message: "presenter-2 has no talk with id \(id).")
        }
        var warnings: [String] = []
        var talk = Talk()
        var media: [String: Data] = [:]
        var assetFor: [String: String] = [:]   // presenter-2 src → asset id

        // The talk's details.
        func str(_ k: String) -> String { (deck[k] as? String) ?? "" }
        func lang(_ k: String) -> String {
            let v = str(k).lowercased()
            if v.isEmpty { return "sv" }
            if TalkSettings.languages.contains(v) { return v }
            warnings.append("The language \"\(v)\" (\(k)) isn't one Drömmer has; Swedish is used.")
            return "sv"
        }
        talk.settings = TalkSettings(title: str("title"), subtitle: str("subtitle"), speaker: str("speaker"),
                                     duration: min(600, max(1, (deck["duration"] as? Int) ?? 20)), audience: str("audience"),
                                     brief: str("brief"), context: str("context"), language: lang("language"),
                                     spokenLanguage: lang("transcriptionLanguage"), insightLanguage: lang("insightLanguage"),
                                     transcriptionPrompt: str("transcriptionPrompt"))
        if let a = doc["appearance"] as? [String: Any] {
            if let b = a["background"] as? [String: Any] {
                talk.appearance.background = Background(style: (b["style"] as? String).flatMap(BackgroundStyle.init(rawValue:)) ?? .mist,
                                                        intensity: min(100, max(0, b["intensity"] as? Int ?? 35)), moving: b["moving"] as? Bool ?? true)
            }
            talk.appearance.transition = (a["transition"] as? String).flatMap(TransitionStyle.init(rawValue:)) ?? .auto
        }

        // Media: presenter-2's registered links resolved to files inside its folder, copied in once each.
        func asset(_ src: String, as kind: MediaAsset.Kind, for title: String) -> String? {
            if let known = assetFor[src] { return known }
            guard let url = file(for: src) else {
                warnings.append("\"\(title)\": the media \(src) isn't in presenter-2's folder; the slide is kept without it.")
                return nil
            }
            let data: Data
            do { data = try load(url) } catch {
                warnings.append("\"\(title)\": \(url.lastPathComponent) couldn't be read; the slide is kept without it.")
                return nil
            }
            guard let a = try? TalkPackage.asset(for: data, name: url.lastPathComponent) else {
                warnings.append("\"\(title)\": \(url.lastPathComponent) is a format Drömmer can't show (it takes PNG, JPEG, HEIC, GIF, WebP, TIFF, MP4, MOV, M4V); the slide is kept without it.")
                return nil
            }
            guard a.kind == kind else {
                warnings.append("\"\(title)\": \(url.lastPathComponent) is a \(a.kind.rawValue), not a \(kind.rawValue); the slide is kept without it.")
                return nil
            }
            if talk.asset(a.id) == nil { talk.assets.append(a) }
            media[a.file] = data
            assetFor[src] = a.id
            return a.id
        }

        func content(_ s: [String: Any]) -> SlideContent {
            let title = (s["title"] as? String) ?? ""
            let label = title.isEmpty ? "untitled slide" : title
            var c = SlideContent()
            c.title = title
            c.accent = (s["accent"] as? String) ?? ""
            c.showTitle = (s["showTitle"] as? Bool) ?? true
            c.enabled = (s["enabled"] as? Bool) ?? true
            c.notes = (s["notes"] as? [String]) ?? []
            c.sourceText = (s["sourceText"] as? String) ?? ""
            c.sourceURL = (s["sourceUrl"] as? String) ?? ""
            c.mediaDescription = (s["mediaDescription"] as? String) ?? ""
            c.summary = (s["contentSummary"] as? String) ?? ""
            c.points = (s["contentPoints"] as? [String]) ?? []
            c.question = (s["question"] as? String) ?? ""
            c.cue = (s["cue"] as? String) ?? ""
            c.keywords = (s["keywords"] as? [String]) ?? []
            c.fullscreenMedia = (s["mediaFullscreen"] as? Bool) ?? false
            c.videoBackdrop = (s["videoBackdrop"] as? Bool) ?? false
            c.transition = (s["transition"] as? String).flatMap(TransitionStyle.init(rawValue:))
            if let q = s["qr"] as? [String: Any], let url = q["url"] as? String, !url.isEmpty {
                c.qr = QRCode(url: url, position: (q["position"] as? String).flatMap(QRPosition.init(rawValue:)) ?? .bottomRight)
            }
            if let film = s["backgroundVideo"] as? String, !film.isEmpty { c.backgroundFilm = asset(film, as: .video, for: label) }
            if let m = s["media"] as? [String: Any] {
                switch m["type"] as? String {
                case "image": c.media = (m["src"] as? String).flatMap { asset($0, as: .image, for: label) }.map { .image(asset: $0) }
                case "video":
                    c.media = (m["src"] as? String).flatMap { asset($0, as: .video, for: label) }
                        .map { .video(asset: $0, autoplay: (m["autoplay"] as? Bool) ?? true, startLabel: (m["startLabel"] as? String) ?? "") }
                    // presenter-2's intro film (`opening`) moves on to the first slide when it ends (2026-12-02; dropped before).
                    c.nextWhenFilmEnds = c.media != nil && ((m["opening"] as? Bool) ?? false)
                    if m["captions"] != nil { warnings.append("\"\(label)\": the film's captions aren't brought over; make them again in the Media tab with Transcribe with Jämmer.") }
                case "iframe": c.media = (m["src"] as? String).map { .web(url: $0) }
                case "link": c.media = (m["url"] as? String).map { .link(url: $0) }
                case "terminal": c.media = .terminal(prompt: (m["prompt"] as? String) ?? "", showThinking: (m["showThinking"] as? Bool) ?? true, autoAdvance: (m["autoAdvance"] as? Bool) ?? true)
                case "poll": c.media = .poll(question: (m["question"] as? String) ?? "", options: (m["options"] as? [String]) ?? [])
                case "diagram": warnings.append("\"\(label)\": presenter-2's demo diagram isn't brought over; the slide keeps its title.")
                case let other?: warnings.append("\"\(label)\": the slide type \(other) isn't in Drömmer yet; the slide keeps its title and notes.")
                case nil: break
                }
            }
            for (code, value) in (s["translations"] as? [String: [String: Any]]) ?? [:] {
                guard TalkSettings.languages.contains(code) else {
                    warnings.append("\"\(label)\": the \(code) version is left out (Drömmer has English and Swedish).")
                    continue
                }
                c.translations[code] = SlideTranslation(title: value["title"] as? String, accent: value["accent"] as? String,
                                                        notes: value["notes"] as? [String], sourceText: value["sourceText"] as? String,
                                                        mediaDescription: value["mediaDescription"] as? String,
                                                        summary: value["contentSummary"] as? String, points: value["contentPoints"] as? [String],
                                                        question: value["question"] as? String, cue: value["cue"] as? String)
                if value["media"] != nil { warnings.append("\"\(label)\": its \(code) version has media of its own, which Drömmer doesn't have yet; the base media is used.") }
            }
            return c
        }

        for group in Self.grouped(doc["steps"] as? [[String: Any]] ?? []) {
            talk.slides.append(Slide(content: content(group.main), subslides: group.children.map { Subslide(content: content($0)) }))
        }
        return Result(talk: talk, media: media, warnings: warnings)
    }

    /// presenter-2 keeps steps flat; a subslide has `parentId`, or (in older imports) the same legacy slide as the
    /// main slide before it (presenter-2 `shared/editor.ts` `editorSteps`).
    static func grouped(_ steps: [[String: Any]]) -> [(main: [String: Any], children: [[String: Any]])] {
        var groups: [(main: [String: Any], children: [[String: Any]])] = []
        var mainIDs: [String: Int] = [:]
        for step in steps {
            let legacy = step["legacy"] as? [String: Any]
            if let parent = step["parentId"] as? String, let g = mainIDs[parent] {
                groups[g].children.append(step)
            } else if legacy?["subslide"] != nil, let last = groups.indices.last,
                      ((groups[last].main["legacy"] as? [String: Any])?["slide"] as? String) == legacy?["slide"] as? String {
                groups[last].children.append(step)
            } else {
                groups.append((step, []))
                if let id = step["id"] as? String { mainIDs[id] = groups.count - 1 }
            }
        }
        return groups
    }

    /// A registered media link as a file inside presenter-2's folder; nil when it isn't one or points outside.
    func file(for src: String) -> URL? {
        let parts = src.split(separator: "/").map(String.init)
        guard parts.count == 2, parts[1].range(of: "^[a-f0-9]{64}$", options: .regularExpression) != nil else { return nil }
        let url: URL
        switch parts[0] {
        case "media":
            guard let path = assets[parts[1]] else { return nil }
            url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : local.appending(path: "legacy").appending(path: path)
        case "editor-media":
            guard let file = editorMedia[parts[1]]?["file"] as? String else { return nil }
            url = local.appending(path: "editor-media").appending(path: file)
        default:
            return nil
        }
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        guard resolved.path.hasPrefix(root.resolvingSymlinksInPath().path + "/"), FileManager.default.fileExists(atPath: resolved.path) else { return nil }
        return resolved
    }
}
