import DrommerCore
import Foundation

/// The terminal intro's timing and text (a port of presenter-2 `shared/terminal.ts`): typed 50 ms a character in
/// room-readable lines of at most 32, `<mark>…</mark>` highlighted, then "Thinking" for 5 s (or a 1 s hold without),
/// then on to the next step unless the slide says not to.
public enum Terminal {
    public static let characterTime: TimeInterval = 0.05
    public static let finalHold: TimeInterval = 1
    public static let thinkTime: TimeInterval = 5
    public static let lineLength = 32

    public struct Segment: Equatable, Sendable {
        public var text: String
        public var highlighted: Bool
    }

    static func characters(_ prompt: String) -> [(Character, Bool)] {
        let source = prompt.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        var out: [(Character, Bool)] = []
        var rest = Substring(source)
        while let open = rest.range(of: "<mark>", options: .caseInsensitive),
              let close = rest[open.upperBound...].range(of: "</mark>", options: .caseInsensitive) {
            out += rest[..<open.lowerBound].map { ($0, false) }
            out += rest[open.upperBound..<close.lowerBound].map { ($0, true) }
            rest = rest[close.upperBound...]
        }
        out += rest.map { ($0, false) }
        return out
    }

    /// The prompt as the stage shows it: plain text with newlines, and its highlighted runs.
    public static func formatted(_ prompt: String) -> (text: String, segments: [Segment]) {
        var paragraphs: [[(Character, Bool)]] = [[]]
        for c in characters(prompt) {
            if c.0 == "\n" { paragraphs.append([]) } else { paragraphs[paragraphs.count - 1].append(c) }
        }
        var lines: [[(Character, Bool)]] = []
        for paragraph in paragraphs {
            var words: [[(Character, Bool)]] = [[]]
            for c in paragraph {
                if c.0.isWhitespace { if !words[words.count - 1].isEmpty { words.append([]) } } else { words[words.count - 1].append(c) }
            }
            var line: [(Character, Bool)] = []
            for var word in words where !word.isEmpty {
                if !line.isEmpty, line.count + word.count + 1 > lineLength { lines.append(line); line = [] }
                while word.count > lineLength { lines.append(Array(word.prefix(lineLength))); word.removeFirst(lineLength) }
                if !word.isEmpty {
                    if let last = line.last { line.append((" ", last.1 && word[0].1)) }
                    line += word
                }
            }
            lines.append(line)
        }
        var chars: [(Character, Bool)] = []
        for (i, l) in lines.enumerated() {
            if i > 0 { chars.append(("\n", false)) }
            chars += l
        }
        var segments: [Segment] = []
        for c in chars {
            if segments.last?.highlighted == c.1 { segments[segments.count - 1].text.append(c.0) } else { segments.append(Segment(text: String(c.0), highlighted: c.1)) }
        }
        return (String(chars.map(\.0)), segments)
    }

    static func hold(thinking: Bool) -> TimeInterval { thinking ? thinkTime : finalHold }

    public static func duration(_ prompt: String, thinking: Bool) -> TimeInterval {
        Double(formatted(prompt).text.count) * characterTime + hold(thinking: thinking)
    }

    public struct Frame: Equatable, Sendable {
        public var typed: Int
        public var thinking: Bool
        public var done: Bool
    }

    public static func frame(_ prompt: String, elapsed: TimeInterval, thinking: Bool) -> Frame {
        let count = formatted(prompt).text.count
        let typing = Double(count) * characterTime
        let e = max(0, elapsed)
        return Frame(typed: min(count, Int(e / characterTime)), thinking: thinking && e >= typing, done: e >= typing + hold(thinking: thinking))
    }
}
