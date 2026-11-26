import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Files dropped on the slide list, the slide or the empty Studio (COMFORT 48): while the files are dragged over it,
/// a target that can't use any of them shows the "not allowed" pointer and doesn't light up, so nothing is dropped
/// only to be refused after. The files are read from the drag pasteboard during the drag (as Jämmer's timeline does);
/// what a file really is still decides at the drop (`TalkPackage.asset(for:)` looks at its bytes), and a file it
/// can't use is counted in the footer as before.
struct MediaDrop: DropDelegate {
    let document: TalkDocument
    let target: TalkDocument.DropTarget
    var targeted: Binding<Bool>?

    /// The kinds the package takes (MediaAsset.sniff): pictures and films, by their extension during the drag.
    static let extensions: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "heif", "tif", "tiff", "webp", "mov", "mp4", "m4v"]

    /// The file URLs being dragged now (empty when the drag holds none).
    @MainActor static func draggedFiles() -> [URL] {
        NSPasteboard(name: .drag).readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    static func usable(_ urls: [URL]) -> Bool { urls.contains { extensions.contains($0.pathExtension.lowercased()) } }

    func validateDrop(info: DropInfo) -> Bool {
        MainActor.assumeIsolated { Self.usable(Self.draggedFiles()) }
    }

    func dropEntered(info: DropInfo) {
        let ok = validateDrop(info: info)
        targeted?.wrappedValue = ok
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: validateDrop(info: info) ? .copy : .forbidden)
    }

    func dropExited(info: DropInfo) { targeted?.wrappedValue = false }

    func performDrop(info: DropInfo) -> Bool {
        targeted?.wrappedValue = false
        let urls = MainActor.assumeIsolated { Self.draggedFiles() }
        guard Self.usable(urls) else { return false }
        let document = document, target = target
        MainActor.assumeIsolated { document.dropFiles(urls, as: target) }
        return true
    }
}

extension View {
    /// Pictures and films dropped from Finder (MediaDrop): the "not allowed" pointer for anything else.
    func mediaDrop(_ document: TalkDocument, as target: TalkDocument.DropTarget, targeted: Binding<Bool>? = nil) -> some View {
        onDrop(of: [.fileURL], delegate: MediaDrop(document: document, target: target, targeted: targeted))
    }
}
