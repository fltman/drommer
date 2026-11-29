import Foundation
import Testing
@testable import DrommerCore

/// COMFORT 56 and 77: the chat's change is selected and shown, unless the person chose something else meanwhile.
@Suite struct ChangeFocusTests {
    let a = UUID(), b = UUID(), sub = UUID()

    func talk() -> Talk {
        var t = Talk()
        t.slides = [Slide(id: a, content: SlideContent(title: "Welcome")), Slide(id: b, content: SlideContent(title: "Where the hours go"))]
        return t
    }

    @Test func anAddedSubslideIsTheStepShown() throws {
        let before = talk()
        var p = SlidePatch(); p.title = "Customer support"
        let after = try before.applying(.addSlide(id: sub, parent: b, placement: .end, patch: p))
        #expect(ChangeFocus.step(before: before, after: after) == sub)
        #expect(ChangeFocus.select(before: before, after: after, selectedAtRequest: [a], selectedNow: [a]) == sub)
    }

    @Test func theFirstAddedInTheTalksOrderWhenSeveralAre() throws {
        let before = talk(), x = UUID(), y = UUID()
        var p = SlidePatch(); p.title = "New"
        let after = try before.applying([.addSlide(id: x, parent: nil, placement: .end, patch: p), .addSlide(id: y, parent: a, placement: .end, patch: p)])
        #expect(ChangeFocus.step(before: before, after: after) == y, "y (under the first slide) comes before x (at the end)")
    }

    @Test func aChangedSlideWhenNothingIsAdded() throws {
        let before = talk()
        var p = SlidePatch(); p.accent = "Routine work in a week"
        let after = try before.applying(.updateSlide(id: b, patch: p))
        #expect(ChangeFocus.step(before: before, after: after) == b)
    }

    @Test func onlyRemovingOrSettingsSelectsNothing() throws {
        let before = talk()
        #expect(ChangeFocus.step(before: before, after: try before.applying(.removeSlide(id: b))) == nil)
        var settings = before; settings.settings.title = "Agents at Work"
        #expect(ChangeFocus.step(before: before, after: settings) == nil)
    }

    @Test func aSelectionMadeMeanwhileIsKept() throws {
        let before = talk()
        var p = SlidePatch(); p.title = "Customer support"
        let after = try before.applying(.addSlide(id: sub, parent: b, placement: .end, patch: p))
        #expect(ChangeFocus.select(before: before, after: after, selectedAtRequest: [a], selectedNow: [b]) == nil, "COMFORT 77")
        #expect(ChangeFocus.select(before: before, after: after, selectedAtRequest: [a], selectedNow: []) == nil)
    }

    @Test func theStepAlreadySelectedIsLeftAsItIs() throws {
        let before = talk()
        var p = SlidePatch(); p.accent = "New accent"
        let after = try before.applying(.updateSlide(id: a, patch: p))
        #expect(ChangeFocus.select(before: before, after: after, selectedAtRequest: [a], selectedNow: [a]) == nil)
    }
}
