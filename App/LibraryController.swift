import AppKit
import AVFoundation
import DrommerCore
import DrommerStage
import ImageIO
import Observation
import UniformTypeIdentifiers

/// The slide library (PLAN §2.2), kept in the app's container: `library.json` and its media, stored by content.
@MainActor
@Observable
final class LibraryController {
    static let shared = LibraryController()

    private(set) var library = Library()
    /// Why the library couldn't be read, if it couldn't (it is then left as it is, never overwritten).
    private(set) var failure: String?
    @ObservationIgnored let store: LibraryStore

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store = LibraryStore(folder: base.appending(path: "Library"))
        do {
            library = try store.load()
            // Media of slides an agent took out last time (kept for library_restore until Drömmer quit) goes now.
            try? store.sweep(library)
        } catch { failure = error.message }
    }

    /// Saves a copy of a talk's slide, with its media.
    func save(_ entry: LibrarySlide, from document: TalkDocument) throws(EditError) {
        guard failure == nil else { throw EditError("library_unreadable", failure ?? "") }
        do {
            for asset in entry.assets {
                guard let data = document.mediaData(file: asset.file) else { throw EditError("missing_media", "The talk's file \(asset.file) is missing.") }
                try store.store(data, as: asset.file)
            }
            var next = library
            next.slides.append(entry)
            try store.save(next)
            library = next
        } catch let e as EditError {
            throw e
        } catch {
            throw EditError("library_write", "The library couldn't be saved: \(error.localizedDescription)")
        }
    }

    /// Places a library slide in a talk as its own copy, as one undo step, with its media copied into the talk.
    func place(_ id: UUID, in document: TalkDocument, placement: Placement, newID: UUID = UUID(), separate: Bool) throws(EditError) {
        let (edits, newAssets) = try library.placing(id, in: document.model.talk, placement: placement, newID: newID)
        for asset in newAssets {
            guard let data = store.data(asset.file) else { throw EditError("missing_media", "The library's file \(asset.file) is missing.") }
            document.storeMedia(data, file: asset.file)
        }
        try document.apply(edits, actionName: L10n.t("op.slide_from_library"), separate: separate)
        document.model.selection = newID
    }

    /// Slides an agent took out since Drömmer started (`library_remove`): their media stays until Drömmer quits, so
    /// `library_restore` can put them back.
    @ObservationIgnored private var removedByAgent: [LibrarySlide] = []

    /// Removes a slide from the library, from the window after the person says so. Returns why it couldn't, if it
    /// couldn't (the window says it; a sweep that fails afterwards only leaves media for the next start).
    @discardableResult
    func remove(_ id: UUID) -> String? {
        var next = library
        next.slides.removeAll { $0.id == id }
        do {
            try store.save(next)
        } catch {
            return error.localizedDescription
        }
        library = next
        try? store.sweep(keeping(next))
        return nil
    }

    /// The library plus what an agent may still put back, so a sweep keeps that media.
    private func keeping(_ lib: Library) -> Library {
        var all = lib
        all.slides += removedByAgent
        return all
    }

    /// An agent's removal (`DELETE /api/v1/library/{id}`): the media is kept for `restore` until Drömmer quits.
    func removeForAgent(_ id: UUID) throws(EditError) -> LibrarySlide {
        guard failure == nil else { throw EditError("library_unreadable", failure ?? "") }
        guard let entry = library.slide(id) else { throw EditError("not_found", "No library slide with id \(id.uuidString).") }
        var next = library
        next.slides.removeAll { $0.id == id }
        do { try store.save(next) } catch { throw EditError("library_write", "The library couldn't be saved: \(error.localizedDescription)") }
        library = next
        removedByAgent.append(entry)
        return entry
    }

    func restoreForAgent(_ id: UUID) throws(EditError) -> LibrarySlide {
        guard let entry = removedByAgent.first(where: { $0.id == id }) else {
            throw EditError("not_found", "Nothing with id \(id.uuidString) was taken out of the library since Drömmer started.")
        }
        var next = library
        next.slides.append(entry)
        do { try store.save(next) } catch { throw EditError("library_write", "The library couldn't be saved: \(error.localizedDescription)") }
        library = next
        removedByAgent.removeAll { $0.id == id }
        return entry
    }

    func imageURL(for entry: LibrarySlide) -> URL? {
        guard case .image(let id) = entry.slide.content.media, let a = entry.assets.first(where: { $0.id == id }) else { return nil }
        return store.mediaFolder.appending(path: a.file)
    }
}

/// The audience handout's pictures, made on this Mac: images scaled to at most 1600 × 900, a still from each film,
/// QR codes from Core Image (presenter-2 `handout.ts`).
@MainActor
enum HandoutRenderer {
    static func html(for document: TalkDocument, options: Handout.Options) -> (html: String, omitted: Int) {
        Handout.html(talk: document.model.talk, options: options,
                     image: { asset in document.mediaData(file: asset.file).flatMap { scaled($0) } },
                     still: { asset in document.mediaURL(for: asset.id).flatMap { still($0) } },
                     qr: { url in QRImage.make(url).flatMap { png($0) } })
    }

    static func scaled(_ data: Data) -> Handout.Picture? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1600,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return jpeg(image)
    }

    /// A still one second into the film. The generator answers on its own queue, so waiting here (at most five
    /// seconds) doesn't hold up its answer.
    static func still(_ url: URL) -> Handout.Picture? {
        let gen = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        gen.appliesPreferredTrackTransform = true
        gen.maximumSize = CGSize(width: 1600, height: 900)
        final class Box: @unchecked Sendable { var image: CGImage? }
        let box = Box()
        let done = DispatchSemaphore(value: 0)
        gen.generateCGImageAsynchronously(for: CMTime(seconds: 1, preferredTimescale: 600)) { image, _, _ in
            box.image = image
            done.signal()
        }
        guard done.wait(timeout: .now() + 5) == .success, let image = box.image else { return nil }
        return jpeg(image)
    }

    static func jpeg(_ image: CGImage) -> Handout.Picture? {
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return ("image/jpeg", out as Data)
    }

    static func png(_ image: NSImage) -> Handout.Picture? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let data = rep.representation(using: .png, properties: [:]) else { return nil }
        return ("image/png", data)
    }
}
