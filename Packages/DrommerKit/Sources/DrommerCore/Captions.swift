import Foundation

/// One caption: a stretch of a film's speech (presenter-2 `Cue`), in seconds from the film's start.
public struct Cue: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double
    public var text: String
    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// A film's captions: transcribed once (by Jämmer, on this Mac) and kept with the film in the talk, with
/// translations. A film slide picks which track to show; the text is drawn over the film, never burned in.
public struct CaptionSet: Codable, Equatable, Sendable {
    public var language: String
    public var engine: String
    public var cues: [Cue]
    public var translations: [String: [Cue]]
    public init(language: String, engine: String, cues: [Cue], translations: [String: [Cue]] = [:]) {
        self.language = language
        self.engine = engine
        self.cues = cues
        self.translations = translations
    }

    /// "original", or a translation's language.
    public func cues(track: String) -> [Cue]? { track == "original" ? cues : translations[track] }
}

public enum Captions {
    public static let lineLimit = 42
    public static let longest: Double = 6
    public static let pause: Double = 0.8

    /// The cue shown at `time`; cues are sorted and don't overlap (presenter-2 `activeCue`).
    public static func active(_ cues: [Cue], at time: Double) -> Cue? {
        var low = 0, high = cues.count - 1
        while low <= high {
            let mid = (low + high) / 2
            if time < cues[mid].start { high = mid - 1 } else if time >= cues[mid].end { low = mid + 1 } else { return cues[mid] }
        }
        return nil
    }

    public struct Word: Sendable, Equatable {
        public var text: String
        public var start: Double
        public var end: Double
        public init(text: String, start: Double, end: Double) {
            self.text = text
            self.start = start
            self.end = end
        }
    }

    /// Words with times into readable cues: a new cue after a sentence ends, at a pause, before a line grows past
    /// 42 characters or a cue past 6 seconds.
    public static func cues(from words: [Word]) -> [Cue] {
        var out: [Cue] = []
        var current: [Word] = []
        func flush() {
            guard let first = current.first, let last = current.last else { return }
            let text = current.map(\.text).joined(separator: " ").split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !text.isEmpty { out.append(Cue(start: first.start, end: max(last.end, first.start + 0.3), text: text)) }
            current = []
        }
        for w in words where !w.text.trimmingCharacters(in: .whitespaces).isEmpty {
            if let last = current.last {
                let length = current.map(\.text.count).reduce(0, +) + current.count + w.text.count
                let ends = last.text.last.map { ".!?…".contains($0) } ?? false
                if ends || w.start - last.end > pause || length > lineLimit || w.end - current[0].start > longest { flush() }
            }
            current.append(w)
        }
        flush()
        // No overlaps: a cue ends where the next begins.
        for i in out.indices.dropLast() where out[i].end > out[i + 1].start { out[i].end = out[i + 1].start }
        return out
    }
}
