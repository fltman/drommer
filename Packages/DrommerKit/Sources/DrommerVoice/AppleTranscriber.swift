import AVFoundation
import Foundation
import Speech

/// Apple's speech recognition on this Mac, turn by turn: SpeechTranscriber where it has the language, else
/// DictationTranscriber (macOS 27: Swedish only in the latter). Free, nothing leaves the Mac. If Apple's model for the
/// language isn't installed, it says so (`modelMissing`) and never downloads it: that needs the person's yes.
public struct AppleTranscriber: TurnTranscriber {
    public let id = "apple"

    public init() {}

    enum Module { case transcriber, dictation }

    static func locale(_ language: String) -> Locale { Locale(identifier: language.replacingOccurrences(of: "-", with: "_")) }

    static func matches(_ a: Locale, _ b: Locale) -> Bool {
        a.language.languageCode == b.language.languageCode && (a.region == nil || b.region == nil || a.region == b.region)
    }

    func module(for language: String) async -> Module? {
        let l = Self.locale(language)
        if await SpeechTranscriber.supportedLocales.contains(where: { Self.matches($0, l) }) { return .transcriber }
        if await DictationTranscriber.supportedLocales.contains(where: { Self.matches($0, l) }) { return .dictation }
        return nil
    }

    public func supports(language: String) async -> Bool { await module(for: language) != nil }

    /// Which engine this Mac would use for a language, and whether its model is installed (for the window).
    public func status(for language: String) async -> (engine: String, installed: Bool)? {
        let l = Self.locale(language)
        switch await module(for: language) {
        case .transcriber: return ("SpeechTranscriber", await SpeechTranscriber.installedLocales.contains { Self.matches($0, l) })
        case .dictation: return ("DictationTranscriber", await DictationTranscriber.installedLocales.contains { Self.matches($0, l) })
        case nil: return nil
        }
    }

    /// Asks macOS to download and install its speech model for a language. Only from the person's click in Settings ›
    /// Speech (requirement `apple-speech-<language>`); the API never calls this.
    public func install(language: String) async throws {
        let l = Self.locale(language)
        let modules: [any SpeechModule] = switch await module(for: language) {
        case .transcriber: [SpeechTranscriber(locale: l, preset: .transcription)]
        case .dictation: [DictationTranscriber(locale: l, preset: .longDictation)]
        case nil: []
        }
        guard !modules.isEmpty else { return }
        if let request = try await AssetInventory.assetInstallationRequest(supporting: modules) { try await request.downloadAndInstall() }
    }

    public func transcribe(_ turn: AudioTurn) async throws(TranscriptionError) -> TurnText {
        let l = Self.locale(turn.language)
        guard let kind = await module(for: turn.language) else { throw .unavailable("This Mac's speech recognition doesn't do \(turn.language).") }
        guard let status = await status(for: turn.language), status.installed else {
            throw .modelMissing(requirement: "apple-speech-\(l.language.languageCode?.identifier ?? turn.language)",
                                message: "Apple's speech model for \(turn.language) isn't installed on this Mac.")
        }
        do {
            let text: String
            switch kind {
            case .transcriber:
                let module = SpeechTranscriber(locale: l, preset: .transcription)
                text = try await Self.run(module, results: module.results.map { Piece(final: $0.isFinal, text: String($0.text.characters)) }, turn: turn)
            case .dictation:
                // .longDictation: with .shortDictation only volatile results came when a turn ended, never a final one
                // (found 2026-11-25 on Swedish; every turn came back empty).
                let module = DictationTranscriber(locale: l, preset: .longDictation)
                text = try await Self.run(module, results: module.results.map { Piece(final: $0.isFinal, text: String($0.text.characters)) }, turn: turn)
            }
            let name = kind == .transcriber ? "this Mac (SpeechTranscriber)" : "this Mac (dictation)"
            return TurnText(text: text, engine: name, milliseconds: max(0, Int(Date().timeIntervalSince(turn.endedAt) * 1000)))
        } catch let e as TranscriptionError {
            throw e
        } catch {
            throw .failed("This Mac's speech recognition failed: \(error.localizedDescription)")
        }
    }

    struct Piece: Sendable { var final: Bool; var text: String }

    /// Feeds one turn to an analyzer with this module and collects the final text; if an engine gives no final
    /// result for a stretch, its last volatile one stands for it.
    static func run<M: SpeechModule, S: AsyncSequence & Sendable>(_ module: M, results: S, turn: AudioTurn) async throws -> String where S.Element == Piece {
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module]),
              let buffer = convert(turn.samples, to: format) else {
            throw TranscriptionError.failed("The audio couldn't be prepared for speech recognition.")
        }
        let analyzer = SpeechAnalyzer(modules: [module])
        let collect = Task { () -> String in
            var finals: [String] = []
            var pending = ""
            for try await r in results {
                if r.final { if !r.text.isEmpty { finals.append(r.text) }; pending = "" } else { pending = r.text }
            }
            if !pending.isEmpty { finals.append(pending) }
            return finals.joined(separator: " ")
        }
        let (input, feed) = AsyncStream<AnalyzerInput>.makeStream()
        feed.yield(AnalyzerInput(buffer: buffer))
        feed.finish()
        try await analyzer.start(inputSequence: input)
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await collect.value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 16 kHz mono float samples in the analyzer's format.
    static func convert(_ samples: [Float], to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let source = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioTurn.sampleRate, channels: 1, interleaved: false),
              let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(samples.count)) else { return nil }
        input.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { input.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        if format == source { return input }
        guard let converter = AVAudioConverter(from: source, to: format) else { return nil }
        let capacity = AVAudioFrameCount(Double(samples.count) * format.sampleRate / source.sampleRate) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var given = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if given { status.pointee = .endOfStream; return nil }
            given = true
            status.pointee = .haveData
            return input
        }
        return error == nil ? output : nil
    }
}
