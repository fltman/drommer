import Foundation
import Testing
@testable import DrommerCore

/// A talk with two main slides, the first with two subslides.
func sampleTalk() -> (Talk, a: UUID, a1: UUID, a2: UUID, b: UUID) {
    let a = UUID(), a1 = UUID(), a2 = UUID(), b = UUID()
    let talk = Talk(settings: TalkSettings(title: "Invented talk"), slides: [
        Slide(id: a, content: SlideContent(title: "A"), subslides: [Subslide(id: a1, content: SlideContent(title: "A1")),
                                                                    Subslide(id: a2, content: SlideContent(title: "A2"))]),
        Slide(id: b, content: SlideContent(title: "B")),
    ])
    return (talk, a, a1, a2, b)
}

func patch(_ f: (inout SlidePatch) -> Void) -> SlidePatch {
    var p = SlidePatch()
    f(&p)
    return p
}

@Suite struct EditTests {
    @Test func addPlacesSlidesAndSubslides() throws {
        let (t, a, a1, _, b) = sampleTalk()
        let x = UUID(), y = UUID(), z = UUID()
        let t2 = try t.applying([
            .addSlide(id: x, parent: nil, placement: .before(b), patch: patch { $0.title = "X" }),
            .addSlide(id: y, parent: a, placement: .after(a1), patch: patch { $0.title = "Y" }),
            .addSlide(id: z, parent: nil, placement: .end, patch: SlidePatch()),
        ])
        #expect(t2.slides.map(\.content.title) == ["A", "X", "B", ""])
        #expect(t2.slides[0].subslides.map(\.content.title) == ["A1", "Y", "A2"])
        #expect(t2.slides.last?.id == z)
        #expect(t2.stepCount == 7)
    }

    @Test func addRefusesDuplicateIdsAndSubslidesOfSubslides() {
        let (t, a, a1, _, _) = sampleTalk()
        #expect(throws: EditError.self) { try t.applying(.addSlide(id: a, parent: nil, placement: .end, patch: SlidePatch())) }
        #expect(throws: EditError.self) { try t.applying(.addSlide(id: UUID(), parent: a1, placement: .end, patch: SlidePatch())) }
    }

    @Test func movesBetweenLevels() throws {
        let (t, a, _, a2, b) = sampleTalk()
        // A subslide becomes a main slide at the end, then goes back under A first.
        let t2 = try t.applying(.moveSlide(id: a2, parent: nil, placement: .end))
        #expect(t2.slides.map(\.content.title) == ["A", "B", "A2"])
        #expect(t2.slides[0].subslides.count == 1)
        let t3 = try t2.applying(.moveSlide(id: a2, parent: a, placement: .end))
        #expect(t3.slides[0].subslides.map(\.content.title) == ["A1", "A2"])
        // B (no subslides) can become a subslide; A (with subslides) can't.
        let t4 = try t.applying(.moveSlide(id: b, parent: a, placement: .end))
        #expect(t4.slides.count == 1 && t4.slides[0].subslides.last?.id == b)
        #expect(throws: EditError.self) { try t.applying(.moveSlide(id: a, parent: b, placement: .end)) }
    }

    @Test func moveKeepsTheSlideWithItsSubslides() throws {
        let (t, a, a1, a2, _) = sampleTalk()
        let t2 = try t.applying(.moveSlide(id: a, parent: nil, placement: .end))
        #expect(t2.slides.last?.id == a)
        #expect(t2.slides.last?.subslides.map(\.id) == [a1, a2])
    }

    @Test func copyGivesEveryCopiedStepANewID() throws {
        let (t, a, a1, a2, _) = sampleTalk()
        let n = UUID()
        let t2 = try t.applying(.copySlide(id: a, newID: n, placement: nil))
        #expect(t2.slides.map(\.id)[1] == n)
        let copied = t2.slides[1].subslides.map(\.id)
        #expect(copied.count == 2 && !copied.contains(a1) && !copied.contains(a2))
        #expect(t2.slides[1].subslides.map(\.content.title) == ["A1", "A2"])
    }

    @Test func allOrNothing() {
        let (t, _, _, _, _) = sampleTalk()
        #expect(throws: EditError.self) {
            try t.applying([.addSlide(id: UUID(), parent: nil, placement: .end, patch: SlidePatch()), .removeSlide(id: UUID())])
        }
        // The value is unchanged by a failed call (it is a value), and the first edit didn't leak anywhere.
        #expect(t.slides.count == 2)
    }

    @Test func patchClearsWithDoubleOptional() throws {
        let (t, _, a1, _, _) = sampleTalk()
        let t2 = try t.applying(.updateSlide(id: a1, patch: patch { $0.media = .some(.web(url: "https://example.com")); $0.qr = .some(QRCode(url: "https://example.com")) }))
        #expect(t2.content(of: a1)?.media == .web(url: "https://example.com"))
        let t3 = try t2.applying(.updateSlide(id: a1, patch: patch { $0.media = .some(nil) }))
        #expect(t3.content(of: a1)?.media == nil)
        #expect(t3.content(of: a1)?.qr != nil)
    }

    @Test func mediaMustBeAnAssetOfTheRightKind() throws {
        let (t, a, _, _, _) = sampleTalk()
        #expect(throws: EditError.self) { try t.applying(.updateSlide(id: a, patch: patch { $0.media = .some(.image(asset: "m-nope")) })) }
        let img = MediaAsset(id: "m-1", kind: .image, name: "x.png", file: "x.png", bytes: 1, sha256: "x")
        let t2 = try t.applying([.addAsset(img), .updateSlide(id: a, patch: patch { $0.media = .some(.image(asset: "m-1")) })])
        #expect(t2.content(of: a)?.media?.assetID == "m-1")
        #expect(throws: EditError.self) { try t2.applying(.updateSlide(id: a, patch: patch { $0.media = .some(.video(asset: "m-1", autoplay: true, startLabel: "")) })) }
        #expect(throws: EditError.self) { try t2.applying(.updateSlide(id: a, patch: patch { $0.backgroundFilm = .some("m-1") })) }
    }

    @Test func translationsOnlyInKnownLanguages() throws {
        let (t, _, a1, _, _) = sampleTalk()
        let t2 = try t.applying(.setTranslation(id: a1, language: "sv", translation: SlideTranslation(title: "A1 på svenska")))
        #expect(t2.content(of: a1)?.translations["sv"]?.title == "A1 på svenska")
        #expect(throws: EditError.self) { try t.applying(.setTranslation(id: a1, language: "de", translation: SlideTranslation())) }
        let t3 = try t2.applying(.setTranslation(id: a1, language: "sv", translation: nil))
        #expect(t3.content(of: a1)?.translations.isEmpty == true)
    }
}

@Suite struct CaptionTests {
    @Test func wordsBecomeReadableCues() {
        let w: [Captions.Word] = [
            .init(text: "Hello", start: 0, end: 0.4), .init(text: "everyone.", start: 0.4, end: 0.9),
            .init(text: "Today", start: 1.0, end: 1.3), .init(text: "we", start: 1.3, end: 1.4), .init(text: "talk", start: 1.4, end: 1.7),
            .init(text: "after", start: 3.0, end: 3.3), .init(text: "a", start: 3.3, end: 3.4), .init(text: "pause", start: 3.4, end: 3.8),
        ]
        let c = Captions.cues(from: w)
        #expect(c.map(\.text) == ["Hello everyone.", "Today we talk", "after a pause"])
        #expect(Captions.active(c, at: 1.5)?.text == "Today we talk")
        #expect(Captions.active(c, at: 2.5) == nil)
        let long = Captions.cues(from: (0..<30).map { Captions.Word(text: "word\($0)", start: Double($0) * 0.3, end: Double($0) * 0.3 + 0.3) })
        #expect(long.allSatisfy { $0.text.count <= Captions.lineLimit && $0.end - $0.start <= Captions.longest + 0.3 })
        #expect(zip(long, long.dropFirst()).allSatisfy { $0.end <= $1.start }, "no overlaps")
    }

    @Test func captionsBelongToFilmsAndSurviveSaving() throws {
        var t = Talk(assets: [MediaAsset(id: "m-f", kind: .video, name: "f.mp4", file: "f.mp4", bytes: 1, sha256: "f"),
                              MediaAsset(id: "m-i", kind: .image, name: "i.png", file: "i.png", bytes: 1, sha256: "i")])
        let set = CaptionSet(language: "sv", engine: "pianissimo", cues: [Cue(start: 0, end: 1, text: "Hej")], translations: ["en": [Cue(start: 0, end: 1, text: "Hi")]])
        t = try t.applying([.setCaptions(asset: "m-f", captions: set)])
        #expect(throws: EditError.self) { try t.applying([.setCaptions(asset: "m-i", captions: set)]) }
        let back = try JSONDecoder().decode(Talk.self, from: JSONEncoder().encode(t))
        #expect(back.asset("m-f")?.captions == set && back.asset("m-i")?.captions == nil)
        #expect(set.cues(track: "en")?.first?.text == "Hi" && set.cues(track: "de") == nil)
    }
}

@Suite struct SafeNameTests {
    @Test func namesBecomeSafeFileNames() {
        #expect(SafeName.file("Q3/Q4: plan\\draft", fallback: "x") == "Q3Q4 plandraft")
        #expect(SafeName.file("..hidden.png", fallback: "x") == "hidden.png")
        #expect(SafeName.file("two\nlines\u{7}.pdf", fallback: "x") == "twolines.pdf")
        #expect(SafeName.file("  ../  ", fallback: "Talk") == "Talk")
        #expect(SafeName.file("Cafe\u{301}", fallback: "x") == "Café" && SafeName.file("Cafe\u{301}", fallback: "x").unicodeScalars.count == 4, "NFC")
        let long = SafeName.file(String(repeating: "a", count: 300) + ".pdf", fallback: "x")
        #expect(long.count == SafeName.limit && long.hasSuffix(".pdf"))
        #expect(SafeName.file(String(repeating: "b", count: 300), fallback: "x").count == SafeName.limit)
        // Emoji: four bytes each (a family is several scalars, one character); the byte cap cuts first, never inside one.
        let emoji = SafeName.file(String(repeating: "🎤", count: 100) + ".pdf", fallback: "x")
        #expect(emoji.utf8.count <= SafeName.byteLimit && emoji.hasSuffix(".pdf") && emoji.dropLast(4).allSatisfy { $0 == "🎤" })
        let family = SafeName.file(String(repeating: "👨‍👩‍👧", count: 40) + ".html", fallback: "x")
        #expect(family.utf8.count <= SafeName.byteLimit && family.dropLast(5).allSatisfy { $0 == "👨‍👩‍👧" }, "a family emoji stays whole")
        #expect(SafeName.file("invoice\u{202E}gpj.exe", fallback: "x") == "invoicegpj.exe", "no bidi override")
        let mixed = SafeName.file("Föredrag 🎤 om AI: " + String(repeating: "ö", count: 200) + ".pdf", fallback: "x")
        #expect(mixed.count <= SafeName.limit && mixed.utf8.count <= SafeName.byteLimit && mixed.hasPrefix("Föredrag 🎤 om AI ") && mixed.hasSuffix(".pdf"))
    }
}
