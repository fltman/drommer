import DrommerCore
import Foundation
import Testing
@testable import DrommerSession

/// The presenting folder for a big talk (heavy point #3 of the 250-slide run): a few files at once, the rest in the
/// background, any jump placing its own first, and Continue after a crash finding everything again.
@MainActor
@Suite(.timeLimit(.minutes(1))) struct PresentingMediaTests {
    /// 250 slides with a picture each, saved in a package (tiny invented files, one per slide).
    struct Fixture {
        let root: URL, package: URL, folder: URL
        let talk: Talk
        var last: String { talk.assets.last!.file }

        init(slides: Int = 250) throws {
            root = FileManager.default.temporaryDirectory.appending(path: "drommer-presenting-\(UUID().uuidString)")
            package = root.appending(path: "Big.drommer/media")
            folder = root.appending(path: "Presenting/media")
            try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
            var assets: [MediaAsset] = [], list: [Slide] = []
            for i in 0..<slides {
                let file = String(format: "%032x.jpg", i)
                try Data("invented picture \(i)".utf8).write(to: package.appending(path: file))
                assets.append(MediaAsset(id: "m-\(i)", kind: .image, name: "p\(i)", file: file, bytes: 20, sha256: file))
                list.append(Slide(content: SlideContent(title: "Slide \(i + 1)", media: .image(asset: "m-\(i)"))))
            }
            var t = Talk(slides: list)
            t.assets = assets
            talk = t
        }

        var placed: Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []) }
        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    /// Holds the background copy until the test opens it: the copy waits on the opening itself (a continuation), not
    /// on a poll that swallowed cancellation.
    final class Gate: @unchecked Sendable {
        private let lock = NSLock()
        private var isOpen = false
        private var waiting: [CheckedContinuation<Void, Never>] = []
        func open() {
            let resume = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
                isOpen = true
                defer { waiting = [] }
                return waiting
            }
            resume.forEach { $0.resume() }
        }
        func wait() async {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                let now = lock.withLock { () -> Bool in
                    if isOpen { return true }
                    waiting.append(c)
                    return false
                }
                if now { c.resume() }
            }
        }
    }

    /// The background copy held at its start, as if the Mac were slow.
    static let held: @Sendable () async -> Void = { try? await Task.sleep(for: .seconds(3600)) }

    @Test func presentPlacesAFewAtOnceAndTheRestInTheBackground() async throws {
        let f = try Fixture()
        defer { f.remove() }
        let media = PresentingMedia(folder: f.folder)
        // The background copy waits until the first count is made (it could otherwise run ahead of it).
        let gate = Gate()
        media.pace = { await gate.wait() }
        var asked = 0
        media.start(f.talk, sources: [f.package], bytes: { _ in asked += 1; return nil })
        #expect(f.placed.count == 1 && asked == 0)   // the first step's file only; nothing read into memory
        gate.open()
        #expect(media.files.count == 250 && media.missing == 0)
        await media.waitForFill()
        #expect(f.placed == Set(f.talk.assets.map(\.file)))
        media.stop()
        #expect(!FileManager.default.fileExists(atPath: f.folder.path))
    }

    /// Jumping to the last slide right after Present, while the background copy is still at the start: the step's
    /// file is there before the stage draws it.
    @Test func aJumpPlacesItsStepFirst() async throws {
        let f = try Fixture()
        defer { f.remove() }
        let media = PresentingMedia(folder: f.folder)
        media.pace = Self.held
        media.start(f.talk, sources: [f.package], bytes: { _ in nil })
        defer { media.stop() }
        var s = Session(presenting: f.talk)
        #expect(!f.placed.contains(f.last))
        try s.apply(.goto(s.steps.count - 1))
        media.prepare(s)
        #expect(f.placed.contains(f.last))
        #expect(f.placed.count == 2)   // the first at once and this one: the background copy hasn't moved
        media.pace = {}
        try s.apply(.goto(100))
        let ahead = media.prepare(s)
        #expect(f.placed.contains(f.talk.assets[100].file))   // its own at once
        await ahead?.value                                    // the next two on another thread
        #expect(f.placed.isSuperset(of: [f.talk.assets[101].file, f.talk.assets[102].file]))
    }

    /// A crash after 1 of 250 files: Continue places the other 249 again from the package.
    @Test func continueAfterACrashFindsEveryFile() async throws {
        let f = try Fixture()
        defer { f.remove() }
        let before = PresentingMedia(folder: f.folder)
        before.pace = Self.held
        before.start(f.talk, sources: [f.package], bytes: { _ in nil })
        #expect(f.placed.count == 1)
        // The app is gone (the folder and the journal stay); the next launch continues at step 120.
        var s = Session(presenting: f.talk)
        try s.apply(.goto(120))
        let after = PresentingMedia(folder: f.folder)
        after.resume(f.talk, sources: [f.package], at: s)
        #expect(f.placed.contains(f.talk.assets[120].file))   // this step's at once
        #expect(after.missing == 0 && after.files.count == 250)
        await after.waitForFill()
        #expect(f.placed == Set(f.talk.assets.map(\.file)))
        after.stop()
        before.stop()
    }

    /// Continue when the package can't be reached any more (moved, deleted): what is in the folder shows, the rest is
    /// counted missing, as before.
    @Test func continueWithoutThePackageCountsWhatIsMissing() throws {
        let f = try Fixture(slides: 10)
        defer { f.remove() }
        let before = PresentingMedia(folder: f.folder)
        before.pace = Self.held
        before.start(f.talk, sources: [f.package], bytes: { _ in nil })
        let after = PresentingMedia(folder: f.folder)
        after.resume(f.talk, sources: [], at: Session(presenting: f.talk))
        #expect(after.missing == 9 && after.files.count == 1)
        before.stop()
    }

    /// Media added after the last save isn't in the package: written from its bytes, by the background copy's hand
    /// back to the main thread (only the first few files are even looked at when presenting starts).
    @Test func unsavedMediaIsWrittenFromItsBytes() async throws {
        let f = try Fixture(slides: 20)
        defer { f.remove() }
        try FileManager.default.removeItem(at: f.package.appending(path: f.last))   // added since the save
        let media = PresentingMedia(folder: f.folder)
        var asked: [String] = []
        media.start(f.talk, sources: [f.package], bytes: { asked.append($0); return Data("new".utf8) })
        defer { media.stop() }
        #expect(f.placed.count <= 20 && media.files.count == 20)
        await media.waitForFill()
        #expect(asked == [f.last])
        #expect(f.placed.count == 20 && media.missing == 0)
    }

    /// Found nowhere (not saved, and the document has no bytes for it either): counted missing, off the stage's list.
    @Test func mediaFoundNowhereIsCountedMissingAfterTheCopy() async throws {
        let f = try Fixture(slides: 10)
        defer { f.remove() }
        try FileManager.default.removeItem(at: f.package.appending(path: f.last))
        let media = PresentingMedia(folder: f.folder)
        media.start(f.talk, sources: [f.package], bytes: { _ in nil })
        defer { media.stop() }
        await media.waitForFill()
        #expect(media.missing == 1 && media.files.count == 9 && !f.placed.contains(f.last))
    }

    /// A jump places only its own step's files on this thread; the next steps' wait for the other thread, which tells
    /// when they are there.
    @Test func aJumpPlacesOnlyItsOwnStepAtOnce() async throws {
        let f = try Fixture(slides: 30)
        defer { f.remove() }
        let media = PresentingMedia(folder: f.folder)
        media.pace = Self.held
        media.start(f.talk, sources: [f.package], bytes: { _ in nil })
        defer { media.stop() }
        var s = Session(presenting: f.talk)
        try s.apply(.goto(20))
        media.prepare(s)
        #expect(f.placed.contains(f.talk.assets[20].file))
        #expect(!f.placed.contains(f.talk.assets[21].file) && !f.placed.contains(f.talk.assets[22].file))   // held: not yet
        media.pace = {}
        try s.apply(.goto(10))
        final class Heard: @unchecked Sendable { var files: [String] = [] }
        let heard = Heard()
        await media.prepare(s) { heard.files = $0 }?.value
        #expect(heard.files == [f.talk.assets[11].file, f.talk.assets[12].file])
    }

    /// Presenting starts without looking at every file: the first few are placed, nothing else is touched yet.
    @Test func startLooksOnlyAtTheFirstFiles() throws {
        let f = try Fixture()
        defer { f.remove() }
        let media = PresentingMedia(folder: f.folder)
        media.pace = Self.held
        media.start(f.talk, sources: [f.package], bytes: { _ in nil })
        defer { media.stop() }
        #expect(f.placed.count == 1 && media.files.count == 250 && media.missing == 0)
    }

    @Test func aLibrarySlideBringsItsMedia() throws {
        let f = try Fixture(slides: 2)
        defer { f.remove() }
        let library = f.root.appending(path: "Library/media")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try Data("library picture".utf8).write(to: library.appending(path: "lib.jpg"))
        let media = PresentingMedia(folder: f.folder)
        media.start(f.talk, sources: [f.package], bytes: { _ in nil })
        defer { media.stop() }
        media.addDetour([MediaAsset(id: "m-lib", kind: .image, name: "lib", file: "lib.jpg", bytes: 15, sha256: "lib")],
                        sources: [library], bytes: { _ in nil })
        #expect(media.files["m-lib"] == "lib.jpg" && f.placed.contains("lib.jpg"))
    }

    @Test func theJournalKeepsWhereThePackageIs() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drommer-journal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = Journal(folder: folder)
        #expect(journal.readSource() == nil)
        try journal.writeSource(Data("a bookmark".utf8))
        #expect(journal.readSource() == Data("a bookmark".utf8))
        try journal.clear()
        #expect(journal.readSource() == nil)
    }
}

/// Autosave while presenting waits; what AppKit needs never does (see AutosaveHold).
@Suite struct AutosaveHoldTests {
    let t0 = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func aTimedAutosaveWaitsWhileTheTalkMoves() {
        #expect(AutosaveHold.holds(presenting: true, lastStepChange: t0, now: t0 + 10, implicitlyCancellable: true))
        #expect(AutosaveHold.holds(presenting: true, lastStepChange: nil, now: t0, implicitlyCancellable: true))
        #expect(!AutosaveHold.holds(presenting: true, lastStepChange: t0, now: t0 + 60, implicitlyCancellable: true))   // a quiet minute
        #expect(!AutosaveHold.holds(presenting: false, lastStepChange: t0, now: t0 + 1, implicitlyCancellable: true))   // not presenting
    }

    @Test func anAutosaveAppKitNeedsIsNeverHeld() {
        // Closing, quitting, keeping a version: not cancellable, so never held, even mid-talk.
        #expect(!AutosaveHold.holds(presenting: true, lastStepChange: t0, now: t0 + 1, implicitlyCancellable: false))
    }
}
