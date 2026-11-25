import Foundation

/// Search that forgives typos and accents, in English and Swedish (COMFORT 19): every word of the query must match
/// a word of the text by prefix, or within one edit for words of four letters or more (two from eight).
public enum Search {
    /// Lowercased, accents folded ("Ö" and "o" match), split into words.
    public static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    /// 0 when it doesn't match; higher is better (exact words over prefixes over near misses).
    public static func score(query: String, in text: String) -> Int {
        let q = words(query)
        guard !q.isEmpty else { return 1 }
        let haystack = Set(words(text))
        var total = 0
        for word in q {
            if haystack.contains(word) { total += 3; continue }
            if haystack.contains(where: { $0.hasPrefix(word) }) { total += 2; continue }
            let allowed = word.count >= 8 ? 2 : word.count >= 4 ? 1 : 0
            guard allowed > 0, haystack.contains(where: { abs($0.count - word.count) <= allowed && distance($0, word, limit: allowed) <= allowed }) else { return 0 }
            total += 1
        }
        return total
    }

    /// Levenshtein distance, stopping early above `limit`.
    static func distance(_ a: String, _ b: String, limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        var prev = Array(0...b.count)
        for i in 1...max(1, a.count) where !a.isEmpty {
            var cur = [i] + Array(repeating: 0, count: b.count)
            var best = cur[0]
            for j in 1...max(1, b.count) where !b.isEmpty {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                best = min(best, cur[j])
            }
            if best > limit { return best }
            prev = cur
        }
        return a.isEmpty ? b.count : prev[b.count]
    }
}

extension SlideContent {
    /// Everything about a slide that search looks in (private fields too: search is the speaker's own tool).
    public var searchText: String {
        ([title, accent, sourceText, summary, mediaDescription, question, cue] + notes + points + keywords).joined(separator: " ")
    }
}
