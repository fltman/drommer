import Foundation

/// The live insight's output filter, ported from presenter-2 `server/insights.ts`. Conservative, not a fact checker:
/// the prompt asks for a faithful paraphrase; this keeps out what must never reach the stage — commentary about the
/// speaker, stage directions, the wrong language, numbers nobody said, and lines without verbatim support.
public enum InsightFilter {
    static func normalize(_ s: String) -> String {
        let lowered = s.precomposedStringWithCompatibilityMapping.lowercased(with: Locale(identifier: "sv"))
        return lowered.unicodeScalars.map { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) ? String($0) : " " }
            .joined().split(separator: " ").joined(separator: " ")
    }

    static func words(_ s: String) -> [String] { normalize(s).split(separator: " ").map(String.init) }

    static let commentary = try! NSRegularExpression(pattern:
        #"(?:\b(?:talaren|presentatören|föreläsaren|speaker|presenter)\b|\b(?:talarens|presentatörens|föreläsarens)\b|\b(?:han|hon|hen)\s+(?:säger|sa|menar|nämner|betonar|indikerar|avslutar)\b|\b(?:yttrandet|transkriptet|övergångsfrasen)\b|\b(?:the speaker|the presenter|the utterance)\b)"#,
        options: [.caseInsensitive])

    static let directionWords = Set("okej ok så då nu och vi jag ska kan vill låt oss går gå hoppar hoppa tar ta till visa visar byta byter byt vidare nästa bild bilden slide sliden steg stanna stannar håll håller kvar vänta lite inte än ännu en det här där tack för idag".split(separator: " ").map(String.init))

    static func matches(_ re: NSRegularExpression, _ s: String) -> Bool {
        re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    static func matches(_ pattern: String, _ s: String) -> Bool {
        s.range(of: pattern, options: .regularExpression) != nil
    }

    /// Only an ending, a greeting, a pause or an instruction about the slides: nothing to quote.
    public static func isOnlyStageDirection(_ text: String) -> Bool {
        let n = normalize(text)
        if n.isEmpty { return true }
        if matches(#"^(?:(?:okej|ok|ja|japp|bra|så|sådär|då|nu|och|tack)\s+)*(?:(?:är|var|blir)\s+)?(?:det\s+)?(?:är\s+|var\s+)?(?:slut|klart|allt|färdigt|nog|bra)(?:\s+(?:för|från)\s+(?:mig|oss|idag))?$"#, n) { return true }
        if words(text).allSatisfy(directionWords.contains) { return true }
        return matches(#"^(?:that s (?:it|all)|we re done|next slide(?: please)?|thank you|thanks|let s move on)$"#, n)
    }

    static let markers: [String: Set<String>] = [
        "sv": Set("och att det som inte är jag vi ni de för med på har kan måste blir när hur vad varför eller också bara utan genom efter sig oss vår våra vårt".split(separator: " ").map(String.init)),
        "en": Set("the and that this is are was were not we you they of to for with on have has can will when how what why or also only without our your their us".split(separator: " ").map(String.init)),
    ]

    /// A line clearly in the other of English and Swedish (slide material can pull a model away from the chosen language).
    public static func isOtherLanguage(_ text: String, language: String) -> Bool {
        guard let own = markers[language], let other = markers[language == "sv" ? "en" : "sv"] else { return false }
        let w = words(text)
        return w.filter(own.contains).isEmpty && w.filter(other.contains).count >= 2
    }

    /// The candidate when it passes, else "". `evidence` must be a verbatim excerpt of `latest` (at least three words).
    public static func grounded(_ candidate: String, evidence: String, latest: String, language: String?) -> String {
        if isOnlyStageDirection(latest) { return "" }
        let text = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”«»")).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let plain = text.replacingOccurrences(of: "**", with: "")
        // About 75 characters fit on two lines beside media; the prompt asks for 70.
        if words(plain).count < 3 || plain.count > 80 || plain.rangeOfCharacter(from: CharacterSet(charactersIn: "?<>[]{}")) != nil { return "" }
        if matches(commentary, plain) || isOnlyStageDirection(plain) { return "" }
        if let language, isOtherLanguage(plain, language: language) { return "" }
        let proof = normalize(evidence)
        if words(evidence).count < 3 || proof.count > 900 || !" \(normalize(latest)) ".contains(" \(proof) ") { return "" }
        // No number that wasn't in the supporting speech.
        let numbers = (try? NSRegularExpression(pattern: #"\d+(?:[.,]\d+)?%?"#))?.matches(in: plain, range: NSRange(plain.startIndex..., in: plain))
            .compactMap { Range($0.range, in: plain).map { String(plain[$0]) } } ?? []
        if numbers.contains(where: { !evidence.contains($0) }) { return "" }
        // Too much emphasis, or a stray asterisk: keep the words, drop the marks.
        let emphasized = (try? NSRegularExpression(pattern: #"\*\*([^*]+)\*\*"#))?.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range(at: 1), in: text).map { words(String(text[$0])) } }.flatMap { $0 } ?? []
        let withoutPairs = text.replacingOccurrences(of: #"\*\*[^*]+\*\*"#, with: "", options: .regularExpression)
        return emphasized.count > 2 || withoutPairs.contains("*") ? plain.replacingOccurrences(of: "*", with: "") : text
    }

    /// "Not yet", "wait", "later": never a move (presenter-2 `isExplicitHold`).
    public static func isExplicitHold(_ text: String) -> Bool {
        matches(#"(?i)\b(?:inte|vänta|stanna|håll kvar|senare|not yet|don't|do not)\b"#, text)
    }
}
