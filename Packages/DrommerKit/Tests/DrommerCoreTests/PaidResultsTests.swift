import DrommerCore
import Foundation
import Testing

/// Paid work survives undo (COMFORT 59): undo takes it off the slide, not out of the talk.
struct PaidResultsTests {
    func asset(_ id: String) -> MediaAsset { MediaAsset(id: id, kind: .image, name: "generated.png", file: "\(id).png", bytes: 10, sha256: id) }

    @Test func aGeneratedPictureStaysWhenItsStepIsUndone() throws {
        let slide = UUID()
        let before = try Talk().applying([.addSlide(id: slide, parent: nil, placement: .end, patch: SlidePatch())])
        let gen = asset("m-gen")
        var p = SlidePatch(); p.media = .some(.image(asset: gen.id))
        let after = try before.applying([.addAsset(gen), .updateSlide(id: slide, patch: p)])
        var kept = PaidResults()
        kept.keep(gen)
        // Undo restores `before`; the document then keeps its paid results.
        let undone = before.keeping(kept)
        #expect(undone.asset(gen.id)?.paid == true, "still in the talk")
        #expect(undone.content(of: slide)?.media == nil, "but off the slide")
        #expect(after.keeping(kept).assets.filter { $0.id == gen.id }.count == 1, "never twice")
    }

    /// S2: a translation that came back is kept (a Stop after it came doesn't lose what was paid for), for the same
    /// slide, language and text only, and never put into the talk by itself.
    @Test func aTranslationThatCameIsKeptForTheSameText() throws {
        let slide = UUID()
        let content = SlideContent(title: "Hej", notes: ["En anteckning"])
        var kept = PaidResults()
        #expect(kept.translation(of: content, slide: slide, language: "en") == nil)
        let t = SlideTranslation(title: "Hello")
        kept.keep(t, of: content, slide: slide, language: "en")
        #expect(kept.translation(of: content, slide: slide, language: "en") == t)
        #expect(kept.translation(of: content, slide: slide, language: "de") == nil)
        #expect(kept.translation(of: content, slide: UUID(), language: "en") == nil)
        var changed = content
        changed.title = "Hej igen"
        #expect(kept.translation(of: changed, slide: slide, language: "en") == nil)   // the text changed: ask again
        let talk = try Talk().applying([.addSlide(id: slide, parent: nil, placement: .end, patch: SlidePatch())])
        #expect(talk.keeping(kept) == talk)                                         // not applied by itself
    }

    @Test func aDescriptionStaysWithItsPicture() throws {
        let pic = asset("m-pic")
        let talk = try Talk().applying([.addAsset(pic)])
        var kept = PaidResults()
        kept.keep(description: "A dot on blue.", for: pic.id)
        #expect(talk.keeping(kept).asset(pic.id)?.aiDescription == "A dot on blue.")
    }

    @Test func aReopenedTalkKeepsWhatItKept() throws {
        var gen = asset("m-gen"); gen.paid = true; gen.aiDescription = "Said once."
        let talk = try Talk().applying([.addAsset(gen)])
        let data = try JSONEncoder().encode(talk)
        let reopened = try JSONDecoder().decode(Talk.self, from: data)
        let kept = PaidResults(from: reopened)
        #expect(Talk().keeping(kept).asset(gen.id)?.aiDescription == "Said once.")
        // An older talk file without the new fields still opens.
        let old = try JSONDecoder().decode(MediaAsset.self, from: Data(#"{"id":"m-a","kind":"image","name":"a","file":"a.png","bytes":1,"sha256":"a"}"#.utf8))
        #expect(old.paid == nil && old.aiDescription == nil)
    }

    @Test func removeUnusedTakesOnlyUnusedPaidPictures() throws {
        var used = asset("m-used"); used.paid = true
        var spare = asset("m-spare"); spare.paid = true
        let slide = UUID()
        var p = SlidePatch(); p.media = .some(.image(asset: used.id))
        let talk = try Talk().applying([.addAsset(used), .addAsset(spare), .addSlide(id: slide, parent: nil, placement: .end, patch: p)])
        #expect(talk.unusedPaidAssets.map(\.id) == ["m-spare"])
        let cleaned = try talk.applying([.removeUnusedAssets(["m-spare"])])
        #expect(cleaned.asset("m-spare") == nil && cleaned.asset("m-used") != nil)
        #expect(throws: EditError.self) { try talk.applying([.removeUnusedAssets(["m-used"])]) }
        var kept = PaidResults(from: talk)
        kept.forget(["m-spare"])
        #expect(cleaned.keeping(kept).asset("m-spare") == nil, "forgotten, so not put back")
    }
}
