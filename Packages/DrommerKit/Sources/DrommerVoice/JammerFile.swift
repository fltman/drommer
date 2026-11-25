import DrommerCore
import Foundation

/// A whole film's sound transcribed by Jämmer once, for captions (agreed with Jämmer and the coordinator 2026-11-25):
///
///     POST /api/v1/transcribe/file?language=sv-SE&engine=auto      body: the audio (m4a or WAV), or {"upload": id}
///     → 202 {"job": {...}};  GET /api/v1/jobs/{id} until done;  DELETE /api/v1/jobs/{id} stops it
///     result: {"words": [{text, start, end, confidence}], "text", "engine", "model", "language"} on the FIRST read of
///     the finished job only; after that {"gone": true, "why": "fetched"|"expired"} (expires 10 min after it ends)
///     Jämmer 9e16384; errors 400 bad_request, 403 sibling_transcription_off, 404 unknown upload, 409 busy, 413 too_large,
///     422 model_missing / unsupported_language; a job may end failed {error} or canceled (Stop in Jämmer's window)
///
/// No document and no window; the audio is never sent as a path. Big files go in chunks through /api/v1/uploads.
/// One job at a time (409 busy). Local engines only, free.
public struct JammerFileTranscriber: Sendable {
    /// Up to this many bytes go in the request itself; more go through /api/v1/uploads in chunks of `chunkSize`.
    public var directLimit = 64 * 1024 * 1024
    public var chunkSize = 64 * 1024 * 1024
    public static let longest: TimeInterval = 2 * 3600

    let turns: JammerTranscriber
    var send: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse) { turns.send }
    /// How long to wait between polls (shorter in tests).
    public var pollInterval: Duration = .seconds(1)

    public init(ownBundleID: String, send: @escaping @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) {
        turns = JammerTranscriber(ownBundleID: ownBundleID, send: send)
    }

    public struct Result: Sendable, Equatable {
        public var words: [Captions.Word]
        public var engine: String
        public var language: String
        /// Stop came after Jämmer had finished (FLASH-AND-STOP-REVIEW S5): the job is done, and Jämmer gives its words
        /// only once, so they are used, and the window says it was already finished (Undo takes them back).
        public var stoppedAfterFinishing = false
    }

    func request(_ port: Int, _ method: String, _ path: String, query: [URLQueryItem] = [], body: Data? = nil, type: String? = nil) -> URLRequest {
        var c = URLComponents(string: "http://127.0.0.1:\(port)\(path)")!
        if !query.isEmpty { c.queryItems = query }
        var r = URLRequest(url: c.url!)
        r.httpMethod = method
        r.setValue("1", forHTTPHeaderField: "X-Jammer-Agent")
        r.setValue("drommer", forHTTPHeaderField: "X-Sibling")
        if let type { r.setValue(type, forHTTPHeaderField: "Content-Type") }
        r.httpBody = body
        r.timeoutInterval = 60
        return r
    }

    static func error(_ data: Data, _ http: HTTPURLResponse) -> TranscriptionError {
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let err = obj?["error"] as? [String: Any]
        let code = err?["code"] as? String, message = err?["message"] as? String ?? "Jämmer answered \(http.statusCode)."
        switch (http.statusCode, code) {
        case (403, "sibling_transcription_off"?): return .refused("Jämmer doesn't allow siblings to transcribe right now.")
        case (404, _), (405, _): return .unavailable("This Jämmer can't transcribe a whole file yet.")
        case (409, _): return .busy(message.isEmpty ? "Jämmer is busy with another transcription; try again in a moment." : "Jämmer is busy: \(message)")
        case (413, _): return .failed("The film is longer than Jämmer takes (about two hours).")
        case (422, "unsupported_language"?): return .unavailable("Jämmer's engine doesn't take this language; try again with engine auto.")
        case (422, "model_missing"?): return .modelMissing(requirement: err?["requirement"] as? String ?? "", message: message)
        case (507, _): return .failed("Jämmer's disk is full.")
        default: return .failed(message)
        }
    }

    /// Whether a Jämmer of the same kind answers (the requirement), asked before any work is done.
    public func isAvailable() async -> Bool { await turns.findPort() != nil }

    /// Sends the audio (directly, or in chunks), waits for the job and returns the words. `progress` gets 0…1.
    /// Cancelling the task stops the job in Jämmer.
    public func transcribe(_ audio: Data, contentType: String, language: String, engine: String = "auto",
                           progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws(TranscriptionError) -> Result {
        guard let port = await turns.findPort() else { throw .unavailable("Jämmer is not running.") }
        let query = [URLQueryItem(name: "language", value: language), URLQueryItem(name: "engine", value: engine)]
        var start: URLRequest
        if audio.count <= directLimit {
            start = request(port, "POST", "/api/v1/transcribe/file", query: query, body: audio, type: contentType)
        } else {
            let id = try await upload(audio, port: port, progress: progress)
            start = request(port, "POST", "/api/v1/transcribe/file", query: query,
                            body: try? JSONSerialization.data(withJSONObject: ["upload": id]), type: "application/json")
        }
        start.timeoutInterval = 300
        let (data, http) = try await call(start)
        guard http.statusCode == 202, let job = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["job"] as? [String: Any],
              let jobID = job["id"] as? String else { throw Self.error(data, http) }
        return try await wait(jobID, port: port, language: language, progress: progress)
    }

    func call(_ r: URLRequest) async throws(TranscriptionError) -> (Data, HTTPURLResponse) {
        do { return try await send(r) } catch { throw .unavailable("Jämmer didn't answer: \(error.localizedDescription)") }
    }

    func upload(_ audio: Data, port: Int, progress: @escaping @Sendable (Double) -> Void) async throws(TranscriptionError) -> String {
        let (d, h) = try await call(request(port, "POST", "/api/v1/uploads"))
        guard (200..<300).contains(h.statusCode), let up = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["upload"] as? [String: Any],
              let id = up["id"] as? String else { throw Self.error(d, h) }
        var offset = 0
        while offset < audio.count {
            if Task.isCancelled { await stopInJammer("/api/v1/uploads/\(id)", port: port); throw .failed("Stopped.") }
            let end = min(audio.count, offset + chunkSize)
            let (cd, ch) = try await call(request(port, "PUT", "/api/v1/uploads/\(id)", query: [URLQueryItem(name: "offset", value: String(offset))],
                                                   body: audio.subdata(in: offset..<end), type: "application/octet-stream"))
            guard (200..<300).contains(ch.statusCode) else { throw Self.error(cd, ch) }
            offset = end
            progress(0.2 * Double(offset) / Double(audio.count))
        }
        return id
    }

    /// Tells Jämmer to stop, from outside the cancelled task: URLSession refuses a request made inside a cancelled
    /// task, so a DELETE sent from there never left (the live run of 2026-11-25 showed Jämmer still working).
    func stopInJammer(_ path: String, port: Int) async {
        let r = request(port, "DELETE", path), send = self.send
        await Task.detached { _ = try? await send(r) }.value
    }

    func wait(_ job: String, port: Int, language: String, progress: @escaping @Sendable (Double) -> Void) async throws(TranscriptionError) -> Result {
        while true {
            if Task.isCancelled {
                await stopInJammer("/api/v1/jobs/\(job)", port: port)
                throw .failed("Stopped.")
            }
            let d: Data, h: HTTPURLResponse
            do throws(TranscriptionError) { (d, h) = try await call(request(port, "GET", "/api/v1/jobs/\(job)")) } catch {
                // A poll cut off by Stop is a stop, not a lost Jämmer.
                if Task.isCancelled { await stopInJammer("/api/v1/jobs/\(job)", port: port); throw .failed("Stopped.") }
                throw error
            }
            guard h.statusCode == 200, let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { throw Self.error(d, h) }
            let j = obj["job"] as? [String: Any] ?? obj
            switch j["status"] as? String {
            case "queued"?, "running"?:
                progress(0.2 + 0.8 * min(1, max(0, (j["progress"] as? Double) ?? 0)))
            case "done"?:
                let r = j["result"] as? [String: Any] ?? [:]
                // The words come on the first read of the finished job only; later Jämmer says they are gone.
                if r["gone"] as? Bool == true {
                    throw .failed(r["why"] as? String == "expired" ? "Jämmer's words for this film expired before Drömmer read them. Transcribe again."
                                                                  : "Jämmer had already handed these words over. Transcribe again.")
                }
                let words = ((r["words"] as? [[String: Any]]) ?? []).compactMap { w -> Captions.Word? in
                    guard let t = w["text"] as? String, let s = (w["start"] as? NSNumber)?.doubleValue, let e = (w["end"] as? NSNumber)?.doubleValue else { return nil }
                    return Captions.Word(text: t, start: s, end: e)
                }
                return Result(words: words, engine: (r["model"] as? String) ?? (r["engine"] as? String) ?? "jammer", language: (r["language"] as? String) ?? language,
                              stoppedAfterFinishing: Task.isCancelled)
            case "failed"?:
                let e = j["error"] as? [String: Any]
                if e?["code"] as? String == "model_missing" { throw .modelMissing(requirement: e?["requirement"] as? String ?? "", message: (e?["message"] as? String) ?? "Jämmer needs a model installed.") }
                throw .failed((e?["message"] as? String) ?? "Jämmer couldn't transcribe the film.")
            case "canceled"?, "cancelled"?:
                throw .refused("The transcription was stopped in Jämmer.")
            default:
                // An unknown status ends the wait with an error, never waits for ever (SIBLINGS §2).
                throw .failed("Jämmer's job is in a state Drömmer doesn't know (\(j["status"] as? String ?? "none")).")
            }
            try? await Task.sleep(for: pollInterval)
        }
    }
}
