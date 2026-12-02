import Foundation
import Testing
@testable import DrommerCore

/// Files dropped on the Studio (COMFORT 22, 71; several on a slide, 2026-12-02): what they become, applied to a talk.
@Suite struct MediaDropPlanTests {
    func asset(_ n: String, film: Bool = false) -> MediaAsset {
        MediaAsset(id: "m-\(n)", kind: film ? .video : .image, name: "\(n).\(film ? "mp4" : "png")", file: "\(n).\(film ? "mp4" : "png")", bytes: 1, sha256: n)
    }
    func files(_ names: [String]) -> [MediaDropPlan.File] { names.map { .init(asset: asset($0, film: $0.hasPrefix("film")), title: $0) } }

    var talk: Talk {
        Talk(slides: [
            Slide(content: SlideContent(title: "One"), subslides: [Subslide(content: SlideContent(title: "One a"))]),
            Slide(content: SlideContent(title: "Two")),
        ])
    }

    @Test func severalOnAMainSlideTheFirstIsItsPictureTheRestItsFirstSubslides() throws {
        let t = talk
        let plan = MediaDropPlan.edits(files(["sky", "dusk", "film-sea"]), target: .onSlide(t.slides[0].id), in: t)
        let after = try t.applying(plan.edits)
        #expect(after.slides[0].content.media == .image(asset: "m-sky"))
        #expect(after.slides[0].subslides.map(\.content.title) == ["dusk", "film-sea", "One a"], "right after the slide, before its own")
        #expect(after.slides[0].subslides[1].content.media == .video(asset: "m-film-sea", autoplay: true, startLabel: ""))
        #expect(after.slides[0].subslides.prefix(2).allSatisfy { !$0.content.showTitle })
        #expect(after.assets.map(\.id) == ["m-sky", "m-dusk", "m-film-sea"])
        #expect(plan.added.count == 2)
        try after.validateReferences()
    }

    @Test func onASubslideTheRestComeRightAfterIt() throws {
        let t = talk
        let sub = t.slides[0].subslides[0].id
        let after = try t.applying(MediaDropPlan.edits(files(["sky", "dusk"]), target: .onSlide(sub), in: t).edits)
        #expect(after.slides[0].subslides.map(\.content.title) == ["One a", "dusk"])
        #expect(after.slides[0].subslides[0].content.media == .image(asset: "m-sky"))
    }

    @Test func oneOnASlideOnlyChangesItsPicture() throws {
        let t = talk
        let plan = MediaDropPlan.edits(files(["sky"]), target: .onSlide(t.slides[1].id), in: t)
        let after = try t.applying(plan.edits)
        #expect(after.slides[1].content.media == .image(asset: "m-sky") && after.slides[1].subslides.isEmpty && plan.added.isEmpty)
    }

    @Test func onTheListEachIsANewSlideAfterTheChosenOneAndAKnownPictureIsNotAddedTwice() throws {
        var t = talk
        t.assets = [asset("sky")]
        let plan = MediaDropPlan.edits(files(["sky", "dusk"]), target: .newSlides(after: t.slides[0].id), in: t)
        let after = try t.applying(plan.edits)
        #expect(after.slides.map(\.content.title) == ["One", "sky", "dusk", "Two"])
        #expect(after.assets.map(\.id) == ["m-sky", "m-dusk"])
        #expect(Set(plan.added) == Set(after.slides[1...2].map(\.id)))
    }

    @Test func nothingUsableOrAMissingSlideGivesNoEdits() {
        #expect(MediaDropPlan.edits([], target: .onSlide(talk.slides[0].id), in: talk).edits.isEmpty)
        #expect(MediaDropPlan.edits(files(["sky"]), target: .onSlide(UUID()), in: talk).edits.isEmpty)
    }
}
