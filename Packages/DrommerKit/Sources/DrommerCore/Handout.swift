import Foundation

/// The audience handout (presenter-2 `src/handout.ts`, "Share with the audience"): one self-contained web page with
/// what the audience saw. Images, a still of each film, visible titles, the terminal text, poll questions, QR codes
/// and links. Speaker notes, the brief, customer context, source text and media descriptions are never in it; the
/// summary and points only when the speaker ticks that box (they are private preparation).
public enum Handout {
    public struct Options: Sendable {
        /// The talk's language version to use (a missing field shows the base version).
        public var language: String
        public var includeSummary: Bool
        public init(language: String, includeSummary: Bool = false) {
            self.language = language
            self.includeSummary = includeSummary
        }
    }

    /// An image for the page: its MIME type and bytes (already scaled down by the caller, at most 1600 × 900).
    public typealias Picture = (mime: String, data: Data)

    /// The page, and how many media couldn't be read and were left out.
    public static func html(talk: Talk, options: Options, generatedAt: Date = Date(),
                            image: (MediaAsset) -> Picture?, still: (MediaAsset) -> Picture?, qr: (String) -> Picture?) -> (html: String, omitted: Int) {
        var omitted = 0
        var links: [String] = []
        func uri(_ p: Picture) -> String { "data:\(p.mime);base64,\(p.data.base64EncodedString())" }
        func addLink(_ u: String) { if !links.contains(u) { links.append(u) } }

        var pages: [String] = []
        let title = talk.settings.title.isEmpty ? "Talk" : talk.settings.title
        var cover = "<h1>\(esc(title))</h1>"
        if !talk.settings.subtitle.isEmpty { cover += "<p class=\"sub\">\(esc(talk.settings.subtitle))</p>" }
        if !talk.settings.speaker.isEmpty { cover += "<p class=\"by\">\(esc(talk.settings.speaker))</p>" }
        pages.append("<section class=\"page cover\">\(cover)</section>")

        for slide in talk.slides where slide.content.enabled {
            for raw in [slide.content] + slide.subslides.filter(\.content.enabled).map(\.content) {
                let c = raw.localized(options.language)
                var body = ""
                if c.showTitle, !(c.title.isEmpty && c.accent.isEmpty) {
                    body += "<h2>\(esc(c.title))\(c.accent.isEmpty ? "" : "<span class=\"accent\"> \(esc(c.accent))</span>")</h2>"
                }
                switch c.media {
                case .image(let id):
                    if let a = talk.asset(id), let p = image(a) { body += "<img src=\"\(uri(p))\" alt=\"\(esc(c.title))\">" } else { omitted += 1 }
                case .video(let id, _, _):
                    if let a = talk.asset(id), let p = still(a) { body += "<img class=\"still\" src=\"\(uri(p))\" alt=\"\(esc(c.title))\">" } else { omitted += 1 }
                case .web(let u), .link(let u):
                    body += "<p class=\"link\"><a href=\"\(esc(u))\">\(esc(u))</a></p>"
                    addLink(u)
                case .terminal(let prompt, _, _):
                    body += "<pre class=\"terminal\">\(esc(prompt.replacingOccurrences(of: "<mark>", with: "").replacingOccurrences(of: "</mark>", with: "")))</pre>"
                case .poll(let q, let options):
                    body += "<div class=\"poll\"><p>\(esc(q))</p><ol>\(options.map { "<li>\(esc($0))</li>" }.joined())</ol></div>"
                case nil:
                    break
                }
                if options.includeSummary {
                    if !c.summary.isEmpty { body += "<p class=\"summary\">\(esc(c.summary))</p>" }
                    if !c.points.isEmpty { body += "<ul>\(c.points.map { "<li>\(esc($0))</li>" }.joined())</ul>" }
                }
                if let q = c.qr {
                    addLink(q.url)
                    let code = qr(q.url).map { "<img class=\"qr\" src=\"\(uri($0))\" alt=\"QR\">" } ?? ""
                    body += "<a class=\"qrlink\" href=\"\(esc(q.url))\">\(code)<span>\(esc(q.url))</span></a>"
                }
                if body.isEmpty { continue }
                pages.append("<section class=\"page\">\(body)</section>")
            }
        }
        if !links.isEmpty {
            pages.append("<section class=\"page links\"><h2>Links</h2><ul>\(links.map { "<li><a href=\"\(esc($0))\">\(esc($0))</a></li>" }.joined())</ul></section>")
        }
        let lang = TalkSettings.languages.contains(options.language) ? options.language : "en"
        let html = """
        <!doctype html>
        <html lang="\(lang)"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="generator" content="Drömmer"><meta name="date" content="\(ISO8601DateFormatter().string(from: generatedAt))">
        <title>\(esc(title))</title>
        <style>
        :root { color-scheme: light dark; --accent: #5b8cff; }
        body { margin: 0; font: 18px/1.5 -apple-system, system-ui, sans-serif; background: #0b0d14; color: #f2f4f8; }
        .page { box-sizing: border-box; max-width: 1100px; margin: 24px auto; padding: 40px; aspect-ratio: 16 / 9; display: flex; flex-direction: column;
                align-items: center; justify-content: center; gap: 18px; background: #11141d; border-radius: 12px; overflow: hidden; position: relative; }
        h1 { font-size: 48px; margin: 0; } h2 { font-size: 34px; margin: 0; text-align: center; } .accent { color: var(--accent); }
        .sub, .by { margin: 0; opacity: .8; } img { max-width: 100%; max-height: 70%; object-fit: contain; border-radius: 6px; }
        .terminal { color: #5dff8a; background: #000; padding: 24px; border-radius: 8px; white-space: pre-wrap; width: 100%; box-sizing: border-box; }
        .poll ol { font-size: 22px; } .qrlink { position: absolute; right: 24px; bottom: 24px; display: flex; flex-direction: column; align-items: center;
                color: inherit; font-size: 12px; } .qr { width: 120px; height: 120px; background: #fff; padding: 6px; border-radius: 6px; image-rendering: pixelated; }
        a { color: var(--accent); } .links { aspect-ratio: auto; align-items: flex-start; justify-content: flex-start; }
        @media print { @page { size: 16in 9in; margin: 0; } body { background: #fff; } .page { margin: 0; border-radius: 0; break-after: page; width: 16in; height: 9in;
                max-width: none; background: #11141d; -webkit-print-color-adjust: exact; print-color-adjust: exact; } }
        </style></head><body>
        \(pages.joined(separator: "\n"))
        </body></html>
        """
        return (html, omitted)
    }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;").replacingOccurrences(of: "'", with: "&#39;")
    }
}

extension SlideContent {
    /// The slide in another language: each field the translation has replaces the base one.
    public func localized(_ language: String) -> SlideContent {
        guard let t = translations[language] else { return self }
        var c = self
        if let v = t.title { c.title = v }
        if let v = t.accent { c.accent = v }
        if let v = t.notes { c.notes = v }
        if let v = t.sourceText { c.sourceText = v }
        if let v = t.mediaDescription { c.mediaDescription = v }
        if let v = t.summary { c.summary = v }
        if let v = t.points { c.points = v }
        if let v = t.question { c.question = v }
        if let v = t.cue { c.cue = v }
        return c
    }
}
