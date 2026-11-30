import DrommerCore
import Foundation
import Testing
@testable import DrommerAgent

@MainActor
@Suite(.timeLimit(.minutes(1))) struct JobTests {
    /// A job has ended (done, failed or canceled) when it has left the running list; read() of a finished JSON job
    /// hands its result over once, so the wait watches the list, not the job.
    func ended(_ b: JobBoard, _ id: String) async throws { try await until { !b.running.contains { $0.id == id } } }

    final class Flag: @unchecked Sendable { var on = false }

    /// A job answers at once and never makes its caller wait for it (Glimmer's find, the-apps COMFORT 7b3c2e1: a time
    /// limit raced in a task group still waits for the job). Drömmer has no such race: start returns the id at once and
    /// the router answers 202 with the job as it stands. A job held past any limit reads "running", and done when let go.
    final class Held: @unchecked Sendable {
        var waiting: CheckedContinuation<Void, Never>?
        var released = false
        func release() { released = true; waiting?.resume(); waiting = nil }
    }

    @Test func aHeldJobAnswersRunningAtOnceAndIsDoneWhenReleased() async throws {
        let b = JobBoard()
        let held = Held()
        let started = Date()
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in
            if !held.released { await withCheckedContinuation { held.waiting = $0 } }
            return .json(["n": 1])
        }
        #expect(Date().timeIntervalSince(started) < 0.5, "start returns at once")
        try await until { held.waiting != nil }   // the job is at its gate
        #expect(["queued", "running"].contains(b.read(id)?["status"] as? String ?? ""), "held: still running, not waited for")
        #expect(b.running.map(\.id) == [id])
        held.release()
        try await ended(b, id)
        #expect(b.read(id)?["status"] as? String == "done")
    }

    @Test func aJsonResultComesOnceThenIsGone() async throws {
        let b = JobBoard()
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in .json(["n": 1]) }
        try await ended(b, id)
        let first = b.read(id)!
        #expect(first["status"] as? String == "done" && (first["result"] as? [String: Any])?["n"] as? Int == 1)
        let second = b.read(id)!["result"] as? [String: Any]
        #expect(second?["gone"] as? Bool == true && second?["why"] as? String == "fetched")
        #expect(b.running.isEmpty)
    }

    @Test func aFileIsFetchedOnce() async throws {
        let b = JobBoard()
        let id = b.start(kind: "pdf", label: "x") { _ throws(EditError) in .file(Data("%PDF".utf8), contentType: "application/pdf", name: "Talk.pdf") }
        try await ended(b, id)
        #expect((b.read(id)!["result"] as? [String: Any])?["file"] as? String == "/api/v1/jobs/\(id)/result")
        #expect(b.takeFile(id)?.data == Data("%PDF".utf8))
        #expect(b.takeFile(id) == nil)
    }

    @Test func anUnreadResultExpires() async throws {
        let b = JobBoard()
        var t = Date()
        b.now = { t }
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in .json(["n": 1]) }
        try await ended(b, id)
        t += 601
        #expect((b.read(id)!["result"] as? [String: Any])?["why"] as? String == "expired")
    }

    @Test func failuresCarryTheirCode() async throws {
        let b = JobBoard()
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in throw EditError("busy", "Jämmer is busy.") }
        try await ended(b, id)
        let d = b.read(id)!
        #expect(d["status"] as? String == "failed" && (d["error"] as? [String: Any])?["code"] as? String == "busy")
    }

    @Test func cancelingAPaidJobAfterItsRequestLeftSaysSo() async throws {
        let b = JobBoard()
        let left = Flag()
        let id = b.start(kind: "img", label: "x", paid: true) { h throws(EditError) in
            h.requestLeft()
            left.on = true
            try? await Task.sleep(for: .seconds(30))
            return .json([:])
        }
        try await until { left.on }   // the request has left
        #expect(b.running.map(\.id) == [id])
        #expect(b.cancel(id))
        #expect(!b.cancel(id), "already ended")
        let d = b.read(id)!
        #expect(d["status"] as? String == "canceled" && d["mayHaveBeenCharged"] as? Bool == true)
    }
}
