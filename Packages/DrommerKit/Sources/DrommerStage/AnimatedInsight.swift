import DrommerSession
import SwiftUI

/// One word of the live insight; `emphasized` for the one or two words the point leans on (`**…**` from live analysis).
public struct InsightWord: Equatable, Sendable {
    public let text: String
    public let emphasized: Bool
    /// Plain text right after the word with no space between, such as the full stop after an emphasis
    /// ("**what ships**."): it stays on the word, in white, rather than standing alone as " .".
    public var trailing: String
    public init(_ text: String, emphasized: Bool = false, trailing: String = "") {
        self.text = text
        self.emphasized = emphasized
        self.trailing = trailing
    }
}

/// presenter-2's AnimatedInsight, word by word: `**…**` pairs are emphasized, everything is split at white space, and
/// a stray asterisk never reaches the stage (the line used to be drawn as it came, asterisks and all).
public enum InsightWords {
    public static func parse(_ line: String) -> [InsightWord] {
        var out: [InsightWord] = []
        func add(_ part: Substring, emphasized: Bool) {
            let clean = part.replacingOccurrences(of: "*", with: "")
            var words = clean.split(whereSeparator: \.isWhitespace)
            // Plain text that touches the word before it (no space between) goes with that word.
            if !emphasized, let first = words.first, let last = out.indices.last, clean.first.map({ !$0.isWhitespace }) == true {
                out[last].trailing += first
                words.removeFirst()
            }
            for word in words { out.append(InsightWord(String(word), emphasized: emphasized)) }
        }
        // A pair is "**", at least one character that isn't an asterisk, "**".
        var rest = line[...]
        while let open = rest.range(of: "**"),
              let close = rest[open.upperBound...].range(of: "**"),
              case let inner = rest[open.upperBound..<close.lowerBound], !inner.isEmpty, !inner.contains("*") {
            add(rest[..<open.lowerBound], emphasized: false)
            add(inner, emphasized: true)
            rest = rest[close.upperBound...]
        }
        add(rest, emphasized: false)
        return out
    }

    /// What is said: the words without marks (VoiceOver, and anything that isn't the animated stage).
    public static func plain(_ line: String) -> String { parse(line).map { $0.text + $0.trailing }.joined(separator: " ") }

    /// The delay between words, as presenter-2: 480 ms shared by the words, but 40–80 ms each.
    public static func stagger(count: Int) -> TimeInterval { max(0.040, min(0.080, 0.480 / Double(max(1, count)))) }
}

/// The live insight on the stage: the words gather from the middle of the line, each from small, blurred and
/// transparent to sharp, one after another (presenter-2: 760 ms each, an ease with a slight overshoot). Without motion
/// (Reduce Motion) the line simply shows; the stage's own fade still brings it in. Its kind (aipresenterv5): a quote,
/// the speaker's own words, in italics; a statement, the point reworded, in bold; an insight as it is.
struct AnimatedInsight: View {
    let text: String
    var kind: InsightKind = .insight
    let size: CGFloat
    let motion: Bool
    @State private var centre: CGPoint = .zero

    var body: some View {
        let words = InsightWords.parse(text)
        let stagger = InsightWords.stagger(count: words.count)
        InsightFlow(spacing: size * 0.27, lineSpacing: size * 0.06) {
            ForEach(Array(words.enumerated()), id: \.offset) { i, word in
                InsightWordView(word: word, kind: kind, size: size, delay: Double(i) * stagger, motion: motion, centre: centre)
            }
        }
        .coordinateSpace(.named(InsightWordView.space))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { centre = CGPoint(x: $0.width / 2, y: $0.height / 2) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.map { $0.text + $0.trailing }.joined(separator: " "))
    }
}

private struct InsightWordView: View {
    static let space = "insight"
    let word: InsightWord
    let kind: InsightKind
    let size: CGFloat
    let delay: TimeInterval
    let motion: Bool
    let centre: CGPoint
    @State private var shown: Double = 0

    var body: some View {
        let p = motion ? shown : 1
        let centre = centre
        let plain: Font.Weight = kind == .statement ? .bold : .semibold
        let italic = kind == .quote
        (Text(verbatim: word.text)
            .font(.system(size: size, weight: word.emphasized ? .heavy : plain))
            .italic(italic)
            .foregroundStyle(word.emphasized ? StageView.insightEmphasis : .white)
         + Text(verbatim: word.trailing).font(.system(size: size, weight: plain)).italic(italic).foregroundStyle(.white))
            .fixedSize()
            .visualEffect { content, proxy in
                let f = proxy.frame(in: .named(Self.space))
                return content
                    .offset(x: (centre.x - f.midX) * (1 - p), y: (centre.y - f.midY) * (1 - p))
                    .scaleEffect(0.35 + 0.65 * p)
            }
            .blur(radius: 8 * (1 - p) * size / 64)
            .opacity(min(1, p * 1.4))
            .onAppear {
                guard motion else { return }
                withAnimation(.timingCurve(0.18, 0.9, 0.22, 1.05, duration: 0.76).delay(delay)) { shown = 1 }
            }
    }
}

/// Words in centred lines, as even as the width allows (presenter-2: text-wrap balance): the fewest lines the width
/// takes, then the narrowest width that still needs no more of them.
struct InsightFlow: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = balanced(subviews.map { $0.sizeThatFits(.unspecified) }, width: proposal.width ?? .infinity)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var y = bounds.minY
        for line in balanced(sizes, width: bounds.width) {
            var x = bounds.midX - line.width / 2
            for i in line.items {
                subviews[i].place(at: CGPoint(x: x, y: y + (line.height - sizes[i].height) / 2), proposal: .unspecified)
                x += sizes[i].width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    struct Line { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    func lines(_ sizes: [CGSize], width: CGFloat) -> [Line] {
        var out: [Line] = [], line = Line()
        for (i, s) in sizes.enumerated() {
            let added = line.items.isEmpty ? s.width : line.width + spacing + s.width
            if !line.items.isEmpty, added > width {
                out.append(line)
                line = Line(items: [i], width: s.width, height: s.height)
            } else {
                line.items.append(i)
                line.width = added
                line.height = max(line.height, s.height)
            }
        }
        if !line.items.isEmpty { out.append(line) }
        return out
    }

    func balanced(_ sizes: [CGSize], width: CGFloat) -> [Line] {
        let first = lines(sizes, width: width)
        guard first.count > 1, width.isFinite else { return first }
        var low = sizes.map(\.width).max() ?? 0, high = width
        for _ in 0..<12 {
            let mid = (low + high) / 2
            if lines(sizes, width: mid).count > first.count { low = mid } else { high = mid }
        }
        return lines(sizes, width: high)
    }
}
