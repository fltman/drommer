import Foundation
import Testing
@testable import DrommerCore

@Suite struct LibraryTests {
    func talkWithMedia() throws -> (Talk, UUID, UUID) {
        var (t, a, a1, _, _) = sampleTalk()
        let asset = try TalkPackage.asset(for: tinyPNG, name: "dot.png")
        t = try t.applying([.addAsset(asset), .updateSlide(id: a1, patch: patch { $0.media = .some(.image(asset: asset.id)); $0.notes = ["Kundmöte i Göteborg"] })])
        return (t, a, a1)
    }

    @Test func savingCopiesTheSlideWithNewIDsAndItsMedia() throws {
        let (t, a, a1) = try talkWithMedia()
        let e = try Library.entry(from: t, slide: a)
        #expect(e.slide.id != a && !e.slide.subslides.map(\.id).contains(a1))
        #expect(e.subslideCount == 2 && e.assets.count == 1 && e.slide.origin == nil)
        let alone = try Library.entry(from: t, slide: a, withSubslides: false)
        #expect(alone.subslideCount == 0 && alone.assets.isEmpty)
        let sub = try Library.entry(from: t, slide: a1)
        #expect(sub.title == "A1" && sub.subslideCount == 0 && sub.assets.count == 1)
    }

    @Test func placingMakesTheTalksOwnCopy() throws {
        let (t, a, _) = try talkWithMedia()
        let lib = Library(slides: [try Library.entry(from: t, slide: a)])
        let other = Talk()
        let (edits, newAssets) = try lib.placing(lib.slides[0].id, in: other, placement: .end)
        #expect(newAssets.count == 1)
        var placed = try other.applying(edits)
        #expect(placed.slides.count == 1 && placed.slides[0].subslides.count == 2)
        #expect(placed.slides[0].origin?.librarySlide == lib.slides[0].id && placed.slides[0].origin?.revision == lib.slides[0].revision)
        // Placing it twice gives two independent copies, and the asset once.
        let (again, more) = try lib.placing(lib.slides[0].id, in: placed, placement: .end)
        #expect(more.isEmpty)
        placed = try placed.applying(again)
        #expect(placed.slides.count == 2 && placed.slides[0].id != placed.slides[1].id && placed.assets.count == 1)
        // Changing the copy leaves the library as it was.
        placed = try placed.applying(.updateSlide(id: placed.slides[0].id, patch: patch { $0.title = "Changed" }))
        #expect(lib.slides[0].title == "A")
    }

    @Test func insertingRefusesIDsTheTalkHas() throws {
        let (t, a, _, _, _) = sampleTalk()
        #expect(throws: EditError.self) { try t.applying(.insertSlide(t.slides[0], placement: .end)) }
        let fresh = t.slides[0].withNewIDs()
        let t2 = try t.applying(.insertSlide(fresh, placement: .before(a)))
        #expect(t2.slides.first?.id == fresh.id)
    }

    @Test func searchForgivesTyposAndAccents() throws {
        let (t, a, a1) = try talkWithMedia()
        var b = try Library.entry(from: t, slide: a1)
        b.slide.content.title = "Barnskyddsteamet"
        let lib = Library(slides: [try Library.entry(from: t, slide: a), b])
        #expect(lib.search("goteborg").count == 2, "accents folded; notes are searched")
        #expect(lib.search("barnskydsteamet").map(\.title) == ["Barnskyddsteamet"], "one letter missing")
        #expect(lib.search("barn").map(\.title) == ["Barnskyddsteamet"], "prefix")
        #expect(lib.search("rollercoaster").isEmpty)
        #expect(lib.search("  ").count == 2)
        #expect(Search.score(query: "kundmöte", in: "KUNDMÖTE") > Search.score(query: "kundmöt", in: "KUNDMÖTE"))
    }

    @Test func theStoreKeepsMediaOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "library-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = LibraryStore(folder: folder)
        #expect(try store.load() == Library())
        let (t, a, _) = try talkWithMedia()
        let lib = Library(slides: [try Library.entry(from: t, slide: a, now: Date(timeIntervalSince1970: 1_000))])
        try store.store(tinyPNG, as: lib.slides[0].assets[0].file)
        try store.store(tinyPNG, as: "orphan.png")
        try store.save(lib)
        #expect(try store.load() == lib)
        try store.sweep(lib)
        #expect(store.data("orphan.png") == nil && store.data(lib.slides[0].assets[0].file) == tinyPNG)
    }
}
