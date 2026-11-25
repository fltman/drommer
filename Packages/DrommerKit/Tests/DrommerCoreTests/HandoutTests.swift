import Foundation
import Testing
@testable import DrommerCore

@Suite struct HandoutTests {
    func talk() throws -> Talk {
        let img = try TalkPackage.asset(for: tinyPNG, name: "dot.png")
        var t = Talk(settings: TalkSettings(title: "Invented <talk>", speaker: "A. Speaker", brief: "SECRET-BRIEF", context: "SECRET-CONTEXT"), assets: [img])
        t.slides = [
            Slide(content: SlideContent(title: "Hello", accent: "world", media: .image(asset: img.id), qr: QRCode(url: "https://example.com/a"),
                                        notes: ["SECRET-NOTE"], sourceText: "SECRET-SOURCE", sourceURL: "https://secret.example", mediaDescription: "SECRET-DESC",
                                        summary: "A summary", points: ["Point one"], translations: ["sv": SlideTranslation(title: "Hej")]),
                  subslides: [Subslide(content: SlideContent(title: "Hidden step", enabled: false))]),
            Slide(content: SlideContent(title: "Skipped", enabled: false)),
            Slide(content: SlideContent(title: "Poll", media: .poll(question: "Which?", options: ["One", "Two"]))),
            Slide(content: SlideContent(title: "Film", media: .video(asset: "m-missing", autoplay: true, startLabel: ""))),
        ]
        return t
    }

    @Test func neverCarriesPrivateFields() throws {
        let t = try talk()
        let (html, omitted) = Handout.html(talk: t, options: .init(language: "en"), image: { _ in ("image/png", tinyPNG) }, still: { _ in nil }, qr: { _ in ("image/png", tinyPNG) })
        for secret in ["SECRET", "secret.example"] { #expect(!html.contains(secret)) }
        #expect(!html.contains("A summary") && !html.contains("Point one"), "the summary only when ticked")
        #expect(!html.contains("Skipped") && !html.contains("Hidden step"))
        #expect(html.contains("Invented &lt;talk&gt;") && html.contains("data:image/png;base64,"))
        #expect(html.contains("https://example.com/a") && html.contains("<li>Two</li>"))
        #expect(omitted == 1, "the film whose still couldn't be made")
    }

    @Test func summaryAndLanguageWhenAsked() throws {
        let (html, _) = Handout.html(talk: try talk(), options: .init(language: "sv", includeSummary: true), image: { _ in nil }, still: { _ in nil }, qr: { _ in nil })
        #expect(html.contains("Hej") && html.contains("A summary") && html.contains("Point one") && html.contains("lang=\"sv\""))
    }
}
