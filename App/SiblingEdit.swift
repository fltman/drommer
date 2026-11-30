import AppKit
import AVFoundation
import DrommerAgent
import DrommerCore

/// Edit in Glimmer / Edit in Flimmer (SIBLINGS §6, PLAN §2.9): the slide's picture or film is written as a working
/// copy, opened in the sibling (which sees it came from a sibling and opens it linked: ⌘S there saves back to the
/// same file), and watched; each save that decodes comes back as a new version of the slide's media, one undo step.
/// The original asset is never changed.
@MainActor
final class LinkedEdits {
    static let shared = LinkedEdits()

    final class Link {
        weak var document: TalkDocument?
        let slide: UUID
        let asset: String
        let url: URL
        let sibling: String
        var source: DispatchSourceFileSystemObject?
        var pending: DispatchWorkItem?
        var lastSHA: String

        init(document: TalkDocument, slide: UUID, asset: String, url: URL, sibling: String, sha: String) {
            self.document = document
            self.slide = slide
            self.asset = asset
            self.url = url
            self.sibling = sibling
            lastSHA = sha
        }
    }

    private var links: [Link] = []

    static func siblingName(_ slug: String) -> String { slug == "glimmer" ? "Glimmer" : "Flimmer" }

    /// The copy of the sibling to open (SIBLINGS §1): a running one of the same kind, else the newest installed. The
    /// bundle id is the one asked of NSRunningApplication and LaunchServices, never read from the copy's Info.plist;
    /// the version is read from it where the sandbox lets it, and is nil where it doesn't (Siblings.choose).
    static func siblingApp(_ slug: String) -> URL? {
        let id = Siblings.bundleID(slug, sameKindAs: Bundle.main.bundleIdentifier ?? "com.brattoo.drommer")
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.bundleURL { return running }
        let candidates = NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).map { url in
            let version = Bundle(url: url)?.infoDictionary?["CFBundleVersion"] as? String
            let built = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return Siblings.Candidate(url: url, version: version, inApplications: url.path.hasPrefix("/Applications/"), built: built)
        }
        return Siblings.choose(candidates, launchServicesDefault: NSWorkspace.shared.urlForApplication(withBundleIdentifier: id))?.url
    }

    func edit(_ document: TalkDocument, slide: UUID, in slug: String) {
        let name = Self.siblingName(slug)
        guard let content = document.model.talk.content(of: slide), let assetID = content.media?.assetID,
              let asset = document.model.talk.asset(assetID), let data = document.mediaData(file: asset.file) else { NSSound.beep(); return }
        guard let app = Self.siblingApp(slug) else { document.model.status = L10n.f("sibling.notInstalled", name); return }
        // The same picture handed over again brings the sibling's window forward, with its work kept.
        if let link = links.first(where: { $0.document === document && $0.slide == slide && $0.sibling == slug && FileManager.default.fileExists(atPath: $0.url.path) }) {
            open(link.url, with: app, document: document, name: name)
            return
        }
        do {
            let folder = URL.applicationSupportDirectory.appending(path: "Linked/\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: SafeName.file(asset.name, fallback: asset.file))
            try data.write(to: url)
            let link = Link(document: document, slide: slide, asset: assetID, url: url, sibling: slug, sha: asset.sha256)
            watch(link)
            links.append(link)
            open(url, with: app, document: document, name: name)
        } catch {
            document.model.status = L10n.f("status.refused", error.localizedDescription)
        }
    }

    private func open(_ url: URL, with app: URL, document: TalkDocument, name: String) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: config) { _, error in
            Task { @MainActor in
                document.model.status = error == nil ? L10n.f("sibling.opened", name) : L10n.f("sibling.couldntOpen", name)
            }
        }
    }

    /// In-place saves are writes to the same file; a pause of 0.5 s, then it must decode before it counts.
    private func watch(_ link: Link) {
        let fd = Darwin.open(link.url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .attrib, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self, weak link] in
            guard let self, let link else { return }
            MainActor.assumeIsolated {
                link.pending?.cancel()
                let work = DispatchWorkItem { [weak self, weak link] in
                    guard let self, let link else { return }
                    MainActor.assumeIsolated { self.changed(link) }
                }
                link.pending = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        link.source = source
    }

    private func changed(_ link: Link) {
        guard let document = link.document else { stop(link); return }
        guard let data = try? Data(contentsOf: link.url), let asset = try? TalkPackage.asset(for: data, name: link.url.lastPathComponent),
              asset.sha256 != link.lastSHA else { return }
        Task {
            guard await Self.decodes(data, kind: asset.kind) else { return }   // half-written, or not a picture/film
            link.lastSHA = asset.sha256
            document.takeVersion(data, asset: asset, on: link.slide, from: Self.siblingName(link.sibling))
        }
    }

    nonisolated static func decodes(_ data: Data, kind: MediaAsset.Kind) async -> Bool {
        switch kind {
        case .image: return NSImage(data: data)?.isValid == true
        case .video:
            let tmp = FileManager.default.temporaryDirectory.appending(path: "check-\(UUID().uuidString).mov")
            defer { try? FileManager.default.removeItem(at: tmp) }
            guard (try? data.write(to: tmp)) != nil else { return false }
            return (try? await AVURLAsset(url: tmp).load(.isPlayable)) == true
        }
    }

    private func stop(_ link: Link) {
        link.source?.cancel()
        links.removeAll { $0 === link }
    }
}

@MainActor
extension TalkDocument {
    /// A version back from a sibling: a new asset beside the old (never an overwrite), the slide shows it, one step.
    /// A film keeps the slide's autoplay and start label; its captions belong to the old film and stay there.
    func takeVersion(_ data: Data, asset: MediaAsset, on slide: UUID, from sibling: String) {
        guard let content = model.talk.content(of: slide) else { return }
        storeMedia(data, file: asset.file)
        var p = SlidePatch()
        switch (asset.kind, content.media) {
        case (.video, .video(_, let autoplay, let label)?): p.media = .some(.video(asset: asset.id, autoplay: autoplay, startLabel: label))
        case (.video, _): p.media = .some(.video(asset: asset.id, autoplay: true, startLabel: ""))
        case (.image, _): p.media = .some(.image(asset: asset.id))
        }
        if asset.kind == .video, content.captionTrack != nil { p.captionTrack = .some(nil) }
        let add: [TalkEdit] = model.talk.asset(asset.id) == nil ? [.addAsset(asset)] : []
        do {
            try apply(add + [.updateSlide(id: slide, patch: p)], actionName: L10n.f("undo.fromSibling", sibling), separate: true)
            model.receipt(L10n.f("sibling.cameBack", sibling))
        } catch {
            model.status = L10n.f("status.refused", error.message)
        }
    }
}
