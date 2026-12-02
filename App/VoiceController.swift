import AppKit
import AudioToolbox
import AVFoundation
import CoreAudio
import DrommerAI
import DrommerCore
import DrommerSession
import DrommerVoice
import Observation

/// Voice during a talk (PLAN §2.5): the microphone, turns, the speech engines (local first: this Mac, then Jämmer via
/// the sibling route), and the live analysis (insight, private support, a suggested next step, a library slide by
/// request). Only the presenter starts the microphone, in the window; an agent never can (SIBLINGS §5).
@MainActor
@Observable
final class VoiceController {
    static let shared = VoiceController()

    enum Listening: Equatable { case off, starting, listening, failed(String) }
    private(set) var listening: Listening = .off
    /// Which engine gave the last text, and how fast ("Jämmer (KB-Whisper) · 640 ms").
    private(set) var engine: String?
    /// Why earlier engines were passed over, for the help text ("this Mac: Swedish model not installed").
    private(set) var skipped: [String] = []
    /// Live analysis with the AI provider; off: the limited rehearsal engine (no AI, nothing leaves the Mac).
    var liveAnalysis = false
    private(set) var lastTurnMilliseconds: Int?
    /// How loud the microphone is while listening, 0…1 (−60 to 0 dBFS), at most ten times a second: the person sees
    /// that it hears them before the first turn ends (COMFORT 28). Only `MicLevel` reads it.
    private(set) var level: Float = 0

    @ObservationIgnored private var engineAudio: AVAudioEngine?
    /// Turns wait here and go to the engine one at a time (Jämmer takes one turn at a time); at most two wait, the
    /// oldest is dropped (a turn that old would only bring a stale suggestion).
    @ObservationIgnored private var waiting: [(AudioTurn, Int, ListenGate.Ticket?)] = []
    /// Which listening a turn belongs to: after Stop Listening, a turn still being transcribed or analysed starts no
    /// analysis and reaches nothing on the stage (S4).
    @ObservationIgnored private var gate = ListenGate()
    /// Analyses still out, by number: Stop cancels them (a paid request stops at once).
    @ObservationIgnored private var analyses: [Int: Task<Void, Never>] = [:]
    @ObservationIgnored private var working = false
    @ObservationIgnored private var analysisNumber = 0
    @ObservationIgnored private let audioQueue = DispatchQueue(label: "drommer.voice")

    var controller: PresentationController { PresentationController.shared }

    func jammer() -> JammerTranscriber {
        JammerTranscriber(engine: "auto", ownBundleID: Bundle.main.bundleIdentifier ?? "com.brattoo.drommer") { r in
            let (d, resp) = try await LocalHTTP.session.data(for: r)   // Jämmer on 127.0.0.1: nothing cached (COMFORT 620092e)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (d, http)
        }
    }

    /// The engines in order for this talk's spoken language. Swedish asks Jämmer first when it runs with sibling
    /// transcription on (KB-Whisper 0–2.7 %, Pianissimo 1.3–4 % against Apple's 5–7 %; docs/SPEECH.md); otherwise Apple.
    func chain() -> EngineChain {
        spokenLanguage == "sv-SE" ? EngineChain([jammer(), AppleTranscriber()]) : EngineChain([AppleTranscriber(), jammer()])
    }

    var spokenLanguage: String {
        let l = controller.session?.talk.settings.spokenLanguage ?? "en"
        return l == "sv" ? "sv-SE" : "en-US"
    }

    // MARK: The microphone

    func toggleListening() {
        if case .listening = listening { stop() } else { Task { await start() } }
    }

    func start() async {
        guard controller.isPresenting, listening != .listening, listening != .starting else { return }
        listening = .starting
        let allowed = await AVCaptureDevice.requestAccess(for: .audio)
        guard allowed else { listening = .failed(L10n.t("voice.noPermission")); return }
        let e = AVAudioEngine()
        let input = e.inputNode
        // The microphone chosen in the voice bar, while it is connected; otherwise the system's default input.
        if let device = Microphone.shared.forListening, let unit = input.audioUnit {
            var id = device
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioTurn.sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: format, to: target) else {
            listening = .failed(L10n.t("voice.noMicrophone")); return
        }
        nonisolated(unsafe) var detector = TurnDetector()
        nonisolated(unsafe) var levelPosted: UInt64 = 0
        let language = spokenLanguage
        let queue = audioQueue
        // macOS 27 deprecates the tap without an error; its replacement is NS_REFINED_FOR_SWIFT, but this SDK ships no
        // Swift refinement, so the refined method is called by its underlying name (it throws; `error: ()` is how the
        // importer spells the NSError** it turned into a throw).
        do {
        try input.__installTap(onBus: 0, bufferSize: 4096, format: format, error: ()) { buffer, _ in
            // Off the main thread: convert to 16 kHz mono and look for the end of a turn.
            let frames = AVAudioFrameCount(Double(buffer.frameLength) * target.sampleRate / format.sampleRate) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: frames) else { return }
            nonisolated(unsafe) var given = false
            var error: NSError?
            converter.convert(to: out, error: &error) { _, status in
                if given { status.pointee = .noDataNow; return nil }
                given = true; status.pointee = .haveData; return buffer
            }
            guard error == nil, let data = out.floatChannelData else { return }
            let samples = Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
            queue.async {
                let now = DispatchTime.now().uptimeNanoseconds
                if now &- levelPosted > 100_000_000, !samples.isEmpty {
                    levelPosted = now
                    let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
                    let db = 20 * log10(max(rms, 1e-6))
                    let level = min(1, max(0, (db + 60) / 60))
                    Task { @MainActor in VoiceController.shared.heardLevel(level) }
                }
                if case .turn(let turn) = detector.push(samples) {
                    let audio = AudioTurn(samples: turn, language: language)
                    Task { @MainActor in VoiceController.shared.heard(audio) }
                }
            }
        }
        } catch {
            listening = .failed(L10n.f("voice.couldntStart", error.localizedDescription))
            return
        }
        do {
            try e.start()
            engineAudio = e
            _ = gate.start()
            listening = .listening
            warmUp(language)
        } catch {
            input.removeTap(onBus: 0)
            listening = .failed(L10n.f("voice.couldntStart", error.localizedDescription))
        }
    }

    /// Jämmer's first turn starts loading its model (16 s for Pianissimo, Jämmer measured): a second of near-silence
    /// first, through the same one-at-a-time queue, so the load starts before the talk's first turn. Its text is dropped.
    private func warmUp(_ language: String) {
        guard language == "sv-SE", !working else { return }
        working = true
        let j = jammer()
        Task {
            if await j.supports(language: language) {
                // Very quiet noise (about −60 dBFS), not exact zeros, which a decoder may refuse (Jämmer's advice).
                // With engine=auto KB-Whisper answers at once and Pianissimo loads behind it; any answer counts.
                let hush = (0..<Int(AudioTurn.sampleRate)).map { _ in Float.random(in: -0.001...0.001) }
                _ = try? await j.transcribe(AudioTurn(samples: hush, language: language, endedAt: Date()))
            }
            working = false
            nextTurn()
        }
    }

    func stop() {
        gate.stop()
        for t in analyses.values { t.cancel() }
        analyses.removeAll()
        controller.setAnalyzing(false)
        waiting.removeAll()
        engineAudio?.inputNode.removeTap(onBus: 0)
        engineAudio?.stop()
        engineAudio = nil
        listening = .off
        level = 0
    }

    /// A level from the tap; one that comes in after Stop Listening is dropped.
    private func heardLevel(_ l: Float) {
        guard case .listening = listening else { return }
        level = l
    }

    // MARK: From a turn to the stage

    private func heard(_ turn: AudioTurn) {
        guard controller.isPresenting else { return }
        waiting.append((turn, controller.session?.state.epoch ?? 0, gate.current))
        if waiting.count > 2 { waiting.removeFirst(waiting.count - 2) }
        nextTurn()
    }

    private func nextTurn() {
        guard !working, !waiting.isEmpty, case .listening = listening else { return }
        let (turn, epoch, ticket) = waiting.removeFirst()
        working = true
        Task {
            let outcome = await chain().transcribe(turn)
            working = false
            skipped = outcome.skipped.map { "\($0.engine): \($0.error.message)" }
            if let text = outcome.text, !text.text.isEmpty {
                engine = text.engine
                lastTurnMilliseconds = text.milliseconds
                utterance(text.text, source: .live, epoch: epoch, ticket: ticket)
            } else if outcome.text == nil {
                engine = nil
            }
            nextTurn()
        }
    }

    /// A line typed in the presenter window, for rehearsing without a microphone (clearly marked as text).
    /// Whether it was taken: a line that wasn't stays in the field (COMFORT 8).
    @discardableResult
    func typed(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let epoch = controller.session?.state.epoch else { return false }
        utterance(t, source: .text, epoch: epoch)
        return true
    }

    /// Records the utterance and analyses it. A newer utterance supersedes an analysis still running; a result made for
    /// an older picture is dropped by the session (presenter-2 `analysisNumber` and epochs).
    private func utterance(_ text: String, source: Transcript.Source, epoch: Int, ticket: ListenGate.Ticket? = nil) {
        guard var s = controller.session else { return }
        s.addTranscript(Transcript(text: text, source: source, step: s.state.step))
        controller.update(s)
        // Heard before Stop Listening: it stays in the transcript, but starts no analysis (S4).
        guard gate.admits(ticket) else { return }
        analysisNumber += 1
        let number = analysisNumber
        let talk = s.talk
        let current = s.currentContent
        let next: SlideContent? = s.state.detour == nil && s.steps.indices.contains(s.state.step + 1) ? talk.content(of: s.steps[s.state.step + 1].subslide ?? s.steps[s.state.step + 1].slide) : nil
        let recent = s.state.transcripts.suffix(6).map(\.text)
        let shown = s.state.shownInsights ?? []
        let useAI = liveAnalysis && source != .rehearsal
        controller.setAnalyzing(true)
        analyses[number] = Task {
            defer { analyses[number] = nil }
            let result: Result<Analysis, AIError>
            if useAI, let model = model() {
                do throws(AIError) { result = .success(try await LiveAnalysis.analyze(text, talk: talk, current: current, next: next, recent: recent, shown: shown, model: model)) }
                catch { result = .failure(error) }
            } else if useAI {
                result = .failure(AIError(.noKey, L10n.f("voice.noKey", AIChoice.textProvider.name)))
            } else {
                var words = RehearsalAnalysis.Words()
                words.advanceReason = L10n.t("rehearsal.advanceReason")
                words.stayReason = L10n.t("rehearsal.stayReason")
                words.advanceCoach = L10n.t("rehearsal.advanceCoach")
                words.stayCoach = L10n.t("rehearsal.stayCoach")
                words.libraryReason = L10n.t("rehearsal.libraryReason")
                result = .success(RehearsalAnalysis.analyze(text, current: current, next: next, words: words))
            }
            // Superseded by a newer utterance, or Listen stopped meanwhile: nothing reaches the stage.
            guard number == analysisNumber, gate.admits(ticket), !Task.isCancelled else { return }
            switch result {
            case .success(let a):
                controller.applyAnalysis(a, epoch: epoch, utterance: text)
                if let request = a.slideRequest { await findLibrarySlide(request, epoch: epoch, ticket: ticket) }
            case .failure(let e):
                controller.setAnalyzing(false, error: e.message)
            }
        }
    }

    // MARK: Insight Now

    /// How many of this step's latest utterances Insight Now reads (aipresenterv5: the last four phrases).
    static let insightNowUtterances = 4

    /// Why Insight Now can't run now, or nil: it needs live analysis on the chosen text service, and something said on
    /// this step.
    var insightNowUnavailable: String? {
        guard let s = controller.session else { return L10n.t("reason.notPresenting") }
        guard liveAnalysis else { return L10n.t("insightNow.needsLive") }
        guard model() != nil else { return AIChoice.noKeyMessage }
        guard s.state.transcripts.contains(where: { $0.step == s.state.step }) else { return L10n.t("insightNow.nothingSaid") }
        return nil
    }

    /// Insight Now (aipresenterv5's manual trigger): this step's latest utterances, analysed at once on the chosen text
    /// service, also when nothing new was said since the last insight. It only lifts an insight: it suggests no move
    /// and asks for no library slide. A newer utterance supersedes it, as it supersedes any analysis.
    func insightNow() {
        guard insightNowUnavailable == nil, let s = controller.session, let model = model() else { NSSound.beep(); return }
        let said = s.state.transcripts.filter { $0.step == s.state.step }.suffix(Self.insightNowUtterances).map(\.text)
        let latest = said.joined(separator: " ")
        analysisNumber += 1
        let number = analysisNumber, epoch = s.state.epoch, talk = s.talk, current = s.currentContent
        let recent = s.state.transcripts.suffix(6).map(\.text).filter { !said.contains($0) }
        let shown = s.state.shownInsights ?? []
        controller.setAnalyzing(true)
        analyses[number] = Task {
            defer { analyses[number] = nil }
            let result: Result<Analysis, AIError>
            do throws(AIError) { result = .success(try await LiveAnalysis.analyze(latest, talk: talk, current: current, next: nil, recent: recent, shown: shown, model: model)) }
            catch { result = .failure(error) }
            guard number == analysisNumber, !Task.isCancelled else { return }
            switch result {
            case .success(var a):
                a.advance = false
                a.slideRequest = nil
                let before = controller.session?.state.insight
                controller.applyAnalysis(a, epoch: epoch, utterance: latest)
                // Nothing new to lift (empty, or one already shown on this step): said, so the press isn't lost.
                if controller.session?.state.insight == before { controller.setAnalyzing(false, error: nil); Announce.say(L10n.t("insightNow.nothingNew")) }
            case .failure(let e):
                controller.setAnalyzing(false, error: e.message)
            }
        }
    }

    /// An explicit spoken request: with live analysis the AI picks the slide from the whole library; without it the
    /// library's own search does, on this Mac. It shows on top of the talk.
    private func findLibrarySlide(_ request: String, epoch: Int, ticket: ListenGate.Ticket?) async {
        guard let talk = controller.session?.talk else { return }
        controller.setSlideSearch(request)
        let found: LibrarySlide?
        if liveAnalysis, let model = model() {
            do { found = try await SlideRequest.find(request, in: LibraryController.shared.library, language: talk.settings.language, model: model) } catch {
                controller.setSlideSearch(nil)
                controller.setAnalyzing(false, error: error.message)
                return
            }
        } else {
            found = RehearsalAnalysis.findLocally(request, in: LibraryController.shared.library)
        }
        guard controller.session?.state.epoch == epoch, controller.session?.state.slideSearch == request else { return }
        controller.setSlideSearch(nil)
        guard gate.admits(ticket), !Task.isCancelled else { return }   // Listen stopped while it searched (S4)
        if let found {
            controller.openDetour(found, query: request)
        } else {
            controller.lastRequest = L10n.t("voice.noLibrarySlide")
        }
    }

    /// The text model, when there is a key and the person has accepted that text goes to the provider.
    private func model() -> (any TextModel)? {
        guard AIChoice.textAccepted else { return nil }
        return AIChoice.textModel()
    }

    /// Turning live analysis on says first where the text goes, once per service (PROVIDERS rule 7, the text exemption).
    func setLiveAnalysis(_ on: Bool) {
        guard on else { liveAnalysis = false; return }
        guard AIChoice.hasTextKey else {
            controller.setAnalyzing(false, error: AIChoice.noKeyMessage)
            SettingsWindow.show(.services)
            return
        }
        guard AIChoice.acceptText(title: "notice.textTitle") else { return }
        liveAnalysis = true
    }
}
