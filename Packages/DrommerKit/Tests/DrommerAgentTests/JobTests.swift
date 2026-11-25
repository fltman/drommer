import DrommerCore
import Foundation
import Testing
@testable import DrommerAgent

@MainActor
@Suite struct JobTests {
    func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func aJsonResultComesOnceThenIsGone() async {
        let b = JobBoard()
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in .json(["n": 1]) }
        await settle()
        let first = b.read(id)!
        #expect(first["status"] as? String == "done" && (first["result"] as? [String: Any])?["n"] as? Int == 1)
        let second = b.read(id)!["result"] as? [String: Any]
        #expect(second?["gone"] as? Bool == true && second?["why"] as? String == "fetched")
        #expect(b.running.isEmpty)
    }

    @Test func aFileIsFetchedOnce() async {
        let b = JobBoard()
        let id = b.start(kind: "pdf", label: "x") { _ throws(EditError) in .file(Data("%PDF".utf8), contentType: "application/pdf", name: "Talk.pdf") }
        await settle()
        #expect((b.read(id)!["result"] as? [String: Any])?["file"] as? String == "/api/v1/jobs/\(id)/result")
        #expect(b.takeFile(id)?.data == Data("%PDF".utf8))
        #expect(b.takeFile(id) == nil)
    }

    @Test func anUnreadResultExpires() async {
        let b = JobBoard()
        var t = Date()
        b.now = { t }
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in .json(["n": 1]) }
        await settle()
        t += 601
        #expect((b.read(id)!["result"] as? [String: Any])?["why"] as? String == "expired")
    }

    @Test func failuresCarryTheirCode() async {
        let b = JobBoard()
        let id = b.start(kind: "t", label: "x") { _ throws(EditError) in throw EditError("busy", "Jämmer is busy.") }
        await settle()
        let d = b.read(id)!
        #expect(d["status"] as? String == "failed" && (d["error"] as? [String: Any])?["code"] as? String == "busy")
    }

    @Test func cancelingAPaidJobAfterItsRequestLeftSaysSo() async {
        let b = JobBoard()
        let id = b.start(kind: "img", label: "x", paid: true) { h throws(EditError) in
            h.requestLeft()
            try? await Task.sleep(for: .seconds(30))
            return .json([:])
        }
        await settle()
        #expect(b.running.map(\.id) == [id])
        #expect(b.cancel(id))
        #expect(!b.cancel(id), "already ended")
        let d = b.read(id)!
        #expect(d["status"] as? String == "canceled" && d["mayHaveBeenCharged"] as? Bool == true)
    }
}
