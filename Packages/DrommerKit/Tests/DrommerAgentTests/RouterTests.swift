import DrommerCore
import DrommerSession
import DrommerAI
import Foundation
import Testing
@testable import DrommerAgent

let tinyPNG = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!

@MainActor
final class FakeDocument: AgentDocument {
    let agentID = UUID().uuidString
    var agentName: String
    var talk = Talk()
    var media: [String: Data] = [:]
    var undoStack: [(name: String, talk: Talk)] = []
    var redoStack: [(name: String, talk: Talk)] = []
    var requesters: [String?] = []
    var hasUnsavedChanges: Bool { !undoStack.isEmpty }

    init(name: String) { agentName = name }

    func apply(_ edits: [TalkEdit], actionName: String, requestedBy: String?) throws(EditError) {
        let next = try talk.applying(edits)
        undoStack.append((actionName, talk))
        redoStack = []
        talk = next
        requesters.append(requestedBy)
    }

    func undoLast() -> String? {
        guard let last = undoStack.popLast() else { return nil }
        redoStack.append((last.name, talk))
        talk = last.talk
        return last.name
    }

    func redoLast() -> String? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append((next.name, talk))
        talk = next.talk
        return next.name
    }

    func mediaBytes(_ assetID: String) -> Data? { talk.asset(assetID).flatMap { media[$0.file] } }

    func addMedia(_ data: Data, name: String, requestedBy: String?) throws(EditError) -> MediaAsset {
        let asset = try TalkPackage.asset(for: data, name: name)
        if talk.asset(asset.id) == nil { try apply([.addAsset(asset)], actionName: "Add Media", requestedBy: requestedBy) }
        media[asset.file] = data
        return asset
    }
}

@MainActor
final class FakeHost: AgentHost {
    var debugStatus: [String: Any]?
    var debugActions: [String: (AgentDocument?) -> [String: Any]] = [:]
    func debugAction(_ name: String, document: AgentDocument?) -> [String: Any]? { debugActions[name]?(document) }
    var installedRequirements: [String: Bool] = ["apple-speech-en-US": true]
    let appVersion = "0.1.0"
    let bundleID = "com.brattoo.drommer.debug"
    let processID: Int32 = 4242
    var docs: [FakeDocument] = []
    var openDocuments: [AgentDocument] { docs }
    var frontmostDocumentID: String? { docs.first?.agentID }
    func createDocument(name: String?, requestedBy: String?) -> AgentDocument {
        let d = FakeDocument(name: name ?? "Untitled")
        docs.insert(d, at: 0)
        return d
    }
    func actionName(for operations: [String]) -> String { operations.count == 1 ? operations[0] : "Changes by Agent" }

    var session: Session?
    var allowAgentControl = false
    var presentation: PresentationInfo? {
        session.map { s in
            PresentationInfo(documentName: "Invented", step: s.state.step, count: s.steps.count, held: s.state.held, blackout: s.state.blackout,
                             timer: 0, current: s.currentContent?.title ?? "", next: nil, videoWaiting: s.videoWaiting, videoPlaying: s.videoPlaying,
                             allowAgentControl: allowAgentControl, epoch: s.state.epoch, version: s.state.version)
        }
    }
    func presentationCommand(_ command: SessionCommand, id: String?, requestedBy: String?) throws(SessionError) -> Bool {
        guard allowAgentControl, session != nil else { throw SessionError("refused", "refused") }
        return try session!.apply(command, id: id)
    }

    var library = Library()
    var libraryMedia: [String: Data] = [:]
    func saveToLibrary(_ entry: LibrarySlide, from document: AgentDocument) throws(EditError) {
        for a in entry.assets { libraryMedia[a.file] = (document as? FakeDocument)?.media[a.file] }
        library.slides.append(entry)
    }
    var removed: [LibrarySlide] = []
    func removeFromLibrary(_ id: UUID) throws(EditError) -> LibrarySlide {
        guard let e = library.slide(id) else { throw EditError("not_found", "No library slide with id \(id).") }
        library.slides.removeAll { $0.id == id }
        removed.append(e)
        return e
    }
    func restoreToLibrary(_ id: UUID) throws(EditError) -> LibrarySlide {
        guard let e = removed.first(where: { $0.id == id }) else { throw EditError("not_found", "Nothing removed with id \(id) since Drömmer started.") }
        removed.removeAll { $0.id == id }
        library.slides.append(e)
        return e
    }
    func placeFromLibrary(_ id: UUID, in document: AgentDocument, placement: Placement, newID: UUID, requestedBy: String?) throws(EditError) {
        let (edits, newAssets) = try library.placing(id, in: document.talk, placement: placement, newID: newID)
        for a in newAssets { (document as? FakeDocument)?.media[a.file] = libraryMedia[a.file] }
        try document.apply(edits, actionName: "Add Slide from Library", requestedBy: requestedBy)
    }
    let jobs = JobBoard()
    // Paid image work: a stub, never a real service, never a key.
    var hasPaidImageKey = true
    var describeRefusal: String?
    func paidService(generate: Bool) -> (name: String, keySaved: Bool, refusal: String?) { ("OpenRouter", hasPaidImageKey, generate ? nil : describeRefusal) }
    var providerKeys: [String: Any] = ["openrouter": ["name": "OpenRouter", "saved": true, "serves": ["image", "text"], "triedWithRealCall": true, "usedForText": true],
                                       "berget": ["name": "Berget AI", "saved": false, "serves": ["text"], "triedWithRealCall": false, "usedForText": false]]
    var paidCalls: [String] = []
    var holdPaid = false
    func generateImage(_ document: AgentDocument, slide: UUID, prompt: String, fromCurrent: Bool, handle: JobBoard.Handle) async throws(EditError) -> MediaAsset {
        handle.requestLeft()
        paidCalls.append("generate:\(prompt)")
        if holdPaid { try? await Task.sleep(for: .seconds(30)) }
        if Task.isCancelled { throw EditError("canceled", "Stopped.") }
        let asset = try document.addMedia(tinyPNG, name: "generated.png", requestedBy: "test")
        var patch = SlidePatch(); patch.media = .some(.image(asset: asset.id))
        try document.apply([.updateSlide(id: slide, patch: patch)], actionName: "Generate Image", requestedBy: "test")
        return asset
    }
    func describeImage(_ document: AgentDocument, slide: UUID, handle: JobBoard.Handle) async throws(EditError) -> String {
        handle.requestLeft()
        paidCalls.append("describe")
        var patch = SlidePatch(); patch.mediaDescription = "A dot."
        try document.apply([.updateSlide(id: slide, patch: patch)], actionName: "Describe", requestedBy: "test")
        return "A dot."
    }
    var transcription: Result<CaptionSet, EditError> = .success(CaptionSet(language: "sv", engine: "pianissimo-sv", cues: [
        Cue(start: 0, end: 1.2004, text: "Välkomna allihop."), Cue(start: 1.2, end: 2.5, text: "Det här är påhittat.")]))
    func transcribeFilm(_ document: AgentDocument, asset: String, language: String, engine: String,
                        progress: @escaping @MainActor (Double) -> Void) async throws(EditError) -> CaptionSet {
        progress(0.5)
        return try transcription.get()
    }
    var pdfGate: CheckedContinuation<Void, Never>?
    var holdPDF = false
    var pdfReturned = false
    func handoutPDF(_ document: AgentDocument, options: Handout.Options) async throws(EditError) -> Data {
        defer { pdfReturned = true }
        if holdPDF { await withCheckedContinuation { pdfGate = $0 } }
        if Task.isCancelled { throw EditError("canceled", "Stopped.") }
        return Data("%PDF-1.7 \(document.talk.slides.count) slides".utf8)
    }
    func handout(_ document: AgentDocument, options: Handout.Options) -> (html: String, omitted: Int) {
        Handout.html(talk: document.talk, options: options, image: { _ in nil }, still: { _ in nil }, qr: { _ in nil })
    }
}

@MainActor
struct Client {
    let host = FakeHost()
    let port: UInt16 = 9004

    /// A job has ended when it has left /api/v1/status's running jobs (reading the job itself would hand a finished
    /// result over once). Waits for that, with the suite's time limit as the only ceiling.
    func ended(_ job: String) async throws {
        try await until { !((call("GET", "/api/v1/status").object?["jobs"] as? [[String: Any]]) ?? []).contains { $0["id"] as? String == job } }
    }

    func call(_ method: String, _ path: String, json: Any? = nil, body: Data? = nil, headers: [String: String] = [:]) -> AgentAPI.Response {
        var h = ["host": "127.0.0.1:9004", "x-drommer-agent": "1"]
        h.merge(headers) { $1 }
        var data = body ?? Data()
        if let json { data = try! JSONSerialization.data(withJSONObject: json); h["content-type"] = "application/json" }
        let parts = path.split(separator: "?", maxSplits: 1)
        var query: [String: String] = [:]
        if parts.count > 1 { for kv in parts[1].split(separator: "&") { let p = kv.split(separator: "="); query[String(p[0])] = p.count > 1 ? String(p[1]) : "" } }
        let r = AgentAPI.Request(method: method, path: String(parts[0]), query: query, headers: h, body: data)
        if let refusal = AgentAPI.check(r, port: port) { return .error(refusal) }
        return AgentRouter.route(r, port: port, host: host)
    }

    func newTalk() -> String {
        call("POST", "/api/v1/documents", json: ["name": "Invented"]).object!["document"].flatMap { ($0 as? [String: Any])?["id"] as? String }!
    }
}

@MainActor
@Suite(.timeLimit(.minutes(1))) struct RouterTests {
    @Test func securityRules() {
        let ok = AgentAPI.Request(method: "POST", path: "/api/v1/documents", headers: ["host": "127.0.0.1:9004", "x-drommer-agent": "1"])
        #expect(AgentAPI.check(ok, port: 9004) == nil)
        var r = ok; r.headers["host"] = "evil.example:9004"
        #expect(AgentAPI.check(r, port: 9004)?.status == 403)
        r = ok; r.headers["origin"] = "https://evil.example"
        #expect(AgentAPI.check(r, port: 9004)?.status == 403)
        r = ok; r.headers["x-drommer-agent"] = nil
        #expect(AgentAPI.check(r, port: 9004)?.status == 403)
        r.method = "GET"
        #expect(AgentAPI.check(r, port: 9004) == nil)
    }

    @Test func parsesARequestInPieces() {
        let raw = "POST /api/v1/documents?name=A%20talk HTTP/1.1\r\nHost: 127.0.0.1:9004\r\nContent-Length: 2\r\n\r\n{}"
        #expect(AgentAPI.parse(Data(raw.utf8).dropLast(1)) == .incomplete)
        guard case .request(let r) = AgentAPI.parse(Data(raw.utf8)) else { Issue.record("not parsed"); return }
        #expect(r.query["name"] == "A talk" && r.body == Data("{}".utf8) && r.headers["host"] == "127.0.0.1:9004")
    }

    @Test func statusSaysWhoItIs() {
        let c = Client()
        let s = c.call("GET", "/api/v1/status").object!
        let app = s["app"] as! [String: Any]
        #expect(app["name"] as? String == "Drommer" && app["bundleID"] as? String == "com.brattoo.drommer.debug")
        #expect(s["port"] as? Int == 9004 && s["pid"] as? Int == 4242)
        #expect(s["debug"] == nil)   // only a Debug build's hitch meter adds it
    }

    /// A Debug build's test hook answers; without one (Release) the route is a plain 404.
    @Test func debugActionsOnlyWhereTheBuildHasThem() {
        let c = Client()
        let id = c.newTalk()
        #expect(c.call("POST", "/api/v1/debug/save-to-container", json: ["document": id]).status == 404)
        var seen: String?
        c.host.debugActions["save-to-container"] = { doc in seen = doc?.agentID; return ["saving": "first-write.drommer"] }
        let r = c.call("POST", "/api/v1/debug/save-to-container", json: ["document": id])
        #expect(r.status == 200 && r.object?["saving"] as? String == "first-write.drommer" && seen == id)
        #expect(c.call("GET", "/api/v1/debug/save-to-container").status == 405)
    }

    @Test func aDebugBuildsMeterShowsInTheStatus() {
        let c = Client()
        var gaps = FrameGaps()
        for t in [0.0, 0.016, 0.032, 0.132] { gaps.frame(at: t) }
        c.host.debugStatus = ["hitches": gaps.json]
        let h = (c.call("GET", "/api/v1/status").object!["debug"] as? [String: Any])?["hitches"] as? [String: Any]
        #expect(h?["frames"] as? Int == 4 && h?["over50ms"] as? Int == 1 && h?["worstMs"] as? Double == 100)
    }

    @Test func theRelaySetupGuideIsServed() {
        let c = Client()
        let r = c.call("GET", "/drommer/relay-setup")
        let text = String(decoding: r.body, as: UTF8.self)
        #expect(r.status == 200 && text.hasPrefix("# Setting up a Drömmer relay") && text.contains("SMS_KEY"))
        #expect(String(decoding: c.call("GET", "/drommer").body, as: UTF8.self).contains("## Setting up the phone relay"))
        #expect(c.call("POST", "/drommer/relay-setup").status == 405)
    }

    @Test func buildsATalkInOneUndoStep() throws {
        let c = Client()
        let id = c.newTalk()
        let parent = UUID().uuidString
        let r = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "talk_set", "params": ["title": "Invented talk", "duration": 15, "rationale": "the user asked"]],
            ["op": "slide_add", "params": ["fields": ["title": "Welcome", "notes": ["Say hello."]]]],
            ["op": "slide_add", "params": ["id": parent, "fields": ["title": "Where we are", "qr": ["url": "https://example.com"]]]],
            ["op": "slide_add", "params": ["parent": parent, "fields": ["title": "The detail"]]],
        ]])
        #expect(r.status == 200, "\(String(decoding: r.body, as: UTF8.self))")
        let applied = r.object!["applied"] as! [[String: Any]]
        #expect(applied.count == 4 && applied[2]["id"] as? String == parent)
        let doc = c.host.docs[0]
        #expect(doc.talk.settings.title == "Invented talk")
        #expect(doc.talk.slides.map(\.content.title) == ["Welcome", "Where we are"])
        #expect(doc.talk.slides[1].subslides.first?.content.title == "The detail")
        #expect(doc.undoStack.count == 1 && doc.undoStack[0].name == "Changes by Agent")
        let u = c.call("POST", "/api/v1/documents/\(id)/undo")
        #expect(u.object?["undone"] as? String == "Changes by Agent")
        #expect(doc.talk.slides.isEmpty)
        #expect(c.call("POST", "/api/v1/documents/\(id)/undo").status == 409)
        let again = c.call("POST", "/api/v1/documents/\(id)/redo")
        #expect(again.object?["redone"] as? String == "Changes by Agent" && doc.talk.slides.count == 2)
        #expect(c.call("POST", "/api/v1/documents/\(id)/redo").status == 409)
        #expect(c.call("POST", "/api/v1/documents/\(id)/redo", json: ["steps": []]).status == 400)
    }

    @Test func aFailingStepChangesNothing() {
        let c = Client()
        let id = c.newTalk()
        let r = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "slide_add", "params": ["fields": ["title": "Kept?"]]],
            ["op": "slide_remove", "params": ["id": UUID().uuidString]],
        ]])
        #expect(r.status == 422)
        let e = r.object!["error"] as! [String: Any]
        #expect(e["code"] as? String == "step_failed" && e["step"] as? Int == 1)
        #expect(c.host.docs[0].talk.slides.isEmpty && c.host.docs[0].undoStack.isEmpty)
    }

    @Test func unknownNamesAreRefusedByName() {
        let c = Client()
        let id = c.newTalk()
        func message(_ steps: [[String: Any]]) -> String {
            let r = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": steps])
            return ((r.object?["error"] as? [String: Any])?["message"] as? String) ?? "status \(r.status)"
        }
        #expect(message([["op": "slide_add", "params": ["fields": ["titel": "x"]]]]).contains("fields.titel"))
        #expect(message([["op": "slide_add", "params": ["colour": "red"]]]).contains("colour"))
        #expect(message([["op": "slide_add", "parms": [:]]]).contains("parms"))
        #expect(message([["op": "slide_add", "params": ["fields": ["media": ["kind": "image", "asset": "m-1", "autoplay": true]]]]]).contains("media.autoplay"))
        #expect(message([["op": "media_add"]]).contains("endpoint of its own"))
        #expect(message([["op": "fly"]]).contains("unknown op"))
        #expect(c.call("GET", "/api/v1/status?verbose=1").status == 400)
        #expect(c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add"]], "dryRun": true]).status == 400)
    }

    @Test func valuesAreChecked() {
        let c = Client()
        let id = c.newTalk()
        func status(_ params: [String: Any], op: String = "slide_add") -> Int {
            c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": op, "params": params]]]).status
        }
        #expect(status(["fields": ["showTitle": "yes"]]) == 400)
        #expect(status(["fields": ["media": ["kind": "web", "url": "javascript:alert(1)"]]]) == 400)
        #expect(status(["fields": ["media": ["kind": "poll", "question": "Which?", "options": ["One", "one"]]]]) == 400)
        #expect(status(["fields": ["media": ["kind": "poll", "question": "Which?", "options": ["One"]]]]) == 400)
        #expect(status(["duration": 0], op: "talk_set") == 400)
        #expect(status([:], op: "talk_set") == 400)
        #expect(status(["fields": ["media": ["kind": "image", "asset": "m-missing"]]]) == 422)
        #expect(status(["fields": ["media": NSNull(), "transition": NSNull(), "qr": NSNull()]]) == 200)
    }

    @Test func mediaArrivesAsBytes() throws {
        let c = Client()
        let id = c.newTalk()
        let r = c.call("POST", "/api/v1/documents/\(id)/media?name=dot.png", body: tinyPNG, headers: ["content-type": "image/png"])
        #expect(r.status == 201)
        let asset = (r.object!["asset"] as! [String: Any])["id"] as! String
        #expect(c.call("POST", "/api/v1/documents/\(id)/media", body: tinyPNG, headers: ["content-type": "image/png"]).status == 201)
        #expect(c.host.docs[0].talk.assets.count == 1)
        #expect(c.call("POST", "/api/v1/documents/\(id)/media", body: Data("hello".utf8)).status == 422)
        #expect(c.call("POST", "/api/v1/documents/\(id)/media", json: ["data": "x"]).status == 415)
        let s = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["fields": ["media": ["kind": "image", "asset": asset]]]]]])
        #expect(s.status == 200)
        let read = c.call("GET", "/api/v1/documents/\(id)").object!["document"] as! [String: Any]
        let slides = (read["talk"] as! [String: Any])["slides"] as! [[String: Any]]
        #expect(((slides[0]["content"] as! [String: Any])["media"] as! [String: Any])["asset"] as? String == asset)
    }

    @Test func aSiblingIsNamedButGetsNoMore() {
        let c = Client()
        let id = c.newTalk()
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": [:]]]], headers: ["x-sibling": "flimmer"])
        #expect(c.host.docs[0].requesters == ["Flimmer"])
        #expect(c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add"]]], headers: ["x-sibling": "flimmer", "x-drommer-agent": "0"]).status == 403)
    }

    @Test func movingKeepsTheLevelWhenParentIsLeftOut() throws {
        let c = Client()
        let id = c.newTalk()
        let a = UUID().uuidString, a1 = UUID().uuidString, a2 = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "slide_add", "params": ["id": a]],
            ["op": "slide_add", "params": ["id": a1, "parent": a, "fields": ["title": "1"]]],
            ["op": "slide_add", "params": ["id": a2, "parent": a, "fields": ["title": "2"]]],
        ]])
        #expect(c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_move", "params": ["id": a2, "before": a1]]]]).status == 200)
        #expect(c.host.docs[0].talk.slides[0].subslides.map(\.content.title) == ["2", "1"])
        #expect(c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_move", "params": ["id": a2, "parent": NSNull()]]]]).status == 200)
        #expect(c.host.docs[0].talk.slides.count == 2)
    }
}


@MainActor
@Suite struct LiveTests {
    func presenting(allow: Bool) -> Client {
        let c = Client()
        c.host.session = Session(presenting: Talk(slides: [Slide(content: SlideContent(title: "One", notes: ["SECRET"])), Slide(content: SlideContent(title: "Two"))]))
        c.host.allowAgentControl = allow
        return c
    }
    func reason(_ r: AgentAPI.Response) -> String? { (r.object?["error"] as? [String: Any])?["reason"] as? String }

    @Test func nothingWithoutAPresentation() {
        let c = Client()
        #expect(c.call("GET", "/api/v1/presentation").object?["presenting"] as? Bool == false)
        #expect(reason(c.call("POST", "/api/v1/presentation/commands", json: ["command": "next"])) == "not_presenting")
    }

    @Test func onlyWithAllowAgentControl() {
        let c = presenting(allow: false)
        let r = c.call("POST", "/api/v1/presentation/commands", json: ["command": "next"])
        #expect(r.status == 409 && reason(r) == "agent_control_off")
        #expect(c.host.session?.state.step == 0)
    }

    @Test func movesTheTalkOnceAndShowsNoNotes() {
        let c = presenting(allow: true)
        let r = c.call("POST", "/api/v1/presentation/commands", json: ["command": "next", "id": "agent-cmd-1"], headers: ["x-sibling": "jammer"])
        #expect(r.status == 200 && r.object?["step"] as? Int == 1 && r.object?["applied"] as? Bool == true)
        let again = c.call("POST", "/api/v1/presentation/commands", json: ["command": "prev", "id": "agent-cmd-1"])
        #expect(again.object?["applied"] as? Bool == false && c.host.session?.state.step == 1)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "goto", "step": 0]).object?["current"] as? String == "One")
        #expect(!String(decoding: c.call("GET", "/api/v1/presentation").body, as: UTF8.self).contains("SECRET"))
    }

    /// The presenter's Confirm and Dismiss for a step that listening suggested reach an agent too (coverage:
    /// presenter.confirmSuggestion and presenter.dismissSuggestion), behind Allow Agent Control like the rest.
    @Test func aSuggestionCanBeConfirmedOrDismissed() throws {
        let c = presenting(allow: true)
        func suggest() throws {
            try c.host.session!.apply(.mode(.assisted))
            let epoch = c.host.session!.state.epoch
            let applied = c.host.session!.applyAnalysis(Analysis(advance: true, reason: "said"), epoch: epoch, utterance: "on to two")
            #expect(applied)
            #expect(c.host.session!.state.suggestion?.target == 1)
        }
        try suggest()
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "dismiss"]).status == 200)
        #expect(c.host.session!.state.suggestion == nil && c.host.session!.state.step == 0)
        try suggest()
        let r = c.call("POST", "/api/v1/presentation/commands", json: ["command": "confirm"])
        #expect(r.status == 200 && c.host.session!.state.step == 1)
        c.host.allowAgentControl = false
        #expect(reason(c.call("POST", "/api/v1/presentation/commands", json: ["command": "confirm"])) == "agent_control_off")
    }

    @Test func commandsAreChecked() {
        let c = presenting(allow: true)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "start"]).status == 400)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "next", "step": 3]).status == 400)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "goto", "step": 9]).status == 422)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "video"]).status == 422)
        #expect(c.call("POST", "/api/v1/presentation/commands", json: ["command": "next", "microphone": true]).status == 400)
    }
}


@MainActor
@Suite struct LibraryRouteTests {
    @Test func saveSearchAndPlace() throws {
        let c = Client()
        let id = c.newTalk()
        let a = UUID().uuidString
        let png = c.call("POST", "/api/v1/documents/\(id)/media?name=dot.png", body: tinyPNG, headers: ["content-type": "image/png"])
        let asset = (png.object!["asset"] as! [String: Any])["id"] as! String
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "slide_add", "params": ["id": a, "fields": ["title": "Barnskyddsteamet", "notes": ["Göteborg"], "media": ["kind": "image", "asset": asset]]]],
            ["op": "slide_add", "params": ["parent": a, "fields": ["title": "Detail"]]],
        ]])
        let saved = c.call("POST", "/api/v1/library", json: ["document": id, "slide": a])
        #expect(saved.status == 201)
        let libID = (saved.object!["slide"] as! [String: Any])["id"] as! String
        #expect((c.call("GET", "/api/v1/library?q=barnskydsteamet").object!["slides"] as! [Any]).count == 1)
        #expect((c.call("GET", "/api/v1/library?q=rollercoaster").object!["slides"] as! [Any]).isEmpty)
        let read = c.call("GET", "/api/v1/library/\(libID)").object!["librarySlide"] as! [String: Any]
        #expect(read["subslides"] as? Int == 1 && (read["assets"] as! [Any]).count == 1)

        let other = c.newTalk()
        let placed = c.call("POST", "/api/v1/documents/\(other)/library-slides", json: ["library": libID])
        #expect(placed.status == 200, "\(String(decoding: placed.body, as: UTF8.self))")
        let doc = c.host.docs.first { $0.agentID == other }!
        #expect(doc.talk.slides.count == 1 && doc.talk.slides[0].subslides.count == 1 && doc.talk.assets.count == 1)
        #expect(doc.media[doc.talk.assets[0].file] == tinyPNG, "the media came along")
        #expect(doc.talk.slides[0].origin?.librarySlide.uuidString == libID)
        #expect(c.call("POST", "/api/v1/documents/\(other)/library-slides", json: ["library": UUID().uuidString]).status == 404)
        #expect(c.call("POST", "/api/v1/documents/\(other)/library-slides", json: ["library": libID, "colour": "red"]).status == 400)

        // Taken out of the library, and put back while Drömmer runs; the talk that placed it keeps its copy.
        let removed = c.call("DELETE", "/api/v1/library/\(libID)")
        #expect(removed.status == 200 && (removed.object!["restore"] as? String)?.contains("/restore") == true)
        #expect(c.call("GET", "/api/v1/library/\(libID)").status == 404 && doc.talk.slides.count == 1)
        #expect(c.call("DELETE", "/api/v1/library/\(libID)").status == 404)
        #expect(c.call("POST", "/api/v1/library/\(libID)/restore").status == 201)
        #expect(c.call("GET", "/api/v1/library/\(libID)").status == 200)
        #expect(c.call("POST", "/api/v1/library/\(libID)/restore").status == 404, "only what was removed comes back")
        #expect(c.call("PUT", "/api/v1/library/\(libID)").status == 405)
    }

    @Test func thePDFHandoutIsAJobAndItsFileIsFetchedOnce() async throws {
        let c = Client()
        let id = c.newTalk()
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["fields": ["title": "Shown"]]]]])
        let start = c.call("POST", "/api/v1/documents/\(id)/handout", json: ["format": "pdf"])
        #expect(start.status == 202)
        let job = (start.object!["job"] as! [String: Any])["id"] as! String
        try await c.ended(job)
        let done = c.call("GET", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any]
        #expect(done["status"] as? String == "done" && (done["result"] as? [String: Any])?["contentType"] as? String == "application/pdf")
        let file = c.call("GET", "/api/v1/jobs/\(job)/result")
        #expect(file.status == 200 && file.contentType == "application/pdf" && String(decoding: file.body, as: UTF8.self).hasPrefix("%PDF"))
        #expect(c.call("GET", "/api/v1/jobs/\(job)/result").status == 409, "once")
        #expect(c.call("DELETE", "/api/v1/jobs/\(job)").status == 409, "already ended")
        #expect(c.call("GET", "/api/v1/jobs/job-nothing").status == 404)
        #expect(c.call("POST", "/api/v1/documents/\(id)/handout", json: ["format": "docx"]).status == 400)
    }

    @Test func aRunningJobIsListedAndCanBeStopped() async throws {
        let c = Client()
        c.host.holdPDF = true
        let id = c.newTalk()
        let job = (c.call("POST", "/api/v1/documents/\(id)/handout", json: ["format": "pdf"]).object!["job"] as! [String: Any])["id"] as! String
        try await until { c.host.pdfGate != nil }   // the PDF work is at its gate
        let listed = c.call("GET", "/api/v1/status").object!["jobs"] as! [[String: Any]]
        #expect(listed.map { $0["id"] as? String } == [job] && listed.first?["kind"] as? String == "handout_pdf")
        let stopped = c.call("DELETE", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any]
        #expect(stopped["status"] as? String == "canceled" && stopped["mayHaveBeenCharged"] == nil, "free work says nothing about charges")
        c.host.pdfGate?.resume()
        try await until { c.host.pdfReturned }   // the work came back after the stop
        #expect((c.call("GET", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any])["status"] as? String == "canceled", "a stopped job stays stopped")
        #expect((c.call("GET", "/api/v1/status").object!["jobs"] as! [Any]).isEmpty)
    }

    @Test func captionsComeBackAsAJobReadyForCaptionsSet() async throws {
        let c = Client()
        let id = c.newTalk()
        let film = try #require(Data(base64Encoded: "AAAAHGZ0eXBpc29tAAACAGlzb21pc28ybXA0MQAAAAhmcmVlAAAA"))
        let made = c.call("POST", "/api/v1/documents/\(id)/media?name=f.mp4", body: film, headers: ["content-type": "video/mp4"])
        let asset = try #require((made.object?["asset"] as? [String: Any])?["id"] as? String, "\(String(decoding: made.body, as: UTF8.self))")
        let slide = UUID().uuidString, plain = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "slide_add", "params": ["id": slide, "fields": ["title": "A film", "media": ["kind": "video", "asset": asset]]]],
            ["op": "slide_add", "params": ["id": plain, "fields": ["title": "Words"]]]]])
        let start = c.call("POST", "/api/v1/documents/\(id)/captions-transcription", json: ["slide": slide])
        #expect(start.status == 202, "\(String(decoding: start.body, as: UTF8.self))")
        let job = (start.object!["job"] as! [String: Any])["id"] as! String
        try await c.ended(job)
        let done = c.call("GET", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any]
        let captions = try #require((done["result"] as? [String: Any])?["captions"] as? [String: Any])
        let cues = captions["cues"] as! [[String: Any]]
        #expect(cues.map { $0["start"] as? Int } == [0, 1200] && cues.map { $0["end"] as? Int } == [1200, 2500], "ms, never overlapping")
        // Nothing changed in the talk until captions_set, which takes the result as it is.
        #expect(c.host.docs[0].talk.asset(asset)?.captions == nil)
        let set = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "captions_set", "params": ["asset": asset, "language": "sv", "cues": cues]]]])
        #expect(set.status == 200, "\(String(decoding: set.body, as: UTF8.self))")
        #expect(c.host.docs[0].talk.asset(asset)?.captions?.cues.count == 2)
        #expect(c.call("POST", "/api/v1/documents/\(id)/captions-transcription", json: ["slide": plain]).status == 422)

        c.host.transcription = .failure(EditError("busy", "Jämmer is busy: a turn for Glimmer."))
        let busy = (c.call("POST", "/api/v1/documents/\(id)/captions-transcription", json: ["slide": slide]).object!["job"] as! [String: Any])["id"] as! String
        try await c.ended(busy)
        let failed = c.call("GET", "/api/v1/jobs/\(busy)").object!["job"] as! [String: Any]
        #expect(failed["status"] as? String == "failed" && (failed["error"] as? [String: Any])?["code"] as? String == "busy", "Jämmer's reason comes through")
        #expect((failed["error"] as? [String: Any])?["reason"] as? String == "busy", "as error.reason too, as in an up-front refusal")
    }

    /// The agent API's key status from the register (PROVIDERS rule 2): saved or not, never a key; the guide lists the
    /// same services.
    @Test func statusSaysWhichServicesHaveAKeyAndTheGuideListsThem() {
        let c = Client()
        let keys = c.call("GET", "/api/v1/status").object?["providerKeys"] as? [String: [String: Any]] ?? [:]
        #expect(keys["openrouter"]?["saved"] as? Bool == true && keys["berget"]?["saved"] as? Bool == false)
        #expect(keys.values.allSatisfy { $0["key"] == nil && $0["value"] == nil }, "never the key itself")
        let g = Guide.text(port: 9004, appVersion: "0.1.0")
        for p in Provider.all { #expect(g.contains("`\(p.id)`"), "\(p.id) is missing from the guide") }
        #expect(g.contains("providerKeys"))
    }

    @Test func paidImageWorkIsRefusedUntilBothAllowancesAndAKey() async throws {
        let c = Client()
        let id = c.newTalk()
        let png = c.call("POST", "/api/v1/documents/\(id)/media?name=dot.png", body: tinyPNG, headers: ["content-type": "image/png"])
        let asset = (png.object!["asset"] as! [String: Any])["id"] as! String
        let slide = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["id": slide, "fields": ["title": "Dot", "media": ["kind": "image", "asset": asset]]]]]])
        let path = "/api/v1/documents/\(id)/image-generation"
        #expect(c.call("POST", path, json: ["slide": slide, "prompt": "a calm invented sky"]).status == 402)
        let unknown = c.call("POST", path, json: ["slide": slide, "prompt": "a calm invented sky", "allowPaid": true])
        #expect(unknown.status == 422 && (unknown.object?["error"] as? [String: Any])?["reason"] as? String == "unknown_price")
        c.host.hasPaidImageKey = false
        #expect(c.call("POST", path, json: ["slide": slide, "prompt": "x", "allowPaid": true, "allowUnknownPrice": true]).status == 402, "no key")
        c.host.hasPaidImageKey = true
        #expect(c.host.paidCalls.isEmpty, "nothing was sent before both allowances")

        let started = c.call("POST", path, json: ["slide": slide, "prompt": "a calm invented sky", "allowPaid": true, "allowUnknownPrice": true])
        #expect(started.status == 202)
        let job = (started.object!["job"] as! [String: Any])["id"] as! String
        try await c.ended(job)
        let done = c.call("GET", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any]
        #expect(done["status"] as? String == "done" && (done["result"] as? [String: Any])?["slide"] as? String == slide)

        let described = c.call("POST", "/api/v1/documents/\(id)/image-description", json: ["slide": slide, "allowPaid": true, "allowUnknownPrice": true])
        let djob = (described.object!["job"] as! [String: Any])["id"] as! String
        try await c.ended(djob)
        #expect(((c.call("GET", "/api/v1/jobs/\(djob)").object!["job"] as! [String: Any])["result"] as? [String: Any])?["description"] as? String == "A dot.")
        #expect(c.host.paidCalls == ["generate:a calm invented sky", "describe"])
        let ops = c.call("GET", "/api/v1/operations").object!
        let all = ((ops["operations"] as? [[String: Any]]) ?? []) + ((ops["calls"] as? [[String: Any]]) ?? [])
        let gen = all.first { $0["name"] as? String == "generate_image" }
        #expect(gen?["paid"] as? Bool == true && gen?["priceKnown"] as? Bool == false && gen?["price"] is NSNull)
    }

    /// SIBLINGS 0e3ae19: schema and what the request points at come before price, so a wrong request is never told
    /// to pay first.
    @Test func checksRunSchemaThenTargetThenPrice() {
        let c = Client()
        let id = c.newTalk()
        let empty = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["id": empty, "fields": ["title": "No picture"]]]]])
        let gen = "/api/v1/documents/\(id)/image-generation", desc = "/api/v1/documents/\(id)/image-description"
        #expect(c.call("POST", gen, json: ["slide": empty, "prompt": "x", "colour": "red"]).status == 400, "an unknown parameter before price")
        #expect(c.call("POST", gen, json: ["slide": empty]).status == 400, "a missing prompt before price")
        #expect(c.call("POST", gen, json: ["slide": UUID().uuidString, "prompt": "x"]).status == 404, "no such slide before price")
        #expect(c.call("POST", desc, json: ["slide": empty]).status == 422, "no picture before price")
        #expect(c.call("POST", gen, json: ["slide": empty, "prompt": "x"]).status == 402, "then price")
        #expect(c.host.paidCalls.isEmpty)
        // Captions: schema, then the slide, then (in the job) Jämmer, the requirement.
        #expect(c.call("POST", "/api/v1/documents/\(id)/captions-transcription", json: ["slide": empty, "engine": "loud"]).status == 400)
        #expect(c.call("POST", "/api/v1/documents/\(id)/captions-transcription", json: ["slide": empty]).status == 422)
    }

    /// The series' order of refusals (Flimmer K2a, the-apps COMFORT 706a66d): schema, then the open talk and what the
    /// request points at, then what is missing (a service that can do it, then the key), then allowPaid, then allowUnknownPrice. Each condition alone,
    /// then each with the next one also failing: the earlier one is the answer.
    @Test func refusalsComeInTheSeriesOrderOneConditionAtATime() {
        let c = Client()
        let id = c.newTalk()
        let png = c.call("POST", "/api/v1/documents/\(id)/media?name=dot.png", body: tinyPNG, headers: ["content-type": "image/png"])
        let asset = (png.object!["asset"] as! [String: Any])["id"] as! String
        let pictured = UUID().uuidString, plain = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "slide_add", "params": ["id": pictured, "fields": ["title": "Dot", "media": ["kind": "image", "asset": asset]]]],
            ["op": "slide_add", "params": ["id": plain, "fields": ["title": "No picture"]]],
        ]])
        let closed = UUID().uuidString
        func describe(talk: String = id, slide: String = pictured, extra: [String: Any] = [:], paid: Bool = true, unknown: Bool = true, key: Bool = true, sees: Bool = true) -> (Int, String, String) {
            c.host.hasPaidImageKey = key
            c.host.describeRefusal = sees ? nil : "Grunden can't describe pictures."
            var body: [String: Any] = ["slide": slide]
            if paid { body["allowPaid"] = true }
            if unknown { body["allowUnknownPrice"] = true }
            for (k, v) in extra { body[k] = v }
            let r = c.call("POST", "/api/v1/documents/\(talk)/image-description", json: body)
            let e = r.object?["error"] as? [String: Any]
            return (r.status, e?["reason"] as? String ?? e?["code"] as? String ?? "", e?["message"] as? String ?? "")
        }
        // Alone.
        #expect(describe(extra: ["colour": "red"]).0 == 400, "schema")
        let notOpen = describe(talk: closed)
        #expect(notOpen.0 == 404 && notOpen.2.contains("No open talk"), "the talk isn't open")
        let noSlide = describe(slide: UUID().uuidString)
        #expect(noSlide.0 == 404 && noSlide.2.contains("No slide"), "what it points at isn't there")
        #expect(describe(slide: plain).1 == "not_an_image", "the slide has no picture")
        let blind = describe(sees: false)
        #expect(blind.0 == 422 && blind.1 == "cant_describe" && blind.2.contains("can't describe pictures"), "the text service sees no pictures")
        let noKey = describe(key: false)
        #expect(noKey.0 == 402 && noKey.2.contains("No OpenRouter key"), "what is missing: the key")
        let notAllowed = describe(paid: false)
        #expect(notAllowed.0 == 402 && notAllowed.1 == "paid_not_allowed" && !notAllowed.2.contains("No OpenRouter key"), "allowPaid")
        #expect(describe(unknown: false).1 == "unknown_price", "allowUnknownPrice")
        // With the next condition also failing: the earlier one answers.
        #expect(describe(talk: closed, extra: ["colour": "red"]).0 == 400, "schema before the open talk")
        #expect(describe(talk: closed, slide: UUID().uuidString).2.contains("No open talk"), "the talk before the slide")
        #expect(describe(slide: UUID().uuidString, key: false).2.contains("No slide"), "the slide before the key")
        #expect(describe(slide: plain, key: false).1 == "not_an_image", "the picture before the key")
        #expect(describe(slide: plain, sees: false).1 == "not_an_image", "the picture before what the service can do")
        #expect(describe(paid: false, key: false, sees: false).1 == "cant_describe", "what the service can do before the key and allowPaid")
        #expect(describe(paid: false, key: false).2.contains("No OpenRouter key"), "the key before allowPaid")
        #expect(describe(paid: false, unknown: false).1 == "paid_not_allowed", "allowPaid before allowUnknownPrice")
        #expect(c.host.paidCalls.isEmpty, "nothing paid ran")
        c.host.hasPaidImageKey = true
        c.host.describeRefusal = nil
        // Steps, captions and the handout: the request's own shape before the open talk too.
        let badStep = c.call("POST", "/api/v1/documents/\(closed)/steps", json: ["steps": [["op": "slide_add", "params": ["fields": ["titel": "x"]]]]])
        #expect(badStep.status == 400, "a step's schema before the open talk")
        #expect(c.call("POST", "/api/v1/documents/\(closed)/steps", json: ["steps": [["op": "slide_add", "params": ["fields": ["title": "x"]]]]]).status == 404)
        #expect(c.call("POST", "/api/v1/documents/\(closed)/captions-transcription", json: ["slide": plain, "engine": "loud"]).status == 400)
        #expect(c.call("POST", "/api/v1/documents/\(closed)/handout", json: ["format": "doc"]).status == 400)
        #expect(c.call("GET", "/api/v1/documents/\(closed)/steps").status == 405, "the method before the open talk")
    }

    @Test func stoppingAPaidJobAfterItsRequestLeftMayHaveBeenCharged() async throws {
        let c = Client()
        c.host.holdPaid = true
        let id = c.newTalk()
        let slide = UUID().uuidString
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [["op": "slide_add", "params": ["id": slide, "fields": ["title": "Empty"]]]]])
        let job = (c.call("POST", "/api/v1/documents/\(id)/image-generation", json: ["slide": slide, "prompt": "x", "allowPaid": true, "allowUnknownPrice": true]).object!["job"] as! [String: Any])["id"] as! String
        try await until { c.host.paidCalls.contains("generate:x") }   // the request has left
        let stopped = c.call("DELETE", "/api/v1/jobs/\(job)").object!["job"] as! [String: Any]
        #expect(stopped["status"] as? String == "canceled" && stopped["mayHaveBeenCharged"] as? Bool == true)
        #expect(c.call("POST", "/api/v1/documents/\(id)/image-description", json: ["slide": slide, "allowPaid": true, "allowUnknownPrice": true]).status == 422, "no picture to describe")
    }

    @Test func mediaIsReadBackAsItIs() {
        let c = Client()
        let id = c.newTalk()
        let png = c.call("POST", "/api/v1/documents/\(id)/media?name=dot.png", body: tinyPNG, headers: ["content-type": "image/png"])
        let asset = (png.object!["asset"] as! [String: Any])["id"] as! String
        let r = c.call("GET", "/api/v1/documents/\(id)/media/\(asset)")
        #expect(r.status == 200 && r.body == tinyPNG && r.contentType == "image/png")
        #expect(c.call("GET", "/api/v1/documents/\(id)/media/m-nothing").status == 404)
        #expect(c.call("POST", "/api/v1/documents/\(id)/media/\(asset)").status == 405)
    }

    @Test func handoutLeavesPrivateFieldsOut() {
        let c = Client()
        let id = c.newTalk()
        _ = c.call("POST", "/api/v1/documents/\(id)/steps", json: ["steps": [
            ["op": "talk_set", "params": ["title": "Invented", "brief": "SECRET-BRIEF"]],
            ["op": "slide_add", "params": ["fields": ["title": "Shown", "notes": ["SECRET-NOTE"], "summary": "The gist"]]],
        ]])
        let r = c.call("POST", "/api/v1/documents/\(id)/handout")
        let html = String(decoding: r.body, as: UTF8.self)
        #expect(r.status == 200 && r.contentType.hasPrefix("text/html") && html.contains("Shown") && !html.contains("SECRET") && !html.contains("The gist"))
        #expect(String(decoding: c.call("POST", "/api/v1/documents/\(id)/handout", json: ["includeSummary": true]).body, as: UTF8.self).contains("The gist"))
        #expect(c.call("POST", "/api/v1/documents/\(id)/handout", json: ["notes": true]).status == 400)
    }
}

@Suite struct RequirementTests {
    @Test func everyEntryHasSourceLicenceAndAWayToInstall() {
        for r in Requirements.all {
            #expect(!r.publisher.isEmpty && !r.url.isEmpty && !r.version.isEmpty, "\(r.id): source")
            #expect(!r.license.spdx.isEmpty && r.license.url.hasPrefix("https://"), "\(r.id): licence")
            #expect(r.checksum != nil || r.checksumNote != nil, "\(r.id): a checksum or why there is none")
            if case .byUser(let steps, _) = r.install {
                #expect(!steps.isEmpty && steps.allSatisfy { !$0.contains("sudo") && !$0.contains("| sh") }, "\(r.id): plain steps")
            }
        }
        #expect(Set(Requirements.all.map(\.id)).count == Requirements.all.count)
    }
}
