import DrommerCore
import DrommerSession
import Foundation

/// The live presentation as an agent may see it: where it is, never notes or other private fields.
public struct PresentationInfo: Sendable, Equatable {
    public var documentName: String
    public var step: Int
    public var count: Int
    public var held: Bool
    public var blackout: Bool
    public var timer: Double
    public var current: String
    public var next: String?
    public var videoWaiting: Bool
    public var videoPlaying: Bool
    public var allowAgentControl: Bool
    public var epoch: Int
    public var version: Int
    /// What the audience can see anyway: the poll's join code and counts once revealed, phones connected, SMS, the egg.
    public var audience = Audience()

    public struct Audience: Sendable, Equatable {
        public var phones = 0
        public var poll: Poll?
        public var sms = "off"
        public var glitch = false
        public struct Poll: Sendable, Equatable {
            public var code: String
            public var open: Bool
            public var revealed: Bool
            public var total: Int
            public init(code: String, open: Bool, revealed: Bool, total: Int) {
                self.code = code
                self.open = open
                self.revealed = revealed
                self.total = total
            }
        }
        public init() {}
    }

    public init(documentName: String, step: Int, count: Int, held: Bool, blackout: Bool, timer: Double, current: String, next: String?,
                videoWaiting: Bool, videoPlaying: Bool, allowAgentControl: Bool, epoch: Int, version: Int) {
        self.documentName = documentName
        self.step = step
        self.count = count
        self.held = held
        self.blackout = blackout
        self.timer = timer
        self.current = current
        self.next = next
        self.videoWaiting = videoWaiting
        self.videoPlaying = videoPlaying
        self.allowAgentControl = allowAgentControl
        self.epoch = epoch
        self.version = version
    }

    var json: [String: Any] {
        ["presenting": true, "document": documentName, "step": step, "count": count, "held": held, "blackout": blackout,
         "timer": (timer * 10).rounded() / 10, "current": current, "next": next ?? NSNull(), "videoWaiting": videoWaiting,
         "videoPlaying": videoPlaying, "allowAgentControl": allowAgentControl, "epoch": epoch, "version": version,
         "audience": ["phones": audience.phones, "sms": audience.sms, "glitch": audience.glitch,
                      "poll": audience.poll.map { ["code": $0.code, "open": $0.open, "revealed": $0.revealed, "total": $0.total] as [String: Any] } ?? NSNull()]]
    }
}

/// A talk window, as the API sees it. The app's document conforms.
@MainActor
public protocol AgentDocument: AnyObject {
    var agentID: String { get }
    var agentName: String { get }
    var talk: Talk { get }
    var hasUnsavedChanges: Bool { get }
    /// All the edits as one undo step named `actionName`, shown in the window ("Requested by Flimmer" when a sibling asked).
    func apply(_ edits: [TalkEdit], actionName: String, requestedBy: String?) throws(EditError)
    /// Undoes the last change; the name of what was undone, or nil when there is nothing to undo.
    func undoLast() -> String?
    /// Redoes the last undone change; its name, or nil when there is nothing to redo.
    func redoLast() -> String?
    /// A picture's or film's bytes, by asset id (what the window shows; the agent may not have sent it).
    func mediaBytes(_ assetID: String) -> Data?
    /// Adds an image or film; the same bytes twice give the same asset.
    func addMedia(_ data: Data, name: String, requestedBy: String?) throws(EditError) -> MediaAsset
}

public extension AgentHost {
    var debugStatus: [String: Any]? { nil }
    func debugAction(_ name: String, document: AgentDocument?) -> [String: Any]? { nil }
}

/// The running app, as the API sees it.
@MainActor
public protocol AgentHost: AnyObject {
    /// Measurements a Debug build adds to GET /api/v1/status under "debug" (its hitch meter); nil, and absent from
    /// the status, otherwise. Release never has it (the default below; the app's own is inside #if DEBUG).
    var debugStatus: [String: Any]? { get }
    /// A Debug build's test hook, POST /api/v1/debug/{name} (e2e-perf: save a talk to a fixed file in the app's own
    /// container, without a panel); nil, a 404, otherwise and always in Release. Not in the register: it is a test's.
    func debugAction(_ name: String, document: AgentDocument?) -> [String: Any]?
    var appVersion: String { get }
    var bundleID: String { get }
    var processID: Int32 { get }
    /// Open talks, frontmost first.
    var openDocuments: [AgentDocument] { get }
    var frontmostDocumentID: String? { get }
    /// Opens a new talk window; replaces the untouched one the app opened at launch rather than leaving it behind.
    func createDocument(name: String?, requestedBy: String?) -> AgentDocument
    /// The undo name in the window's language for these operations ("Add Slide", "Changes by Agent").
    func actionName(for operations: [String]) -> String
    /// The talk being presented, or nil.
    var presentation: PresentationInfo? { get }
    /// What the app knows is installed, by requirement id (nil: can't tell).
    var installedRequirements: [String: Bool] { get }
    /// Runs a live command. The host refuses unless Allow Agent Control is on (the router checks first too).
    /// Returns false when a command with the same id already ran.
    func presentationCommand(_ command: SessionCommand, id: String?, requestedBy: String?) throws(SessionError) -> Bool
    /// The slide library.
    var library: Library { get }
    /// Saves a copy of a talk's slide in the library.
    func saveToLibrary(_ entry: LibrarySlide, from document: AgentDocument) throws(EditError)
    /// Takes a slide out of the library. Its media stays until Drömmer quits, so `restoreToLibrary` can put it back.
    func removeFromLibrary(_ id: UUID) throws(EditError) -> LibrarySlide
    /// Puts back a slide taken out of the library since Drömmer started.
    func restoreToLibrary(_ id: UUID) throws(EditError) -> LibrarySlide
    /// Places a library slide in a talk (copying its media into the talk) as one undo step.
    func placeFromLibrary(_ id: UUID, in document: AgentDocument, placement: Placement, newID: UUID, requestedBy: String?) throws(EditError)
    /// The audience handout of a talk.
    func handout(_ document: AgentDocument, options: Handout.Options) -> (html: String, omitted: Int)
    /// The handout as a 16:9 PDF, one slide per page (made off screen; takes a moment).
    func handoutPDF(_ document: AgentDocument, options: Handout.Options) async throws(EditError) -> Data
    /// Long work agents follow at /api/v1/jobs.
    var jobs: JobBoard { get }
    /// Per service from the register: whether a key is saved (never the key), what it serves, whether a real call has
    /// worked, and which one the text features use (PROVIDERS rule 2: the agent API's key status).
    var providerKeys: [String: Any] { get }
    /// The paid service a picture call uses and whether its key is saved: Generate Image the image service the person
    /// chose, Describe a model that sees pictures on their text service. `refusal`: why that service can't do it (a
    /// text service with no such model), said before the price.
    func paidService(generate: Bool) -> (name: String, keySaved: Bool, refusal: String?)
    /// Generate Image for an agent: the image on the slide as one undo step; the new asset. Calls
    /// `handle.requestLeft()` right before the paid request is sent.
    func generateImage(_ document: AgentDocument, slide: UUID, prompt: String, fromCurrent: Bool, handle: JobBoard.Handle) async throws(EditError) -> MediaAsset
    /// Describe with AI for an agent: the text written as the slide's media description, one undo step.
    func describeImage(_ document: AgentDocument, slide: UUID, handle: JobBoard.Handle) async throws(EditError) -> String
    /// A film's sound transcribed once by Jämmer: its cues (ms), and the language and engine that made them.
    func transcribeFilm(_ document: AgentDocument, asset: String, language: String, engine: String,
                        progress: @escaping @MainActor (Double) -> Void) async throws(EditError) -> CaptionSet
}

@MainActor
public enum AgentRouter {
    public typealias Response = AgentAPI.Response
    public typealias APIError = AgentAPI.APIError

    public static let siblingNames = ["glimmer": "Glimmer", "flimmer": "Flimmer", "jammer": "Jämmer", "drommer": "Drömmer"]

    public static func route(_ r: AgentAPI.Request, port: UInt16, host: AgentHost) -> Response {
        do {
            return try dispatch(r, port: port, host: host)
        } catch {
            return .error(error)
        }
    }

    private static func dispatch(_ r: AgentAPI.Request, port: UInt16, host: AgentHost) throws(APIError) -> Response {
        let s = r.segments
        let requester = r.headers["x-sibling"].map { siblingNames[$0.lowercased()] ?? $0 }
        func only(_ methods: String...) throws(APIError) {
            guard methods.contains(r.method) else { throw .methodNotAllowed(r.method, methods) }
        }
        func noQuery(except allowed: [String] = []) throws(APIError) {
            if let stray = r.query.keys.sorted().first(where: { !allowed.contains($0) }) {
                throw .badRequest("This call takes no query parameter \"\(stray)\"\(allowed.isEmpty ? "" : "; it takes \(allowed.joined(separator: ", "))").")
            }
        }
        switch s {
        case [], ["api"], ["api", "v1"]:
            try only("GET"); try noQuery()
            return .json(["guide": "http://127.0.0.1:\(port)\(AgentAPI.guidePath)", "api": "http://127.0.0.1:\(port)/api/v1"])
        case ["drommer"], ["drommer.md"]:
            try only("GET"); try noQuery()
            return .text(Guide.text(port: port, appVersion: host.appVersion))
        case ["drommer", "relay-setup"]:
            try only("GET"); try noQuery()
            guard let text = Guide.relaySetup else { throw .notFound("The relay guide isn't in this build.") }
            return .text(text)
        case ["api", "v1", "status"]:
            try only("GET"); try noQuery()
            return .json(status(port: port, host: host))
        case ["api", "v1", "operations"]:
            try only("GET"); try noQuery()
            return .json(["operations": operationsJSON])
        case ["api", "v1", "requirements"]:
            try only("GET"); try noQuery()
            return .json(["items": Requirements.all.map { $0.json(installed: host.installedRequirements[$0.id]) }])
        case ["api", "v1", "presentation"]:
            try only("GET"); try noQuery()
            return .json(host.presentation?.json ?? ["presenting": false])
        case ["api", "v1", "presentation", "commands"]:
            try only("POST"); try noQuery()
            return try presentationCommand(r.body, host: host, requester: requester)
        case let p where (p.count == 4 || p.count == 5) && p[0] == "api" && p[1] == "v1" && p[2] == "jobs":
            try noQuery()
            let id = p[3]
            guard host.jobs.exists(id) else { throw .notFound("No job \(id). Jobs are kept for an hour after they end.") }
            if p.count == 5 {
                guard p[4] == "result" else { throw .notFound("No such call. GET \(AgentAPI.guidePath) lists them.") }
                try only("GET")
                guard let file = host.jobs.takeFile(id) else {
                    throw .conflict("Job \(id) has no file to fetch: not done yet, not a file, or already fetched (GET /api/v1/jobs/\(id) says which).")
                }
                var response = Response.data(file.data, contentType: file.contentType)
                response.headers["Content-Disposition"] = "attachment; filename=\"\(file.name.replacingOccurrences(of: "\"", with: ""))\""
                return response
            }
            switch r.method {
            case "GET":
                return .json(["job": host.jobs.read(id) ?? [:]])
            case "DELETE":
                guard host.jobs.cancel(id) else { throw .conflict("Job \(id) had already ended.") }
                return .json(["job": host.jobs.read(id) ?? [:]])
            default:
                throw .methodNotAllowed(r.method, ["GET", "DELETE"])
            }
        case ["api", "v1", "library"]:
            switch r.method {
            case "GET":
                try noQuery(except: ["q"])
                return .json(["slides": host.library.search(r.query["q"] ?? "").map(librarySummary)])
            case "POST":
                try noQuery()
                let body = try jsonObject(r.body)
                guard let op = Operations.endpoints.first(where: { $0.name == "library_save" }) else { throw .notFound("No library.") }
                do { try op.params.check(body, topLevel: true) } catch { throw .badRequest(error.description) }
                guard let doc = host.openDocuments.first(where: { $0.agentID.caseInsensitiveCompare(body["document"] as? String ?? "") == .orderedSame }) else {
                    throw .notFound("No open talk with id \(body["document"] as? String ?? ""). GET /api/v1/documents lists them.")
                }
                guard let slideID = UUID(uuidString: body["slide"] as? String ?? "") else { throw .badRequest("slide isn't an id.") }
                do {
                    let entry = try Library.entry(from: doc.talk, slide: slideID, withSubslides: (body["subslides"] as? Bool) ?? true)
                    try host.saveToLibrary(entry, from: doc)
                    return .json(["slide": librarySummary(entry)], status: 201)
                } catch {
                    throw APIError(error.code == "not_found" ? 404 : 422, error.code, error.message)
                }
            default:
                throw .methodNotAllowed(r.method, ["GET", "POST"])
            }
        case let p where p.count == 5 && p[0] == "api" && p[1] == "v1" && p[2] == "library" && p[4] == "restore":
            try only("POST"); try noQuery()
            guard let id = UUID(uuidString: p[3]) else { throw .badRequest("\(p[3]) isn't an id.") }
            do {
                let entry = try host.restoreToLibrary(id)
                return .json(["restored": librarySummary(entry)], status: 201)
            } catch {
                throw APIError(error.code == "not_found" ? 404 : 422, error.code, error.message)
            }
        case let p where p.count == 4 && p[0] == "api" && p[1] == "v1" && p[2] == "library":
            try noQuery()
            guard let id = UUID(uuidString: p[3]) else { throw .notFound("No library slide with id \(p[3]).") }
            switch r.method {
            case "GET":
                guard let entry = host.library.slide(id) else { throw .notFound("No library slide with id \(p[3]).") }
                var d = librarySummary(entry)
                d["slide"] = json(entry.slide) ?? [:]
                d["assets"] = entry.assets.compactMap { json($0) }
                return .json(["librarySlide": d])
            case "DELETE":
                do {
                    let entry = try host.removeFromLibrary(id)
                    return .json(["removed": librarySummary(entry), "restore": "POST /api/v1/library/\(id.uuidString)/restore (until Drömmer quits)"])
                } catch {
                    throw APIError(error.code == "not_found" ? 404 : 422, error.code, error.message)
                }
            default:
                throw .methodNotAllowed(r.method, ["GET", "DELETE"])
            }
        case ["api", "v1", "documents"]:
            switch r.method {
            case "GET":
                try noQuery()
                return .json(["documents": host.openDocuments.map { summary($0, host: host) }])
            case "POST":
                try noQuery(except: ["name"])
                var name = r.query["name"]
                if !r.body.isEmpty {
                    let body = try jsonObject(r.body)
                    do { try Operations.endpoints[0].params.check(body, topLevel: true) } catch { throw .badRequest(error.description) }
                    name = body["name"] as? String ?? name
                }
                let doc = host.createDocument(name: name, requestedBy: requester)
                return .json(["document": summary(doc, host: host)], status: 201)
            default:
                throw .methodNotAllowed(r.method, ["GET", "POST"])
            }
        case let p where p.count == 4 && p[0] == "api" && p[1] == "v1" && p[2] == "debug":
            try only("POST"); try noQuery()
            let body = r.body.isEmpty ? [:] : try jsonObject(r.body)
            let doc = (body["document"] as? String).flatMap { id in host.openDocuments.first { $0.agentID.caseInsensitiveCompare(id) == .orderedSame } }
            guard let answer = host.debugAction(p[3], document: doc) else {
                throw .notFound("No debug action \(p[3]) in this build.")
            }
            return .json(answer)
        case let p where p.count >= 4 && p[0] == "api" && p[1] == "v1" && p[2] == "documents":
            // The series' order of refusals (SIBLINGS 0e3ae19; Flimmer K2a, the-apps COMFORT 706a66d): the request's own
            // shape (method, query, body, schema) first, then the open talk and what the request points at in it, then
            // what is missing (a key), and the price allowances last. So the talk is looked up only once the request
            // is well-formed: a wrong request to a closed talk is told what is wrong with the request.
            let found = host.openDocuments.first(where: { $0.agentID.caseInsensitiveCompare(p[3]) == .orderedSame })
            let pathID = p[3]
            func open() throws(APIError) -> AgentDocument {
                guard let found else { throw .notFound("No open talk with id \(pathID). GET /api/v1/documents lists them.") }
                return found
            }
            switch Array(p.dropFirst(4)) {
            case []:
                try only("GET"); try noQuery()
                let doc = try open()
                var d = summary(doc, host: host)
                d["talk"] = talkJSON(doc.talk)
                return .json(["document": d])
            case ["steps"]:
                try only("POST"); try noQuery()
                return try steps(r.body, open: open, host: host, requester: requester)
            case ["undo"]:
                try only("POST"); try noQuery()
                if !r.body.isEmpty, !(try jsonObject(r.body)).filter({ $0.key != Schema.rationale }).isEmpty {
                    throw .badRequest("Undo takes no body (only \"rationale\").")
                }
                let doc = try open()
                guard let name = doc.undoLast() else { throw .conflict("There is nothing to undo in this talk.") }
                return .json(["undone": name, "document": summary(doc, host: host)])
            case ["redo"]:
                try only("POST"); try noQuery()
                if !r.body.isEmpty, !(try jsonObject(r.body)).filter({ $0.key != Schema.rationale }).isEmpty {
                    throw .badRequest("Redo takes no body (only \"rationale\").")
                }
                let doc = try open()
                guard let name = doc.redoLast() else { throw .conflict("There is nothing to redo in this talk.") }
                return .json(["redone": name, "document": summary(doc, host: host)])
            case ["captions-transcription"]:
                try only("POST"); try noQuery()
                let body = try jsonObject(r.body)
                guard let op = Operations.endpoints.first(where: { $0.name == "captions_transcribe" }) else { throw .notFound("No captions.") }
                var checked = body; checked["id"] = pathID
                do { try op.params.check(checked, topLevel: true) } catch { throw .badRequest(error.description) }
                let doc = try open()
                guard let slide = UUID(uuidString: body["slide"] as? String ?? ""), let content = doc.talk.content(of: slide) else {
                    throw .notFound("No slide \(body["slide"] as? String ?? "") in this talk.")
                }
                guard case .video(let asset, _, _)? = content.media else {
                    throw APIError(422, "step_failed", "That slide doesn't show a film.", reason: "not_a_film")
                }
                let language = body["language"] as? String ?? doc.talk.settings.spokenLanguage
                let engine = body["engine"] as? String ?? "auto"
                let id = host.jobs.start(kind: "captions_transcribe", label: "job.captions") { [weak host] (h: JobBoard.Handle) async throws(EditError) -> JobBoard.Result in
                    guard let host else { throw EditError("gone", "Drömmer is closing.") }
                    let set = try await host.transcribeFilm(doc, asset: asset, language: language, engine: engine) { h.progress($0) }
                    // Milliseconds, as captions_set takes them (whole, never overlapping after rounding).
                    var cues: [[String: Any]] = []
                    var lastEnd = 0
                    for c in set.cues {
                        let start = max(lastEnd, Int((c.start * 1000).rounded())), end = Int((c.end * 1000).rounded())
                        guard end > start else { continue }
                        cues.append(["start": start, "end": end, "text": c.text])
                        lastEnd = end
                    }
                    return .json(["captions": ["asset": asset, "language": set.language, "engine": set.engine, "cues": cues] as [String: Any]])
                }
                return .json(["job": host.jobs.read(id) ?? [:]], status: 202)
            case ["image-generation"], ["image-description"]:
                try only("POST"); try noQuery()
                let generate = p.last == "image-generation"
                let body = try jsonObject(r.body)
                guard let op = Operations.endpoints.first(where: { $0.name == (generate ? "generate_image" : "describe_image") }) else { throw .notFound("No such call.") }
                var checked = body; checked["id"] = pathID
                do { try op.params.check(checked, topLevel: true) } catch { throw .badRequest(error.description) }
                let doc = try open()
                // The series' order (SIBLINGS 0e3ae19): schema and what the request points at first, then requirements,
                // then price; nothing runs before all of them pass.
                guard let slide = UUID(uuidString: body["slide"] as? String ?? ""), let content = doc.talk.content(of: slide) else {
                    throw .notFound("No slide \(body["slide"] as? String ?? "") in this talk.")
                }
                if !generate || body["fromCurrent"] as? Bool == true {
                    guard case .image? = content.media else { throw APIError(422, "step_failed", "That slide doesn't show a picture.", reason: "not_an_image") }
                }
                let paid = host.paidService(generate: generate)
                if let refusal = paid.refusal { throw APIError(422, "step_failed", refusal, reason: "cant_describe") }
                // Price: refused as a whole before anything is sent (SIBLINGS "Okänt pris", as Glimmer).
                guard body["allowPaid"] as? Bool == true, paid.keySaved else {
                    throw APIError(402, "paid_not_allowed", paid.keySaved
                        ? "This costs money on the person's \(paid.name) key: pass \"allowPaid\": true (ask them first)."
                        : "No \(paid.name) key is saved in Drömmer (Settings › AI Services), so nothing paid can run.")
                }
                guard body["allowUnknownPrice"] as? Bool == true else {
                    throw APIError(422, "unprocessable", "Drömmer doesn't know the price in advance: pass \"allowUnknownPrice\": true, after asking the person.", reason: "unknown_price")
                }
                let id: String
                if generate {
                    let prompt = body["prompt"] as? String ?? "", fromCurrent = body["fromCurrent"] as? Bool ?? false
                    id = host.jobs.start(kind: "generate_image", label: "job.generateImage", paid: true) { [weak host] (h: JobBoard.Handle) async throws(EditError) -> JobBoard.Result in
                        guard let host else { throw EditError("gone", "Drömmer is closing.") }
                        let asset = try await host.generateImage(doc, slide: slide, prompt: prompt, fromCurrent: fromCurrent, handle: h)
                        return .json(["asset": json(asset) ?? [:], "slide": slide.uuidString])
                    }
                } else {
                    id = host.jobs.start(kind: "describe_image", label: "job.describeImage", paid: true) { [weak host] (h: JobBoard.Handle) async throws(EditError) -> JobBoard.Result in
                        guard let host else { throw EditError("gone", "Drömmer is closing.") }
                        return .json(["description": try await host.describeImage(doc, slide: slide, handle: h), "slide": slide.uuidString])
                    }
                }
                return .json(["job": host.jobs.read(id) ?? [:]], status: 202)
            case let rest where rest.count == 2 && rest[0] == "media":
                try only("GET"); try noQuery()
                let doc = try open()
                guard let asset = doc.talk.asset(rest[1]), let data = doc.mediaBytes(asset.id) else {
                    throw .notFound("No media \(rest[1]) in this talk. GET /api/v1/documents/\(doc.agentID) lists its assets.")
                }
                return .data(data, contentType: AgentRouter.contentType(of: asset))
            case ["library-slides"]:
                try only("POST"); try noQuery()
                let body = try jsonObject(r.body)
                guard let op = Operations.endpoints.first(where: { $0.name == "slide_from_library" }) else { throw .notFound("No library.") }
                // `id` is the path's; the body names the library slide and where it goes.
                if body["id"] != nil { throw .badRequest("The document's id goes in the path, not the body.") }
                var checked = body; checked["id"] = pathID
                do { try op.params.check(checked, topLevel: true) } catch { throw .badRequest(error.description) }
                guard let libraryID = UUID(uuidString: body["library"] as? String ?? "") else { throw .badRequest("library isn't an id.") }
                let placement: Placement
                do { placement = try Operations.placement(Params(body)) } catch { throw .badRequest(error.description) }
                let doc = try open()
                let newID = UUID()
                do { try host.placeFromLibrary(libraryID, in: doc, placement: placement, newID: newID, requestedBy: requester) } catch {
                    throw APIError(error.code == "not_found" ? 404 : 422, error.code == "not_found" ? "not_found" : "step_failed", error.message, reason: error.code)
                }
                return .json(["applied": [["op": "slide_from_library", "id": newID.uuidString]], "document": summary(doc, host: host)])
            case ["handout"]:
                try only("POST"); try noQuery()
                let body = r.body.isEmpty ? [:] : try jsonObject(r.body)
                guard let op = Operations.endpoints.first(where: { $0.name == "handout_export" }) else { throw .notFound("No handout.") }
                var checked = body; checked["id"] = pathID
                do { try op.params.check(checked, topLevel: true) } catch { throw .badRequest(error.description) }
                let doc = try open()
                let options = Handout.Options(language: body["language"] as? String ?? doc.talk.settings.language,
                                              includeSummary: body["includeSummary"] as? Bool ?? false)
                if body["format"] as? String == "pdf" {
                    let name = SafeName.file((doc.talk.settings.title.isEmpty ? doc.agentName : doc.talk.settings.title) + ".pdf", fallback: "Talk.pdf")
                    let id = host.jobs.start(kind: "handout_pdf", label: "job.handoutPDF") { [weak host] (_: JobBoard.Handle) async throws(EditError) -> JobBoard.Result in
                        guard let host else { throw EditError("gone", "Drömmer is closing.") }
                        return .file(try await host.handoutPDF(doc, options: options), contentType: "application/pdf", name: name)
                    }
                    return .json(["job": host.jobs.read(id) ?? [:]], status: 202)
                }
                let (html, omitted) = host.handout(doc, options: options)
                var response = Response.text(html, contentType: "text/html; charset=utf-8")
                response.headers["X-Drommer-Omitted-Media"] = String(omitted)
                return response
            case ["media"]:
                try only("POST"); try noQuery(except: ["name"])
                guard !r.body.isEmpty else { throw .badRequest("Send the image or film's bytes as the body.") }
                let type = r.headers["content-type"]?.lowercased() ?? ""
                if type.hasPrefix("application/json") || type.hasPrefix("text/") {
                    throw APIError(415, "unsupported_media_type", "Send the file's raw bytes (Content-Type image/…, video/… or application/octet-stream), not JSON.")
                }
                let doc = try open()
                do {
                    let asset = try doc.addMedia(r.body, name: r.query["name"] ?? "", requestedBy: requester)
                    return .json(["asset": json(asset) ?? [:]], status: 201)
                } catch {
                    throw APIError(422, error.code, error.message)
                }
            default:
                throw .notFound("No such call. GET \(AgentAPI.guidePath) lists them.")
            }
        default:
            throw .notFound("No such call. GET \(AgentAPI.guidePath) lists them.")
        }
    }

    /// The media type a file is served with, from its name (the package keeps the extension the bytes were read as).
    static func contentType(of asset: MediaAsset) -> String {
        switch (asset.file as NSString).pathExtension.lowercased() {
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "heic": "image/heic"
        case "gif": "image/gif"
        case "webp": "image/webp"
        case "tif", "tiff": "image/tiff"
        case "mp4": "video/mp4"
        case "mov": "video/quicktime"
        case "m4v": "video/x-m4v"
        default: "application/octet-stream"
        }
    }

    // MARK: Steps

    static func steps(_ body: Data, open: () throws(APIError) -> AgentDocument, host: AgentHost, requester: String?) throws(APIError) -> Response {
        let obj = try jsonObject(body)
        if let stray = obj.keys.sorted().first(where: { !["steps", "allowPaid", "allowUnknownPrice", Schema.rationale].contains($0) }) {
            throw .badRequest("A steps request has no field \"\(stray)\". It takes: steps, allowPaid, allowUnknownPrice, rationale.")
        }
        for flag in ["allowPaid", "allowUnknownPrice"] {
            if let v = obj[flag], !((v as? NSNumber)?.isBool ?? false) { throw .badRequest("\"\(flag)\" must be true or false.") }
        }
        guard let raw = obj["steps"] as? [Any], !raw.isEmpty else {
            throw .badRequest("Send {\"steps\": [{\"op\": \"…\", \"params\": {…}}]}. GET /api/v1/operations lists the ops.")
        }
        guard raw.count <= 500 else { throw .badRequest("At most 500 steps per request.") }
        // Each step's shape and schema first, all of them, before the talk is looked up (the series' order).
        var parsed: [(op: Operation, name: String, params: [String: Any])] = []
        for (i, item) in raw.enumerated() {
            guard let step = item as? [String: Any], let name = step["op"] as? String else { throw APIError(400, "bad_request", "Step \(i) needs an \"op\".", step: i) }
            if let stray = step.keys.sorted().first(where: { !["op", "params", Schema.rationale].contains($0) }) {
                throw APIError(400, "bad_request", "Step \(i) has no field \"\(stray)\" (did you mean it inside \"params\"?). A step takes: op, params.", step: i)
            }
            guard let op = Operations.named(name) else {
                let hint = Operations.endpoints.contains(where: { $0.name == name }) ? " It has an endpoint of its own; see its \"call\" in GET /api/v1/operations." : " GET /api/v1/operations lists them."
                throw APIError(404, "not_found", "Step \(i): unknown op \"\(name)\".\(hint)", step: i)
            }
            guard let params = (step["params"] ?? [String: Any]()) as? [String: Any] else {
                throw APIError(400, "bad_request", "Step \(i): \"params\" must be an object.", step: i)
            }
            do { try op.params.check(params, topLevel: true) } catch {
                throw APIError(400, "bad_request", "Step \(i) (\(name)): \(error.description)", step: i)
            }
            parsed.append((op, name, params))
        }
        let doc = try open()
        // Every step is checked and turned into edits against the talk as the steps before it left it; nothing
        // changes until all of them pass, and then they are one undo step.
        var talk = doc.talk
        var edits: [TalkEdit] = []
        var applied: [[String: Any]] = []
        var names: [String] = []
        for (i, (op, name, params)) in parsed.enumerated() {
            let made: (edits: [TalkEdit], created: UUID?)
            do { made = try Operations.edits(for: op, params: params, talk: talk) } catch {
                throw APIError(400, "bad_request", "Step \(i) (\(name)): \(error.description)", step: i)
            }
            do { talk = try talk.applying(made.edits) } catch {
                throw APIError(422, "step_failed", "Step \(i) (\(name)): \(error.message)", step: i, reason: error.code)
            }
            edits += made.edits
            names.append(name)
            var a: [String: Any] = ["op": name]
            if let id = made.created { a["id"] = id.uuidString }
            applied.append(a)
        }
        do { try doc.apply(edits, actionName: host.actionName(for: names), requestedBy: requester) } catch {
            throw APIError(422, "step_failed", error.message, reason: error.code)
        }
        return .json(["applied": applied, "document": summary(doc, host: host)])
    }

    // MARK: Live

    static func presentationCommand(_ body: Data, host: AgentHost, requester: String?) throws(APIError) -> Response {
        let obj = try jsonObject(body)
        guard let op = Operations.endpoints.first(where: { $0.name == "presentation_command" }) else { throw .notFound("No live operations.") }
        do { try op.params.check(obj, topLevel: true) } catch { throw .badRequest(error.description) }
        guard let info = host.presentation else {
            throw APIError(409, "not_available", "No talk is being presented. Only the presenter starts presenting, in the window.", reason: "not_presenting")
        }
        guard info.allowAgentControl else {
            throw APIError(409, "not_available", "The presenter hasn't turned on Allow Agent Control in the presenter window, so agents can't move the talk.", reason: "agent_control_off")
        }
        let name = obj["command"] as? String ?? ""
        let command: SessionCommand
        switch name {
        case "next": command = .next
        case "prev": command = .prev
        case "goto":
            guard let step = (obj["step"] as? NSNumber)?.intValue else { throw .badRequest("goto needs step.") }
            command = .goto(step)
        case "hold": command = .hold
        case "blackout": command = .blackout
        case "timer": command = .timer
        case "video": command = .video
        case "confirm": command = .confirm
        case "dismiss": command = .dismiss
        default: command = .clearInsight
        }
        if obj["step"] != nil, name != "goto" { throw .badRequest("step is only for goto.") }
        let ran: Bool
        do { ran = try host.presentationCommand(command, id: obj["id"] as? String, requestedBy: requester) } catch {
            throw APIError(422, error.code, error.message)
        }
        var d = host.presentation?.json ?? ["presenting": false]
        d["applied"] = ran
        return .json(d)
    }

    // MARK: JSON

    static func jsonObject(_ body: Data) throws(APIError) -> [String: Any] {
        guard let obj = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any] else {
            throw .badRequest("The body isn't a JSON object.")
        }
        return obj
    }

    public static func status(port: UInt16, host: AgentHost) -> [String: Any] {
        var d = plainStatus(port: port, host: host)
        if let debug = host.debugStatus { d["debug"] = debug }
        return d
    }

    static func plainStatus(port: UInt16, host: AgentHost) -> [String: Any] {
        ["app": ["name": AgentAPI.appName, "displayName": AgentAPI.displayName, "version": host.appVersion, "bundleID": host.bundleID],
         "api": AgentAPI.version, "port": Int(port), "pid": Int(host.processID),
         "documents": host.openDocuments.count,
         "jobs": host.jobs.running.map { ["id": $0.id, "kind": $0.kind, "progress": $0.progress] as [String: Any] },
         "providerKeys": host.providerKeys, "linkJournal": ["entries": 0, "broken": 0]]
    }

    static func librarySummary(_ e: LibrarySlide) -> [String: Any] {
        let excerpt = ([e.slide.content.accent, e.slide.content.summary] + e.slide.content.notes).first { !$0.isEmpty } ?? ""
        return ["id": e.id.uuidString, "title": e.title, "subslides": e.subslideCount, "assets": e.assets.count,
                "savedAt": ISO8601DateFormatter().string(from: e.savedAt), "revision": e.revision, "excerpt": String(excerpt.prefix(240))]
    }

    static func summary(_ doc: AgentDocument, host: AgentHost) -> [String: Any] {
        let t = doc.talk
        return ["id": doc.agentID, "name": doc.agentName, "title": t.settings.title, "slides": t.slides.count,
                "subslides": t.slides.reduce(0) { $0 + $1.subslides.count }, "assets": t.assets.count,
                "edited": doc.hasUnsavedChanges, "frontmost": doc.agentID == host.frontmostDocumentID]
    }

    static func json<T: Encodable>(_ value: T) -> [String: Any]? {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(value) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func talkJSON(_ talk: Talk) -> [String: Any] { json(talk) ?? [:] }

    public static var operationsJSON: [[String: Any]] {
        (Operations.all + Operations.endpoints).map { op in
            var d: [String: Any] = ["name": op.name, "title": op.title, "description": op.description, "params": op.params.json,
                                    "paid": op.paid, "undoable": op.undoable, "startsJob": op.startsJob, "tier": op.tier.rawValue]
            // A paid operation carries its price with source and date, or null and priceKnown false (SIBLINGS "Okänt pris").
            if op.paid { d["price"] = NSNull(); d["priceKnown"] = false }
            if let call = op.call { d["call"] = ["method": call.method, "path": call.path] }
            return d
        }
    }
}
