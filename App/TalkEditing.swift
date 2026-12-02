import AppKit
import DrommerCore
import SwiftUI
import UniformTypeIdentifiers

/// Slides on the pasteboard: the slides, whether they were subslides, and the media they use (so they paste into
/// another talk complete). Its type is declared in Info.plist.
struct SlideClip: Codable {
    static let type = UTType(exportedAs: "com.brattoo.drommer.slides")
    var slides: [Slide]
    /// Every item was a subslide: pasting next to a subslide keeps them subslides.
    var subslides: Bool
    var assets: [MediaAsset]
    var media: [String: Data]
}

@MainActor
extension TalkDocument {
    // MARK: Moving by dragging

    /// A drag in the list (flat rows): main slides move among main slides with their subslides; a subslide lands under
    /// the main slide above the gap (or becomes a main slide at the top). One step for the whole drag (COMFORT 32).
    func moveRows(_ source: IndexSet, to destination: Int, rows: [Row]) {
        let moving = source.sorted().map { rows[$0] }
        let movingIDs = Set(moving.map(\.id))
        // A subslide dragged along with its own main slide just comes with it.
        let movers = moving.filter { r in r.parent.map { !movingIDs.contains($0) } ?? true }
        let above = rows[..<destination].last { !movingIDs.contains($0.id) && !($0.parent.map(movingIDs.contains) ?? false) }
        let below = rows[destination...].first { !movingIDs.contains($0.id) && !($0.parent.map(movingIDs.contains) ?? false) }
        var talk = model.talk
        var edits: [TalkEdit] = []
        do throws(EditError) {
            var lastMain: UUID?, lastSub: UUID?
            for r in movers {
                let edit: TalkEdit
                if r.parent == nil {
                    // Main slides: before the next main slide below the gap, else after the last main slide moved.
                    let anchor: Placement
                    if let last = lastMain { anchor = .after(last) }
                    else if let b = below { anchor = b.parent == nil ? .before(b.id) : (talk.slides.firstIndex { $0.id == b.parent }.flatMap { i in i + 1 < talk.slides.count ? Placement.before(talk.slides[i + 1].id) : nil } ?? .end) }
                    else { anchor = .end }
                    edit = .moveSlide(id: r.id, parent: nil, placement: anchor)
                    lastMain = r.id
                } else if let a = above {
                    let parent = a.parent ?? a.id
                    let anchor: Placement = lastSub.map { .after($0) } ?? (a.parent == nil ? (talk.slides.first { $0.id == parent }?.subslides.first.map { .before($0.id) } ?? .end) : .after(a.id))
                    edit = .moveSlide(id: r.id, parent: parent, placement: anchor)
                    lastSub = r.id
                } else {
                    edit = .moveSlide(id: r.id, parent: nil, placement: talk.slides.first.map { .before($0.id) } ?? .end)
                }
                talk = try talk.applying(edit)
                edits.append(edit)
            }
            try apply(edits, actionName: L10n.t("op.slide_move"), separate: false)
        } catch {
            NSSound.beep()
            model.status = L10n.f("status.refused", error.message)
        }
    }

    // MARK: Cut, Copy, Paste

    func clip(of ids: Set<UUID>) -> SlideClip? {
        let talk = model.talk
        let ordered = ordered(ids, in: talk)
        guard !ordered.isEmpty else { return nil }
        var slides: [Slide] = []
        var allSubs = true
        for id in ordered {
            switch talk.locate(id) {
            case .slide(let i): slides.append(talk.slides[i]); allSubs = false
            case .subslide(let i, let j):
                // A subslide whose main slide is copied too is already in it.
                if !ids.contains(talk.slides[i].id) { slides.append(Slide(id: talk.slides[i].subslides[j].id, content: talk.slides[i].subslides[j].content)) }
            case nil: break
            }
        }
        let used = Set(slides.flatMap(\.assetIDs))
        let assets = talk.assets.filter { used.contains($0.id) }
        var media: [String: Data] = [:]
        for a in assets { media[a.file] = mediaData(file: a.file) }
        return SlideClip(slides: slides, subslides: allSubs, assets: assets, media: media)
    }

    func copySelection() -> [NSItemProvider] {
        guard let c = clip(of: model.selected), let data = try? JSONEncoder().encode(c) else { return [] }
        let p = NSItemProvider()
        p.registerDataRepresentation(forTypeIdentifier: SlideClip.type.identifier, visibility: .ownProcess) { done in done(data, nil); return nil }
        return [p]
    }

    func cutSelection() -> [NSItemProvider] {
        let providers = copySelection()
        if !providers.isEmpty { perform("slide.delete") }
        return providers
    }

    func paste(_ providers: [NSItemProvider]) {
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(SlideClip.type.identifier) }) {
            p.loadDataRepresentation(forTypeIdentifier: SlideClip.type.identifier) { data, _ in
                guard let data, let clip = try? JSONDecoder().decode(SlideClip.self, from: data) else { return }
                Task { @MainActor in self.pasteClip(clip) }
            }
        } else {
            // Files from Finder become new slides.
            for p in providers where p.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in self.dropFiles([url], as: .newSlides) }
                }
            }
        }
    }

    /// Whether the pasteboard holds slides or files that Paste Here can take.
    var canPasteHere: Bool {
        NSPasteboard.general.availableType(from: [NSPasteboard.PasteboardType(SlideClip.type.identifier), .fileURL]) != nil
    }

    /// Paste Here on the empty part of the slide list: what was copied goes at the end of the talk, as main slides.
    func pasteHere() {
        let pb = NSPasteboard.general
        if let data = pb.data(forType: NSPasteboard.PasteboardType(SlideClip.type.identifier)),
           var clip = try? JSONDecoder().decode(SlideClip.self, from: data) {
            clip.subslides = false
            model.selected = []
            pasteClip(clip)
        } else if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            model.selected = []
            dropFiles(urls, as: .newSlides)
        } else {
            NSSound.beep()
        }
    }

    /// Pastes after the selection, with new ids and any media the talk lacks; one step.
    func pasteClip(_ clip: SlideClip) {
        let talk = model.talk
        var edits: [TalkEdit] = []
        for a in clip.assets where talk.asset(a.id) == nil {
            guard let data = clip.media[a.file] else { continue }
            storeMedia(data, file: a.file)
            edits.append(.addAsset(a))
        }
        var newIDs: [UUID] = []
        let location = model.selection.flatMap(talk.locate)
        if clip.subslides, let location {
            let (parent, start): (UUID, Placement) = switch location {
            case .slide(let i): (talk.slides[i].id, .end)
            case .subslide(let i, let j): (talk.slides[i].id, .after(talk.slides[i].subslides[j].id))
            }
            var place = start
            for s in clip.slides {
                let id = UUID()
                edits.append(.addSlide(id: id, parent: parent, placement: place, patch: SlidePatch.whole(s.content)))
                for (lang, t) in s.content.translations { edits.append(.setTranslation(id: id, language: lang, translation: t)) }
                place = .after(id)
                newIDs.append(id)
            }
        } else {
            let anchor: UUID? = switch location {
            case .slide(let i), .subslide(let i, _): talk.slides[i].id
            case nil: nil
            }
            var place: Placement = anchor.map { .after($0) } ?? .end
            for s in clip.slides {
                let fresh = s.withNewIDs()
                edits.append(.insertSlide(fresh, placement: place))
                place = .after(fresh.id)
                newIDs.append(fresh.id)
            }
        }
        do {
            try apply(edits, actionName: L10n.t("undo.paste"), separate: false)
            model.selected = Set(newIDs)
        } catch {
            NSSound.beep()
            model.status = L10n.f("status.refused", error.message)
        }
    }

    // MARK: Dropping files

    enum DropTarget { case onSlide(UUID), newSlides }

    /// Image and film files dropped on the canvas become that slide's media; dropped on the list, each becomes a new
    /// slide after the selection. One step either way; a file that isn't an image or film is said (COMFORT 22, 71).
    func dropFiles(_ urls: [URL], as target: DropTarget) {
        var edits: [TalkEdit] = []
        var talk = model.talk
        var refused = 0
        var newIDs: [UUID] = []
        let anchor: UUID? = model.selection.flatMap(talk.locate).map { l in switch l { case .slide(let i), .subslide(let i, _): talk.slides[i].id } }
        var place: Placement = anchor.map { .after($0) } ?? .end
        for url in urls {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe), let asset = try? TalkPackage.asset(for: data, name: url.lastPathComponent) else { refused += 1; continue }
            storeMedia(data, file: asset.file)
            if talk.asset(asset.id) == nil { edits.append(.addAsset(asset)); talk.assets.append(asset) }
            let media: Media = asset.kind == .image ? .image(asset: asset.id) : .video(asset: asset.id, autoplay: true, startLabel: "")
            var p = SlidePatch()
            p.media = .some(media)
            switch target {
            case .onSlide(let id):
                edits.append(.updateSlide(id: id, patch: p))
            case .newSlides:
                let id = UUID()
                p.title = url.deletingPathExtension().lastPathComponent
                p.showTitle = false
                edits.append(.addSlide(id: id, parent: nil, placement: place, patch: p))
                place = .after(id)
                newIDs.append(id)
            }
            if case .onSlide = target { break }
        }
        if refused > 0 { model.status = L10n.count("status.notMedia", refused) }
        guard !edits.isEmpty else { NSSound.beep(); return }
        do {
            try apply(edits, actionName: L10n.t(newIDs.isEmpty ? "undo.chooseImage" : "op.slide_add"), separate: false)
            if !newIDs.isEmpty { model.selected = Set(newIDs) }
        } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }
}

extension SlidePatch {
    /// Every field of a slide, for making a copy of it.
    static func whole(_ c: SlideContent) -> SlidePatch {
        var p = SlidePatch()
        p.title = c.title; p.accent = c.accent; p.showTitle = c.showTitle; p.enabled = c.enabled; p.media = .some(c.media); p.qr = .some(c.qr)
        p.fullscreenMedia = c.fullscreenMedia; p.backgroundFilm = .some(c.backgroundFilm); p.videoBackdrop = c.videoBackdrop
        p.nextWhenFilmEnds = c.nextWhenFilmEnds
        p.transition = .some(c.transition); p.notes = c.notes; p.sourceText = c.sourceText; p.sourceURL = c.sourceURL
        p.mediaDescription = c.mediaDescription; p.summary = c.summary; p.points = c.points; p.question = c.question; p.cue = c.cue; p.keywords = c.keywords
        return p
    }
}
