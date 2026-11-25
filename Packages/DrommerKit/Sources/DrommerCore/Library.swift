import Foundation

/// A slide kept for reuse (PLAN §2.2): a self-contained copy with its subslides and the media they use. Placing it
/// in a talk makes the talk's own copy, with new ids and a link to where it came from, so changing the copy never
/// changes the library or another talk (EDITOR_AUDIT data model point 1).
public struct LibrarySlide: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// Changes whenever the library copy is saved again; a placed copy records the one it came from.
    public var revision: String
    public var savedAt: Date
    public var slide: Slide
    public var assets: [MediaAsset]

    public var title: String { slide.content.title }
    public var subslideCount: Int { slide.subslides.count }

    public init(id: UUID = UUID(), revision: String = UUID().uuidString, savedAt: Date = Date(), slide: Slide, assets: [MediaAsset]) {
        self.id = id
        self.revision = revision
        self.savedAt = savedAt
        self.slide = slide
        self.assets = assets
    }

    var searchText: String {
        ([slide.content.searchText] + slide.subslides.map(\.content.searchText)).joined(separator: " ")
    }
}

public struct Library: Codable, Equatable, Sendable {
    public static let version = 1
    public var version = Library.version
    public var slides: [LibrarySlide] = []

    public init(slides: [LibrarySlide] = []) { self.slides = slides }

    public func slide(_ id: UUID) -> LibrarySlide? { slides.first { $0.id == id } }

    /// A copy of a talk's slide or subslide for the library: new ids, the media it uses, no link back to the talk.
    /// A subslide becomes a slide of its own; `withSubslides: false` leaves a main slide's subslides behind.
    public static func entry(from talk: Talk, slide id: UUID, withSubslides: Bool = true, now: Date = Date()) throws(EditError) -> LibrarySlide {
        var slide: Slide
        switch talk.locate(id) {
        case .slide(let i):
            slide = talk.slides[i]
            if !withSubslides { slide.subslides = [] }
        case .subslide(let i, let j):
            slide = Slide(content: talk.slides[i].subslides[j].content)
        case nil:
            throw EditError("not_found", "No slide with id \(id).")
        }
        slide = slide.withNewIDs()
        slide.origin = nil
        let used = Set(slide.assetIDs)
        return LibrarySlide(savedAt: now, slide: slide, assets: talk.assets.filter { used.contains($0.id) })
    }

    /// The edits that place a library slide in a talk as the talk's own copy, and the copy's id. Media the talk
    /// doesn't have yet come first, so the caller copies those files into the talk's package (`newAssets`).
    public func placing(_ id: UUID, in talk: Talk, placement: Placement, newID: UUID = UUID()) throws(EditError) -> (edits: [TalkEdit], newAssets: [MediaAsset]) {
        guard let entry = slide(id) else { throw EditError("not_found", "No library slide with id \(id).") }
        var copy = entry.slide.withNewIDs()
        copy.id = newID
        copy.origin = SlideOrigin(librarySlide: entry.id, revision: entry.revision)
        let missing = entry.assets.filter { talk.asset($0.id) == nil }
        return (missing.map(TalkEdit.addAsset) + [.insertSlide(copy, placement: placement)], missing)
    }

    /// Library slides that match, best first; an empty query lists them all, newest first.
    public func search(_ query: String) -> [LibrarySlide] {
        if Search.words(query).isEmpty { return slides.sorted { $0.savedAt > $1.savedAt } }
        return slides.map { ($0, Search.score(query: query, in: $0.searchText)) }
            .filter { $0.1 > 0 }
            .sorted { ($0.1, $0.0.savedAt) > ($1.1, $1.0.savedAt) }
            .map(\.0)
    }
}

extension Slide {
    /// The same slide with fresh ids for itself and every subslide.
    public func withNewIDs() -> Slide {
        Slide(id: UUID(), origin: origin, content: content, subslides: subslides.map { Subslide(content: $0.content) })
    }

    /// Every asset the slide and its subslides use (media and background films).
    public var assetIDs: [String] {
        ([content] + subslides.map(\.content)).flatMap { [$0.media?.assetID, $0.backgroundFilm].compactMap { $0 } }
    }
}

/// The library on disk: `library.json` and a `media/` folder of files named by their content, in a folder the app
/// chooses (its container by default; Move Library… puts it elsewhere). Every write is atomic.
public struct LibraryStore: Sendable {
    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    var file: URL { folder.appending(path: "library.json") }
    public var mediaFolder: URL { folder.appending(path: "media") }

    public struct StoreError: Error, Equatable, CustomStringConvertible {
        public var message: String
        public var description: String { message }
    }

    public func load() throws(StoreError) -> Library {
        guard let data = try? Data(contentsOf: file) else { return Library() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let library = try? decoder.decode(Library.self, from: data) else {
            throw StoreError(message: "The slide library at \(file.path) can't be read; it is left as it is.")
        }
        guard library.version <= Library.version else {
            throw StoreError(message: "The slide library was saved by a newer Drömmer (version \(library.version)).")
        }
        return library
    }

    public func save(_ library: Library) throws {
        try FileManager.default.createDirectory(at: mediaFolder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: file, options: .atomic)
    }

    /// Stores a media file once (the name is its hash).
    public func store(_ data: Data, as fileName: String) throws {
        try FileManager.default.createDirectory(at: mediaFolder, withIntermediateDirectories: true)
        let url = mediaFolder.appending(path: fileName)
        if !FileManager.default.fileExists(atPath: url.path) { try data.write(to: url, options: .atomic) }
    }

    public func data(_ fileName: String) -> Data? {
        try? Data(contentsOf: mediaFolder.appending(path: fileName), options: .mappedIfSafe)
    }

    /// Removes media no library slide uses any more.
    public func sweep(_ library: Library) throws {
        let used = Set(library.slides.flatMap { $0.assets.map(\.file) })
        for name in (try? FileManager.default.contentsOfDirectory(atPath: mediaFolder.path)) ?? [] where !used.contains(name) {
            try FileManager.default.removeItem(at: mediaFolder.appending(path: name))
        }
    }
}
