import Foundation

/// Pictures and films dropped on the Studio, as edits (COMFORT 22, 71). On the list, each file becomes a new main slide
/// after `after` (or at the end), titled by its file name with the title hidden. On a slide, the first file becomes its
/// media and the rest its subslides, right after it in presenting order (presenter-2: several files on a slide became
/// subslides, 2026-12-02): on a main slide before its own subslides, on a subslide after it. An asset the talk lacks is
/// added once. One list of edits, so the window makes it one undo step.
public enum MediaDropPlan {
    public enum Target: Equatable, Sendable {
        case onSlide(UUID)
        case newSlides(after: UUID?)
    }

    public struct File: Equatable, Sendable {
        public var asset: MediaAsset
        /// The file's name without its extension: a new slide's (hidden) title.
        public var title: String
        public init(asset: MediaAsset, title: String) { self.asset = asset; self.title = title }
    }

    /// The edits, and the ids of the slides it adds (to select them).
    public static func edits(_ files: [File], target: Target, in talk: Talk, newID: () -> UUID = { UUID() }) -> (edits: [TalkEdit], added: [UUID]) {
        var edits: [TalkEdit] = []
        var known = Set(talk.assets.map(\.id))
        var added: [UUID] = []
        func media(_ f: File) -> Media {
            f.asset.kind == .image ? .image(asset: f.asset.id) : .video(asset: f.asset.id, autoplay: true, startLabel: "")
        }
        func newSlide(_ f: File) -> SlidePatch {
            var p = SlidePatch()
            p.media = .some(media(f))
            p.title = f.title
            p.showTitle = false
            return p
        }
        for f in files where known.insert(f.asset.id).inserted { edits.append(.addAsset(f.asset)) }
        switch target {
        case .newSlides(let after):
            var place: Placement = after.map { .after($0) } ?? .end
            for f in files {
                let id = newID()
                edits.append(.addSlide(id: id, parent: nil, placement: place, patch: newSlide(f)))
                place = .after(id)
                added.append(id)
            }
        case .onSlide(let id):
            guard let first = files.first, let location = talk.locate(id) else { return ([], []) }
            var p = SlidePatch()
            p.media = .some(media(first))
            edits.append(.updateSlide(id: id, patch: p))
            let (parent, start): (UUID, Placement) = switch location {
            case .slide(let i): (talk.slides[i].id, talk.slides[i].subslides.first.map { .before($0.id) } ?? .end)
            case .subslide(let i, _): (talk.slides[i].id, .after(id))
            }
            var place = start
            for f in files.dropFirst() {
                let sub = newID()
                edits.append(.addSlide(id: sub, parent: parent, placement: place, patch: newSlide(f)))
                place = .after(sub)
                added.append(sub)
            }
        }
        return (edits, added)
    }
}
