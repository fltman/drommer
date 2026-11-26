import DrommerCore
import Foundation

/// The presenting folder: the frozen talk's media as files, so films play from disk and Continue finds them after a
/// crash. The 250-photo run wrote all 130 MB here, read into memory first, on the main thread before the presenter
/// opened (heavy point #3). Now:
///
/// - `start`: the first few files in the order the talk shows them, and every file the saved package doesn't have
///   (new media, from its bytes), are placed at once; the rest are copied from the package in the background (a clone
///   on APFS, so no bytes are read).
/// - `prepare`: before the stage draws a step, however it got there (the keys, the presenter's slide list, ⌘K, the
///   phone, an agent's goto, voice, an analysis), that step's files and the next ones' are placed at once. The
///   presentation controller calls it before every change of session.
/// - `resume`: Continue after a crash places again, from the package, whatever the background copy hadn't done; only
///   a file found nowhere counts as missing.
/// - `addDetour`: a library slide asked for by voice brings its media from the library.
@MainActor
public final class PresentingMedia {
    public let folder: URL
    /// Asset id → file name in `folder`, for every file the stage may ask for (some still being copied).
    public private(set) var files: [String: String] = [:]
    /// Media the talk names that was found nowhere (neither in the package nor in the document).
    public private(set) var missing = 0
    public private(set) var sources: [URL] = []
    private var bytes: (String) -> Data? = { _ in nil }
    private var fill: Task<Void, Never>?
    /// The next steps' files being placed for jumps; cancelled when presenting stops.
    private var aheadTasks: [Task<Void, Never>] = []
    /// Awaited before each background file; a test holds the copy at its start with it.
    public var pace: @Sendable () async -> Void = {}

    public init(folder: URL) { self.folder = folder }

    /// Presenting starts. `sources` are the saved package's media folder (empty for a talk never saved); `bytes`
    /// gives a file's bytes from the document, for media not saved yet.
    public func start(_ talk: Talk, sources: [URL], atOnce: Int = 1, bytes: @escaping (String) -> Data?) {
        stop()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.sources = sources
        self.bytes = bytes
        let byID = Dictionary(talk.assets.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        // Only the first few are placed (and looked for) now: checking all of them against the package on the main
        // thread took 67 ms for 250 photos on another volume. The background copy places the rest, and sends back
        // here any the package doesn't have (new media not saved yet), to be written from their bytes.
        var later: [String] = [], placedNow = 0
        for id in talk.assetIDsInShowingOrder {
            guard let asset = byID[id] else { continue }
            if placedNow >= atOnce {
                files[id] = asset.file
                later.append(asset.file)
            } else if place(asset.file) == .missing {
                missing += 1
            } else {
                files[id] = asset.file
                placedNow += 1
            }
        }
        fillInBackground(later)
    }

    /// Continue after a crash: the journal's talk and, when it can still be reached, its package. Files already in
    /// the folder stay; the session's step and the next ones are placed at once, the rest in the background.
    public func resume(_ talk: Talk, sources: [URL], at session: Session) {
        fill?.cancel()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.sources = sources
        bytes = { _ in nil }
        files = [:]
        missing = 0
        var later: [String] = []
        for asset in talk.assets {
            if FileManager.default.fileExists(atPath: folder.appending(path: asset.file).path) {
                files[asset.id] = asset.file
            } else if inSources(asset.file) {
                files[asset.id] = asset.file
                later.append(asset.file)
            } else {
                missing += 1
            }
        }
        prepare(session)
        fillInBackground(later)
    }

    /// Before the stage draws `session`'s step: its own files are placed now, on this thread (one stat each when they
    /// are there already); the next steps' files on another thread, and `placed` hears them once they are there (their
    /// pictures can then be decoded ahead). A jump right after Present copied three steps' files on the main thread
    /// while the background copy ran (prepare 316 ms in the A/B run); now it copies only its own.
    @discardableResult
    public func prepare(_ session: Session, ahead: Int = 2, placed: (@MainActor @Sendable ([String]) -> Void)? = nil) -> Task<Void, Never>? {
        let now = session.assetIDs(ahead: 0)
        for id in now { if let file = files[id] { place(file) } }
        let next = session.assetIDs(ahead: ahead).filter { !now.contains($0) }.compactMap { files[$0] }
        let waiting = next.filter { !FileManager.default.fileExists(atPath: folder.appending(path: $0).path) }
        guard !waiting.isEmpty else { placed?(next); return nil }
        let folder = folder, sources = sources, pace = pace
        aheadTasks.removeAll { $0.isCancelled }
        let task = Task.detached(priority: .userInitiated) { [weak self] in
            var notInPackage: [String] = []
            for file in waiting {
                await pace()
                if Task.isCancelled { return }
                if MediaFiles.place(file, in: folder, from: sources, data: { nil }) == .missing { notInPackage.append(file) }
            }
            await self?.placedAhead(notInPackage, all: next, placed: placed)
        }
        aheadTasks.append(task)
        if aheadTasks.count > 8 { aheadTasks.removeFirst(aheadTasks.count - 8) }
        return task
    }

    private func placedAhead(_ notInPackage: [String], all: [String], placed: (@MainActor @Sendable ([String]) -> Void)?) {
        placeFromBytes(notInPackage)
        placed?(all)
    }

    /// A library slide shown on top of the talk: its media from the library's folder (or its bytes).
    public func addDetour(_ assets: [MediaAsset], sources: [URL], bytes: (String) -> Data?) {
        for asset in assets where files[asset.id] == nil {
            if MediaFiles.place(asset.file, in: folder, from: sources, data: { bytes(asset.file) }) != .missing {
                files[asset.id] = asset.file
            }
        }
    }

    /// Presenting stops: the background copy ends and the folder goes.
    public func stop() {
        fill?.cancel()
        fill = nil
        for t in aheadTasks { t.cancel() }
        aheadTasks = []
        sources = []
        bytes = { _ in nil }
        files = [:]
        missing = 0
        try? FileManager.default.removeItem(at: folder)
    }

    /// Until the background copy has finished (tests; nothing in the app waits for it).
    public func waitForFill() async { await fill?.value }

    private func fillInBackground(_ later: [String]) {
        guard !later.isEmpty else { fill = nil; return }
        let folder = folder, sources = sources, pace = pace
        fill = Task.detached(priority: .utility) { [weak self] in
            var notInPackage: [String] = []
            for file in later {
                await pace()
                if Task.isCancelled { return }
                if MediaFiles.place(file, in: folder, from: sources, data: { nil }) == .missing { notInPackage.append(file) }
            }
            if !notInPackage.isEmpty, !Task.isCancelled { await self?.placeFromBytes(notInPackage) }
        }
    }

    /// Files the package didn't have: written from the document's bytes (here, on the main thread, where they are);
    /// a file found nowhere counts as missing and leaves the stage's list.
    private func placeFromBytes(_ files: [String]) {
        for file in files where place(file) == .missing {
            missing += 1
            for (id, f) in self.files where f == file { self.files[id] = nil }
        }
    }

    private func inSources(_ file: String) -> Bool {
        sources.contains { FileManager.default.fileExists(atPath: $0.appending(path: file).path) }
    }

    @discardableResult private func place(_ file: String) -> MediaFiles.Placed {
        let bytes = bytes
        return MediaFiles.place(file, in: folder, from: sources) { bytes(file) }
    }
}

/// Autosave while presenting (the A/B run: an autosave during a talk held the window 239 ms). A timed autosave (one
/// AppKit may cancel) waits while a talk is presented and moving, until Stop or until a minute has gone by without a
/// step change; the session journal covers a crash meanwhile. An autosave AppKit needs (closing, quitting, keeping a
/// version) is never held, and ⌘S always saves at once (it isn't an autosave).
public enum AutosaveHold {
    /// How long without a step change before a held autosave may go.
    public static let quiet: TimeInterval = 60

    public static func holds(presenting: Bool, lastStepChange: Date?, now: Date, implicitlyCancellable: Bool) -> Bool {
        guard implicitlyCancellable, presenting else { return false }
        guard let last = lastStepChange else { return true }
        return now.timeIntervalSince(last) < quiet
    }
}
