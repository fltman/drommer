import Foundation

/// Swedish (and Danish) turns transcribed by Jämmer on this Mac (SIBLINGS §1–3), through the route agreed with Jämmer
/// and the coordinator on 2026-11-25:
///
///     POST /api/v1/transcribe?language=sv-SE&engine=auto|whisper|pianissimo     (X-Jammer-Agent: 1, X-Sibling: drommer)
///     body: WAV, 16 kHz mono PCM16, one turn ≤ 15 s
///     → 200 {"text", "words", "engine", "model", "ms"}
///     403 sibling_transcription_off · 409 busy · 413 · 422 model_missing (requirement) · 503 model_unavailable
///
/// No document, no window; the audio stays on the Mac. Only a Jämmer of the same kind is used (§5).
public struct JammerTranscriber: TurnTranscriber {
    public let id = "jammer"
    /// Which of Jämmer's engines to ask for.
    public var engine: String
    /// Drömmer's own bundle id: decides which kind of Jämmer it may talk to.
    public var ownBundleID: String
    /// Sends a request (URLSession in the app; a fake Jämmer in tests).
    public var send: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    /// Jämmer's ports (SIBLINGS §1).
    public static let ports: [Int] = [9003] + Array(9301...9319)
    /// Where to look and how long to wait (SIBLINGS, da5b9d2): the first port 1 s, the others about 300 ms, and a busy
    /// sibling (it took the connection but didn't answer in time) once more with 3 s. Tests against a fake sibling set
    /// their own, longer limits and a port outside the siblings' range.
    public var ports: [Int] = JammerTranscriber.ports
    public var firstTimeout: TimeInterval = 1, otherTimeout: TimeInterval = 0.3, busyTimeout: TimeInterval = 3
    public static let longestTurn = 15.0

    public init(engine: String = "auto", ownBundleID: String, send: @escaping @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) {
        self.engine = engine
        self.ownBundleID = ownBundleID
        self.send = send
    }

    public func supports(language: String) async -> Bool {
        ["sv", "da"].contains(language.lowercased().prefix(2))
    }

    /// The kind of a bundle id: release, debug or guest (SIBLINGS §5).
    static func kind(_ id: String) -> String { id.hasSuffix(".debug.guest") ? "guest" : id.hasSuffix(".debug") ? "debug" : "release" }

    /// What a port said when asked for its status.
    enum Probe: Equatable { case refused, busy, answered(Data), other }

    func probe(_ port: Int, timeout: TimeInterval) async -> Probe {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/api/v1/status")!)
        r.timeoutInterval = timeout
        do {
            let (data, http) = try await send(r)
            return http.statusCode == 200 ? .answered(data) : .other
        } catch let e as URLError where e.code == .cannotConnectToHost {
            return .refused      // nobody listens here
        } catch let e as URLError where e.code == .timedOut {
            return .busy         // something took the connection but didn't answer in time
        } catch {
            return .other
        }
    }

    /// Finds Jämmer: the first port whose status says "Jammer" and a bundle id of the same kind. Three cases
    /// (SIBLINGS, da5b9d2; Flimmer 2026-11-26: a Jämmer that was building counted as closed): a refused connection
    /// means nobody is there, at once; a time-out after the connection was taken means a busy sibling, asked once more
    /// with 3 s; a port that answers as another app (or in a way Drömmer doesn't know) isn't asked again.
    public func findPort() async -> Int? {
        for (i, port) in ports.enumerated() {
            var said = await probe(port, timeout: i == 0 ? firstTimeout : otherTimeout)
            if said == .busy { said = await probe(port, timeout: busyTimeout) }
            guard case .answered(let data) = said, let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let app = obj["app"] as? [String: Any], app["name"] as? String == "Jammer" else { continue }
            let theirs = app["bundleID"] as? String
            if let theirs, Self.kind(theirs) == Self.kind(ownBundleID) { return port }
            if theirs == nil, Self.kind(ownBundleID) != "guest" { return port }
        }
        return nil
    }

    public func transcribe(_ turn: AudioTurn) async throws(TranscriptionError) -> TurnText {
        guard turn.seconds <= Self.longestTurn else { throw .failed("The turn is longer than \(Int(Self.longestTurn)) s.") }
        guard let port = await findPort() else { throw .unavailable("Jämmer is not running.") }
        var c = URLComponents(string: "http://127.0.0.1:\(port)/api/v1/transcribe")!
        c.queryItems = [URLQueryItem(name: "language", value: turn.language), URLQueryItem(name: "engine", value: engine)]
        var r = URLRequest(url: c.url!)
        r.httpMethod = "POST"
        r.setValue("1", forHTTPHeaderField: "X-Jammer-Agent")
        r.setValue("drommer", forHTTPHeaderField: "X-Sibling")
        r.setValue("audio/wav", forHTTPHeaderField: "Content-Type")
        r.httpBody = WAV.encode(turn.samples)
        r.timeoutInterval = 10
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await send(r) } catch { throw .unavailable("Jämmer didn't answer: \(error.localizedDescription)") }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let err = obj?["error"] as? [String: Any]
        let message = err?["message"] as? String ?? "Jämmer answered \(http.statusCode)."
        switch http.statusCode {
        case 200:
            guard let text = obj?["text"] as? String else { throw .failed("Jämmer's answer had no text.") }
            let model = obj?["model"] as? String ?? obj?["engine"] as? String ?? engine
            let ms = Int(Date().timeIntervalSince(turn.endedAt) * 1000)
            return TurnText(text: text.trimmingCharacters(in: .whitespacesAndNewlines), engine: "Jämmer (\(model))", milliseconds: max(0, ms))
        case 403 where err?["code"] as? String == "sibling_transcription_off":
            throw .refused("Jämmer doesn't allow siblings to transcribe right now.")
        case 404, 405:
            throw .unavailable("This Jämmer has no turn transcription yet.")
        case 409 where err?["code"] as? String == "stopped":
            // The person stopped the turn in Jämmer's window ("Transcribing for Drömmer…" › Stop).
            throw .refused("The turn was stopped in Jämmer.")
        case 409:
            // One turn at a time, no queue on Jämmer's side (Jämmer 2026-11-25): Drömmer sends turns one by one.
            throw .unavailable("Jämmer is busy with another turn.")
        case 422 where err?["code"] as? String == "model_missing":
            throw .modelMissing(requirement: err?["requirement"] as? String ?? "", message: message)
        case 503:
            throw .unavailable(message)
        default:
            throw .failed(message)
        }
    }
}
