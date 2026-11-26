import CryptoKit
import Foundation

/// The `.drommer` document package (PLAN §2.11):
///
///     Talk.drommer/
///       manifest.json    {"format": "drommer", "version": 1, "talk": {…}}
///       media/<file>     the talk's images and films
///
/// Versioned from the first day: a reader refuses a version newer than it knows, with words that say so.
public enum TalkPackage {
    public static let format = "drommer"
    public static let version = 1
    public static let manifestName = "manifest.json"
    public static let mediaFolder = "media"
    public static let fileExtension = "drommer"
    /// The exported type in Info.plist.
    public static let typeIdentifier = "com.brattoo.drommer.talk"

    public struct ReadError: Error, Equatable, CustomStringConvertible {
        public var message: String
        public var description: String { message }
    }

    public static func manifest(for talk: Talk) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let talkJSON = try JSONSerialization.jsonObject(with: encoder.encode(talk))
        return try JSONSerialization.data(withJSONObject: ["format": format, "version": version, "talk": talkJSON],
                                          options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    public static func talk(fromManifest data: Data) throws(ReadError) -> Talk {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw ReadError(message: "The talk's manifest isn't readable JSON.")
        }
        guard obj["format"] as? String == format else { throw ReadError(message: "This isn't a Drömmer talk.") }
        guard let v = obj["version"] as? Int else { throw ReadError(message: "The talk's manifest has no version.") }
        guard v <= version else {
            throw ReadError(message: "This talk was saved by a newer Drömmer (format \(v)); this one reads up to \(version).")
        }
        guard let talkObj = obj["talk"], let talkData = try? JSONSerialization.data(withJSONObject: talkObj) else {
            throw ReadError(message: "The talk's manifest has no talk.")
        }
        do {
            return try JSONDecoder().decode(Talk.self, from: talkData)
        } catch {
            throw ReadError(message: "The talk couldn't be read: \(error)")
        }
    }

    /// The package as a file wrapper. `media` maps file names inside `media/` to their wrappers; only files the
    /// talk's assets name are written, so media that no slide or asset uses any more is left behind on save.
    ///
    /// The media wrappers are handed on as they are, never copied: a wrapper read from the package that is being
    /// saved over (AppKit passes it as `originalContentsURL`) is then linked into the new package rather than read and
    /// written again, so a save after a small edit writes the manifest and new media only (PerfTests, 250 photos).
    /// Copying each file's bytes into a new wrapper, as phase 0 did, defeated that (6.1 s a save).
    public static func wrapper(for talk: Talk, media: [String: FileWrapper]) throws -> FileWrapper {
        var mediaChildren: [String: FileWrapper] = [:]
        for asset in talk.assets {
            guard let file = media[asset.file] else { continue }
            if file.preferredFilename != asset.file { file.preferredFilename = asset.file }
            mediaChildren[asset.file] = file
        }
        let manifestWrapper = FileWrapper(regularFileWithContents: try manifest(for: talk))
        manifestWrapper.preferredFilename = manifestName
        let mediaWrapper = FileWrapper(directoryWithFileWrappers: mediaChildren)
        mediaWrapper.preferredFilename = mediaFolder
        // FileWrapper finds an unchanged file in the old package by the file names along its path, and a new
        // directory wrapper has none, so without this every picture is written again (3.4 s for 250 photos; with
        // it, they are linked: see PerfTests).
        mediaWrapper.filename = mediaFolder
        return FileWrapper(directoryWithFileWrappers: [manifestName: manifestWrapper, mediaFolder: mediaWrapper])
    }

    /// A media file's wrapper, named where it is made (on the main thread), so a save on another thread never has to
    /// name it: `wrapper(for:media:)` then changes nothing in the wrappers it is given.
    public static func mediaWrapper(_ data: Data, file: String) -> FileWrapper {
        let w = FileWrapper(regularFileWithContents: data)
        w.preferredFilename = file
        return w
    }

    /// Writes a snapshot of a talk, on whatever thread it is called from (TalkDocument saves on another thread, so the
    /// window doesn't freeze while a new talk's media is written: 3.4–4.4 s for 250 photos). `ready` is called once
    /// the wrapper tree is made and before any bytes are written: AppKit's unblockUserInteraction goes there.
    public static func write(_ talk: Talk, media: [String: FileWrapper], to url: URL, originalContentsURL: URL?, ready: () -> Void) throws {
        let w = try wrapper(for: talk, media: media)
        ready()
        try w.write(to: url, options: [], originalContentsURL: originalContentsURL)
    }

    public static func read(_ wrapper: FileWrapper) throws(ReadError) -> (talk: Talk, media: [String: FileWrapper]) {
        guard wrapper.isDirectory, let children = wrapper.fileWrappers else { throw ReadError(message: "A Drömmer talk is a package (a folder).") }
        guard let data = children[manifestName]?.regularFileContents else { throw ReadError(message: "The talk has no manifest.json.") }
        let talk = try talk(fromManifest: data)
        let media = children[mediaFolder]?.fileWrappers ?? [:]
        for asset in talk.assets where media[asset.file] == nil {
            throw ReadError(message: "The talk's media file \(asset.file) is missing from the package.")
        }
        return (talk, media)
    }

    /// A new asset for these bytes. The file name is the content hash, so the same image added twice is one file.
    public static func asset(for data: Data, name: String) throws(EditError) -> MediaAsset {
        guard let (kind, ext) = MediaAsset.sniff(data) else {
            throw EditError("unsupported_media", "The bytes aren't an image (PNG, JPEG, HEIC, GIF, WebP, TIFF) or a film (MP4, MOV, M4V).")
        }
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return MediaAsset(id: "m-" + hash.prefix(16), kind: kind, name: clean.isEmpty ? "\(kind.rawValue).\(ext)" : String(clean.prefix(Limits.shortText)),
                          file: "\(hash.prefix(32)).\(ext)", bytes: Int64(data.count), sha256: hash)
    }
}
