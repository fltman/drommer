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
