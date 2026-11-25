import Foundation

/// One finished stretch of speech: mono samples at 16 kHz, between two pauses (or cut at the longest turn).
public struct AudioTurn: Sendable, Equatable {
    public static let sampleRate = 16_000.0
    public var samples: [Float]
    /// A BCP-47 language, e.g. "sv-SE" or "en-US".
    public var language: String
    /// When the turn ended (the last voiced sample), for measuring the time to text.
    public var endedAt: Date

    public init(samples: [Float], language: String, endedAt: Date = Date()) {
        self.samples = samples
        self.language = language
        self.endedAt = endedAt
    }

    public var seconds: Double { Double(samples.count) / Self.sampleRate }
}

/// Finds where turns end in live audio (a port of presenter-2 `server/audio-turns.ts`): a turn is committed after a
/// short pause once it has some speech, or when it runs long; silence alone is cleared. The thresholds are
/// presenter-2's and need trying with the speaker's microphone and room.
public struct TurnDetector: Sendable {
    public struct Settings: Sendable, Equatable {
        /// RMS level that counts as voice.
        public var threshold: Float = 0.009
        /// Speech needed before a pause can end a turn, in ms.
        public var minVoiced: Double = 180
        /// A pause this long ends a turn, in ms.
        public var pause: Double = 650
        /// A turn is cut here even without a pause, in ms (presenter-2: eight seconds).
        public var longest: Double = 8_000
        /// Silence this long with too little speech is dropped, in ms.
        public var clearAfter: Double = 2_000
        /// A long turn is cut at its quietest moment in the last `searchWindow` ms before `longest`, instead of exactly
        /// at the limit, and the rest begins the next turn (measured against the hard cut in docs/SPEECH.md).
        public var cutAtQuietest = true
        public var searchWindow: Double = 2_000
        /// The quiet stretch looked for, in ms: long enough to be a pause between words, not the closure inside one.
        public var quietLength: Double = 120
        public init() {}
    }

    public enum Event: Equatable, Sendable {
        case none
        /// Speech began (a turn is under way).
        case started
        /// The turn is finished: these samples.
        case turn([Float])
    }

    public var settings: Settings
    private var buffer: [Float] = []
    private var voiced = 0.0, silence = 0.0
    private var speaking = false

    public init(settings: Settings = Settings()) { self.settings = settings }

    /// Feeds a block of 16 kHz mono samples (any length; 10–100 ms blocks are usual).
    public mutating func push(_ block: [Float]) -> Event {
        guard !block.isEmpty else { return .none }
        let rms = (block.reduce(0) { $0 + $1 * $1 } / Float(block.count)).squareRoot()
        let ms = Double(block.count) / AudioTurn.sampleRate * 1000
        let loud = rms > settings.threshold
        let started = loud && !speaking
        buffer += block
        if loud { voiced += ms; silence = 0; speaking = true } else { silence += ms }
        let total = Double(buffer.count) / AudioTurn.sampleRate * 1000
        if voiced >= settings.minVoiced, silence >= settings.pause {
            let turn = buffer
            reset()
            return .turn(turn)
        }
        if voiced >= settings.minVoiced, total >= settings.longest {
            guard settings.cutAtQuietest else {
                let turn = buffer
                reset()
                return .turn(turn)
            }
            let cut = Self.quietestCut(buffer, searchFrom: max(0, buffer.count - Int(settings.searchWindow / 1000 * AudioTurn.sampleRate)), length: settings.quietLength)
            let turn = Array(buffer[..<cut])
            let rest = Array(buffer[cut...])
            reset()
            buffer = rest
            // The carried-over audio is speech that has begun.
            voiced = Double(rest.count) / AudioTurn.sampleRate * 1000
            speaking = !rest.isEmpty
            return .turn(turn)
        }
        if silence >= settings.clearAfter { reset(); return .none }
        return started ? .started : .none
    }

    /// The middle of the quietest window of `length` ms at or after `searchFrom`: where a cut loses the least of a word.
    static func quietestCut(_ b: [Float], searchFrom: Int, length: Double) -> Int {
        let w = max(16, Int(length / 1000 * AudioTurn.sampleRate)), step = max(8, w / 4)
        var best = b.count, bestEnergy = Float.greatestFiniteMagnitude
        var i = searchFrom
        while i + w <= b.count {
            var e: Float = 0
            for k in i..<(i + w) { e += b[k] * b[k] }
            if e < bestEnergy { bestEnergy = e; best = i + w / 2 }
            i += step
        }
        return min(max(1, best), b.count)
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: true)
        voiced = 0; silence = 0; speaking = false
    }
}

/// 16-bit PCM WAV, mono, for sending a turn to another app on this Mac.
public enum WAV {
    public static func encode(_ samples: [Float], sampleRate: Int = Int(AudioTurn.sampleRate)) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + bytes); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(UInt32(sampleRate)); u32(UInt32(sampleRate * 2)); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(bytes)
        for s in samples { u16(UInt16(bitPattern: Int16(max(-1, min(1, s)) * Float(Int16.max)))) }
        return d
    }
}

/// Which listening a turn belongs to (FLASH-AND-STOP-REVIEW S4). Stop Listening starts a new one, so a turn heard
/// before Stop that is still being transcribed, or its analysis still out, can tell it is too late: it may stay in the
/// transcript, but no new Live Analysis starts for it and nothing from it reaches the stage. A line typed for
/// rehearsal carries no ticket and is never too late.
public struct ListenGate: Sendable, Equatable {
    public struct Ticket: Sendable, Equatable { let number: Int }
    private var number = 0
    public private(set) var on = false

    public init() {}

    /// The microphone is on: turns heard from now carry this ticket.
    public mutating func start() -> Ticket { number += 1; on = true; return Ticket(number: number) }
    /// Stop Listening (and Stop Presenting): every earlier ticket is too late from now.
    public mutating func stop() { number += 1; on = false }
    /// The ticket of the listening going on now, if any.
    public var current: Ticket? { on ? Ticket(number: number) : nil }
    /// Whether work for `ticket` may still start an analysis or reach the stage (nil: a typed rehearsal line).
    public func admits(_ ticket: Ticket?) -> Bool {
        guard let ticket else { return true }
        return on && ticket.number == number
    }
}
