import Foundation

/// Puts a talk's media files in a folder for the stage (the Studio preview's cache, the presenting folder) without
/// reading them into memory when they are already on disk. Media files are named by their content (the first 32 hex
/// of their SHA-256, `TalkPackage.asset`), so a file of the same name in the saved package is the same bytes: it is
/// copied from there (on APFS a clone, so no bytes are written; on another volume a plain copy), and only a file found
/// nowhere (new media not saved yet) is written from its bytes. Each file lands under its final name in one rename, so
/// a reader never sees half a file. The folder isn't made here: a folder removed meanwhile (Stop Presenting) stays gone.
public enum MediaFiles {
    public enum Placed: Equatable, Sendable { case already, copied, written, missing }

    @discardableResult
    public static func place(_ file: String, in folder: URL, from sources: [URL], data: () -> Data?) -> Placed {
        let fm = FileManager.default
        guard isPlainName(file) else { return .missing }
        let target = folder.appending(path: file)
        if fm.fileExists(atPath: target.path) { return .already }
        let temp = folder.appending(path: ".\(UUID().uuidString)-\(file)")
        defer { try? fm.removeItem(at: temp) }
        for source in sources {
            let from = source.appending(path: file)
            guard fm.fileExists(atPath: from.path), (try? fm.copyItem(at: from, to: temp)) != nil else { continue }
            return land(temp, at: target) ? .copied : .missing
        }
        guard let bytes = data(), (try? bytes.write(to: temp)) != nil else { return .missing }
        return land(temp, at: target) ? .written : .missing
    }

    /// rename(2) replaces in one step; when another placement of the same file landed first, that is the same bytes.
    static func land(_ temp: URL, at target: URL) -> Bool {
        rename(temp.path, target.path) == 0 || FileManager.default.fileExists(atPath: target.path)
    }

    /// A media file's name is a plain name inside the folder: no path, not hidden.
    static func isPlainName(_ file: String) -> Bool { !file.isEmpty && !file.contains("/") && !file.hasPrefix(".") }
}

extension Talk {
    /// Every asset id, in the order the talk first shows them (slide by slide, subslides after their slide), then the
    /// ones no slide uses: the order the presenting folder is filled in, so the first steps' media is there first.
    public var assetIDsInShowingOrder: [String] {
        var seen = Set<String>()
        return (slides.flatMap(\.assetIDs) + assets.map(\.id)).filter { seen.insert($0).inserted }
    }
}
