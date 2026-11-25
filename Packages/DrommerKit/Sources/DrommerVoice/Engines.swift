import Foundation

/// The words of one turn, and which engine heard them how fast.
public struct TurnText: Sendable, Equatable {
    public var text: String
    /// The engine's own name for the window ("Jämmer (KB-Whisper)", "this Mac (dictation)").
    public var engine: String
    /// From the end of the turn to the text, in ms (PLAN: measured next to the error rate).
    public var milliseconds: Int

    public init(text: String, engine: String, milliseconds: Int) {
        self.text = text
        self.engine = engine
        self.milliseconds = milliseconds
    }
}

public enum TranscriptionError: Error, Equatable, Sendable {
    /// The engine isn't there right now (not running, not installed, not supported for the language): try the next.
    case unavailable(String)
    /// The engine said no on purpose (Jämmer's switch for siblings): try the next, and say so.
    case refused(String)
    /// The engine needs something installed; the API never installs it.
    case modelMissing(requirement: String, message: String)
    /// It tried and failed.
    case failed(String)
    /// The engine is doing another app's transcription (Jämmer: one at a time, 409 busy).
    case busy(String)

    public var message: String {
        switch self {
        case .unavailable(let m), .refused(let m), .failed(let m), .busy(let m): m
        case .modelMissing(_, let m): m
        }
    }

    /// What an agent gets as the error code (the engine's own, where it gave one).
    public var code: String {
        switch self {
        case .unavailable: "unavailable"
        case .refused: "sibling_transcription_off"
        case .modelMissing: "model_missing"
        case .failed: "failed"
        case .busy: "busy"
        }
    }
}

/// An engine that turns a finished turn into text. Every engine sits behind this, so the choice between Apple,
/// Jämmer's KB-Whisper or Pianissimo, a built-in model or (last, always asking) the cloud never reaches the rest.
public protocol TurnTranscriber: Sendable {
    /// Stable id ("apple", "jammer").
    var id: String { get }
    /// Whether this engine can do the language at all (without trying).
    func supports(language: String) async -> Bool
    func transcribe(_ turn: AudioTurn) async throws(TranscriptionError) -> TurnText
}

/// Tries engines in order (PLAN §2.5: local first). The first that gives text wins; why the others didn't is kept,
/// so the presenter window can say which engine listens and why the first choice didn't.
public struct EngineChain: Sendable {
    public var engines: [any TurnTranscriber]

    public struct Outcome: Sendable, Equatable {
        public var text: TurnText?
        /// Engines passed over, with why.
        public var skipped: [Skip]
    }

    public struct Skip: Sendable, Equatable {
        public var engine: String
        public var error: TranscriptionError
    }

    public init(_ engines: [any TurnTranscriber]) { self.engines = engines }

    public func transcribe(_ turn: AudioTurn) async -> Outcome {
        var skipped: [Skip] = []
        for e in engines {
            guard await e.supports(language: turn.language) else {
                skipped.append(Skip(engine: e.id, error: .unavailable("\(e.id) doesn't do \(turn.language)")))
                continue
            }
            do {
                return Outcome(text: try await e.transcribe(turn), skipped: skipped)
            } catch {
                skipped.append(Skip(engine: e.id, error: error))
            }
        }
        return Outcome(text: nil, skipped: skipped)
    }
}

/// Speech typed instead of spoken, for rehearsing without a microphone (VISION P0: clearly marked).
public struct TypedTurn: Sendable {
    public static func text(_ s: String) -> TurnText { TurnText(text: s, engine: "rehearsal", milliseconds: 0) }
}
