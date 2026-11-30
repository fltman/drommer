import DrommerCore
import Foundation
import Testing
@testable import DrommerVoice

/// 100 ms blocks of a tone (voice) or silence, at 16 kHz.
func block(_ loud: Bool) -> [Float] { (0..<1600).map { loud ? 0.1 * sin(Float($0) * 0.2) : 0 } }

@Suite struct TurnTests {
    @Test func aPauseEndsATurn() {
        var d = TurnDetector()
        #expect(d.push(block(true)) == .started)
        for _ in 0..<4 { _ = d.push(block(true)) }
        var ended: [Float]?
        for _ in 0..<7 { if case .turn(let t) = d.push(block(false)) { ended = t } }
        #expect(ended != nil, "650 ms of silence after speech ends the turn")
        #expect((ended?.count ?? 0) >= 5 * 1600)
    }

    @Test func aLongTurnIsCutAtEightSeconds() {
        var settings = TurnDetector.Settings()
        settings.cutAtQuietest = false
        var d = TurnDetector(settings: settings)
        var cut = 0
        for i in 0..<85 { if case .turn = d.push(block(true)) { cut = i } }
        #expect(cut == 79, "the 80th block of 100 ms reaches 8 s")
    }

    @Test func aLongTurnIsCutAtItsQuietestMomentAndTheRestCarriesOn() {
        var d = TurnDetector()
        // 6 s of voice, a 150 ms dip, then voice on past the 8 s limit.
        var blocks = Array(repeating: block(true), count: 60)
        blocks.append((0..<2400).map { _ in Float(0.0005) })
        blocks += Array(repeating: block(true), count: 30)
        var turns: [[Float]] = []
        for b in blocks { if case .turn(let t) = d.push(b) { turns.append(t) } }
        for _ in 0..<8 { if case .turn(let t) = d.push(block(false)) { turns.append(t) } }
        #expect(turns.count == 2)
        let first = Double(turns.first?.count ?? 0) / AudioTurn.sampleRate
        #expect(first > 6.0 && first < 6.2, "cut inside the dip at about 6.07 s, not at 8 s (\(first))")
        let total = turns.reduce(0) { $0 + $1.count }
        #expect(total >= 60 * 1600 + 2400 + 30 * 1600, "nothing is lost: the rest begins the next turn")
    }

    @Test func silenceAloneIsCleared() {
        var d = TurnDetector()
        _ = d.push(block(true))   // 100 ms: too little speech to be a turn
        var turns = 0
        for _ in 0..<30 { if case .turn = d.push(block(false)) { turns += 1 } }
        #expect(turns == 0)
    }

    @Test func wavIsPlainPCM() {
        let w = WAV.encode([0, 1, -1])
        #expect(w.count == 44 + 6 && String(decoding: w.prefix(4), as: UTF8.self) == "RIFF")
        #expect(w[22] == 1 && w[34] == 16, "mono, 16 bit")
    }
}

/// A Jämmer that answers like the agreed route (or refuses, or lacks a model).
actor FakeJammer {
    var transcribeStatus = 200
    var transcribeBody: [String: Any] = ["text": " Hej allihop ", "engine": "whisper", "model": "KB-Whisper small", "ms": 420]
    var bundleID = "com.brattoo.jammer.debug"
    var lastRequest: URLRequest?
    func set(status: Int, body: [String: Any]) { transcribeStatus = status; transcribeBody = body }
    func set(bundle: String) { bundleID = bundle }

    func handle(_ r: URLRequest) throws -> (Data, HTTPURLResponse) {
        let url = r.url!
        func reply(_ status: Int, _ obj: [String: Any]) -> (Data, HTTPURLResponse) {
            (try! JSONSerialization.data(withJSONObject: obj), HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        guard url.port == 9301 else { throw URLError(.cannotConnectToHost) }
        if url.path == "/api/v1/status" { return reply(200, ["app": ["name": "Jammer", "bundleID": bundleID]]) }
        lastRequest = r
        return reply(transcribeStatus, transcribeBody)
    }
}

@Suite struct JammerClientTests {
    func client(_ fake: FakeJammer, own: String = "com.brattoo.drommer.debug") -> JammerTranscriber {
        JammerTranscriber(engine: "auto", ownBundleID: own) { r in try await fake.handle(r) }
    }
    let turn = AudioTurn(samples: [Float](repeating: 0.01, count: 16_000), language: "sv-SE")

    @Test func aTurnBecomesText() async throws {
        let fake = FakeJammer()
        let t = try await client(fake).transcribe(turn)
        #expect(t.text == "Hej allihop" && t.engine == "Jämmer (KB-Whisper small)")
        let r = await fake.lastRequest
        #expect(r?.value(forHTTPHeaderField: "X-Sibling") == "drommer" && r?.value(forHTTPHeaderField: "X-Jammer-Agent") == "1")
        #expect(r?.url?.query?.contains("language=sv-SE") == true && r?.httpBody?.prefix(4) == Data("RIFF".utf8))
    }

    @Test func theSwitchInJammerIsRespected() async {
        let fake = FakeJammer()
        await fake.set(status: 403, body: ["error": ["code": "sibling_transcription_off", "message": "off"]])
        await #expect(throws: TranscriptionError.refused("Jämmer doesn't allow siblings to transcribe right now.")) { try await client(fake).transcribe(turn) }
    }

    @Test func aMissingModelIsNamed() async {
        let fake = FakeJammer()
        await fake.set(status: 422, body: ["error": ["code": "model_missing", "message": "Install KB-Whisper", "requirement": "kb-whisper-small"]])
        await #expect(throws: TranscriptionError.modelMissing(requirement: "kb-whisper-small", message: "Install KB-Whisper")) { try await client(fake).transcribe(turn) }
    }

    @Test func onlyTheSameKindOfJammer() async {
        let fake = FakeJammer()
        await fake.set(bundle: "com.brattoo.jammer")
        let port = await client(fake).findPort()
        #expect(port == nil, "a Debug Drömmer never talks to a release Jämmer")
        let release = await client(fake, own: "com.brattoo.drommer").findPort()
        #expect(release == 9301)
    }

    @Test func englishIsNotJammersJob() async {
        #expect(await JammerTranscriber(ownBundleID: "x") { _ in throw URLError(.badURL) }.supports(language: "en-US") == false)
    }
}

struct Stub: TurnTranscriber {
    let id: String
    let result: Result<String, TranscriptionError>
    func supports(language: String) async -> Bool { true }
    func transcribe(_ turn: AudioTurn) async throws(TranscriptionError) -> TurnText {
        switch result {
        case .success(let s): return TurnText(text: s, engine: id, milliseconds: 1)
        case .failure(let e): throw e
        }
    }
}

@Suite struct ChainTests {
    @Test func fallsBackAndSaysWhy() async {
        let chain = EngineChain([Stub(id: "apple", result: .failure(.modelMissing(requirement: "apple-speech-sv", message: "not installed"))),
                                 Stub(id: "jammer", result: .failure(.refused("off"))),
                                 Stub(id: "built-in", result: .success("hej"))])
        let o = await chain.transcribe(AudioTurn(samples: [0], language: "sv-SE"))
        #expect(o.text?.text == "hej" && o.text?.engine == "built-in")
        #expect(o.skipped.map(\.engine) == ["apple", "jammer"])
    }

    @Test func nothingWhenAllFail() async {
        let o = await EngineChain([Stub(id: "a", result: .failure(.unavailable("no")))]).transcribe(AudioTurn(samples: [0], language: "sv-SE"))
        #expect(o.text == nil && o.skipped.count == 1)
    }
}

/// A Jämmer that takes whole files as jobs, for the file route's client.
final class FakeFileJammer: @unchecked Sendable {
    let lock = NSLock()
    var log: [String] = []
    var polls = 0
    var uploaded = Data()
    var fail: (Int, String)?
    /// The finished job read for the second time (Jämmer gives the words once).
    var gone: String?
    /// The job never finishes (to stop it).
    var forever = false
    func handle(_ r: URLRequest) -> (Data, HTTPURLResponse) {
        let path = r.url!.path, q = r.url!.query ?? ""
        lock.withLock { log.append("\(r.httpMethod ?? "GET") \(path)\(q.isEmpty ? "" : "?" + q)") }
        func ok(_ s: Int, _ o: Any) -> (Data, HTTPURLResponse) {
            (try! JSONSerialization.data(withJSONObject: o), HTTPURLResponse(url: r.url!, statusCode: s, httpVersion: nil, headerFields: nil)!)
        }
        if path == "/api/v1/status" {
            return r.url!.port == 9003 ? ok(200, ["app": ["name": "Jammer", "bundleID": "com.brattoo.jammer.debug"]]) : ok(404, [:])
        }
        #expect(r.value(forHTTPHeaderField: "X-Sibling") == "drommer" && r.value(forHTTPHeaderField: "X-Jammer-Agent") == "1")
        if let fail { return ok(fail.0, ["error": ["code": fail.1, "message": "no", "requirement": "kb-whisper-small"]]) }
        switch (r.httpMethod, path) {
        case ("POST", "/api/v1/uploads"): return ok(201, ["upload": ["id": "u1", "size": 0]])
        case ("PUT", "/api/v1/uploads/u1"):
            lock.withLock { uploaded.append(r.httpBody ?? Data()) }
            return ok(200, ["upload": ["id": "u1", "size": uploaded.count]])
        case ("POST", "/api/v1/transcribe/file"): return ok(202, ["job": ["id": "j1", "status": "queued", "progress": 0]])
        case ("GET", "/api/v1/jobs/j1"):
            let n = lock.withLock { polls += 1; return polls }
            if n < 3 || forever { return ok(200, ["job": ["id": "j1", "status": "running", "progress": 0.5]]) }
            if let gone { return ok(200, ["job": ["id": "j1", "status": "done", "progress": 1, "result": ["gone": true, "why": gone]]]) }
            return ok(200, ["job": ["id": "j1", "status": "done", "progress": 1, "result": [
                "words": [["text": "Hej", "start": 0.0, "end": 0.4, "confidence": 0.9], ["text": "alla.", "start": 0.4, "end": 0.9, "confidence": 0.9]],
                "text": "Hej alla.", "engine": "pianissimo", "model": "pianissimo-sv", "language": "sv-SE"]]])
        case ("DELETE", "/api/v1/jobs/j1"): return ok(200, [:])
        default: return ok(404, ["error": ["code": "not_found", "message": "?"]])
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct JammerFileTests {
    func client(_ j: FakeFileJammer) -> JammerFileTranscriber {
        var c = JammerFileTranscriber(ownBundleID: "com.brattoo.drommer.debug") { r in j.handle(r) }
        c.pollInterval = .milliseconds(1)
        return c
    }

    @Test func aSmallFileGoesInTheBodyAndTheWordsComeBack() async throws {
        let j = FakeFileJammer()
        let r = try await client(j).transcribe(Data(repeating: 1, count: 1000), contentType: "audio/mp4", language: "sv-SE")
        #expect(r.words.map(\.text) == ["Hej", "alla."] && r.engine == "pianissimo-sv")
        #expect(j.log.contains("POST /api/v1/transcribe/file?language=sv-SE&engine=auto"))
        #expect(!j.log.contains { $0.contains("uploads") }, "no upload for a small file")
        #expect(Captions.cues(from: r.words).first?.text == "Hej alla.")
    }

    @Test func aBigFileGoesInChunksNeverAsAPath() async throws {
        let j = FakeFileJammer()
        var c = client(j); c.directLimit = 100; c.chunkSize = 64
        let audio = Data((0..<300).map { UInt8($0 % 256) })
        _ = try await c.transcribe(audio, contentType: "audio/mp4", language: "sv-SE")
        #expect(j.uploaded == audio)
        #expect(j.log.filter { $0.hasPrefix("PUT /api/v1/uploads/u1?offset=") }.count == 5)
        #expect(j.log.contains("PUT /api/v1/uploads/u1?offset=256"))
    }

    @Test func refusalsAreNamed() async {
        let j = FakeFileJammer(); j.fail = (403, "sibling_transcription_off")
        await #expect(throws: TranscriptionError.refused("Jämmer doesn't allow siblings to transcribe right now.")) {
            try await client(j).transcribe(Data([1]), contentType: "audio/mp4", language: "sv-SE")
        }
        j.fail = (422, "model_missing")
        do { _ = try await client(j).transcribe(Data([1]), contentType: "audio/mp4", language: "sv-SE"); Issue.record("should throw") }
        catch { if case .modelMissing(let req, _) = error { #expect(req == "kb-whisper-small") } else { Issue.record("\(error)") } }
    }

    @Test func wordsAlreadyFetchedOrExpiredAreAnErrorNotEmptyCaptions() async {
        for why in ["fetched", "expired"] {
            let j = FakeFileJammer(); j.gone = why
            do { _ = try await client(j).transcribe(Data([1]), contentType: "audio/mp4", language: "sv-SE"); Issue.record("should throw") }
            catch { if case .failed(let m) = error { #expect(m.contains("Transcribe again")) } else { Issue.record("\(error)") } }
        }
    }

    @Test func stoppingSendsDeleteToJammer() async throws {
        let j = FakeFileJammer(); j.forever = true
        // As URLSession does: a request made inside a cancelled task fails at once and never leaves.
        var c = JammerFileTranscriber(ownBundleID: "com.brattoo.drommer.debug") { r in
            if Task.isCancelled { throw CancellationError() }
            return j.handle(r)
        }
        c.pollInterval = .milliseconds(1)
        let task = Task { try await c.transcribe(Data([1]), contentType: "audio/mp4", language: "sv-SE") }
        // Until Drömmer has polled the job once, in cancellable steps; the suite's time limit is the only ceiling.
        while !j.lock.withLock({ j.log.contains("GET /api/v1/jobs/j1") }) { try await Task.sleep(for: .milliseconds(1)) }
        task.cancel()
        _ = await task.result
        #expect(j.lock.withLock { j.log.contains("DELETE /api/v1/jobs/j1") }, "Stop in Drömmer stops the job in Jämmer")
    }
}

/// Sibling discovery's three cases (SIBLINGS da5b9d2): refused is "not running" at once, a time-out after the
/// connection was taken is a busy sibling asked once more with the longer limit, and another app isn't asked again.
/// The fake ports are outside the siblings' range, with the test's own (longer) limits.
@Suite struct DiscoveryTests {
    final class Log: @unchecked Sendable {
        let lock = NSLock()
        var calls: [(port: Int, timeout: TimeInterval)] = []
        func add(_ p: Int, _ t: TimeInterval) -> Int { lock.withLock { calls.append((p, t)); return calls.filter { $0.port == p }.count } }
        func count(_ p: Int) -> Int { lock.withLock { calls.filter { $0.port == p }.count } }
        func timeouts(_ p: Int) -> [TimeInterval] { lock.withLock { calls.filter { $0.port == p }.map(\.timeout) } }
    }

    static func status(_ name: String, _ r: URLRequest) -> (Data, HTTPURLResponse) {
        (try! JSONSerialization.data(withJSONObject: ["app": ["name": name, "bundleID": name == "Jammer" ? "com.brattoo.jammer.debug" : "com.brattoo.flimmer.debug"]]),
         HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    /// 49901 refuses, 49902 is another app, 49903 is Jämmer busy once, 49904 is Jämmer busy twice.
    func client(_ log: Log, ports: [Int]) -> JammerTranscriber {
        var c = JammerTranscriber(ownBundleID: "com.brattoo.drommer.debug") { r in
            let port = r.url!.port!, n = log.add(port, r.timeoutInterval)
            switch port {
            case 49901: throw URLError(.cannotConnectToHost)
            case 49902: return Self.status("Flimmer", r)
            case 49903: if n == 1 { throw URLError(.timedOut) }; return Self.status("Jammer", r)
            default: throw URLError(.timedOut)
            }
        }
        c.ports = ports
        c.firstTimeout = 5; c.otherTimeout = 5; c.busyTimeout = 15   // the test's own, longer limits
        return c
    }

    @Test func aBusyJammerIsAskedOnceMore() async {
        let log = Log()
        #expect(await client(log, ports: [49901, 49902, 49903]).findPort() == 49903)
        #expect(log.count(49901) == 1)          // refused: not running, at once
        #expect(log.count(49902) == 1)          // another app: not asked again
        #expect(log.timeouts(49903) == [5, 15]) // busy: once more, with the longer limit
    }

    @Test func busyTwiceIsNotRunning() async {
        let log = Log()
        #expect(await client(log, ports: [49904]).findPort() == nil)
        #expect(log.timeouts(49904) == [5, 15])  // two tries, then "not running"
    }

    @Test func theRealLimitsAreTheSeriesOnes() {
        let c = JammerTranscriber(ownBundleID: "com.brattoo.drommer") { _ in throw URLError(.cannotConnectToHost) }
        #expect(c.firstTimeout == 1 && c.otherTimeout == 0.3 && c.busyTimeout == 3 && c.ports.first == 9003)
    }
}

/// FLASH-AND-STOP-REVIEW S5: Stop pressed while Jämmer's "done" was on its way. The job is finished and Jämmer gives
/// the words only once: they come back marked, and nothing is sent to stop a job that is over.
@Suite struct JammerStopAfterDoneTests {
    final class Holder: @unchecked Sendable {
        let lock = NSLock()
        var task: Task<JammerFileTranscriber.Result, Error>?
    }

    @Test func wordsThatCameBeforeStopAreKeptAndSaidSo() async throws {
        let j = FakeFileJammer()
        let holder = Holder()
        var c = JammerFileTranscriber(ownBundleID: "com.brattoo.drommer.debug") { r in
            let answer = j.handle(r)
            // The finished job's answer has come; Stop is pressed now.
            if String(decoding: answer.0, as: UTF8.self).contains("\"done\"") { holder.lock.withLock { holder.task }?.cancel() }
            return answer
        }
        c.pollInterval = .milliseconds(1)
        let task = Task { try await c.transcribe(Data([1]), contentType: "audio/mp4", language: "sv-SE") }
        holder.lock.withLock { holder.task = task }
        let r = try await task.value
        #expect(r.stoppedAfterFinishing)
        #expect(r.words.map(\.text) == ["Hej", "alla."])
        #expect(!j.lock.withLock { j.log.contains("DELETE /api/v1/jobs/j1") })
    }
}

/// FLASH-AND-STOP-REVIEW S4: a turn heard before Stop Listening can't start an analysis or reach the stage after it.
@Suite struct ListenGateTests {
    @Test func aTurnFromBeforeStopIsTooLate() {
        var gate = ListenGate()
        let ticket = gate.start()
        #expect(gate.admits(ticket))
        gate.stop()
        #expect(!gate.admits(ticket))      // still being transcribed when Stop came: too late
        let again = gate.start()           // listening again: the old turn stays too late
        #expect(!gate.admits(ticket) && gate.admits(again))
        #expect(gate.admits(nil))          // a typed rehearsal line is never too late
        gate.stop()
        #expect(gate.current == nil)
    }
}
