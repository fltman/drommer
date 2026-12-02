import Foundation
import Testing
@testable import DrommerStage

/// A projector cable pulled out and put back during a talk (2026-12-02): what the stage does, by display number.
@Suite struct StageScreensTests {
    @Test func theStageStepsAsideWhenItsScreenGoesAndComesBackWithIt() {
        // Filling screen 2 of 1 and 2: nothing to do; screen 2 gone: aside.
        #expect(StageScreens.change(filling: 2, waitingFor: nil, screens: [1, 2]) == .none)
        #expect(StageScreens.change(filling: 2, waitingFor: nil, screens: [1]) == .lost)
        // Aside, waiting for 2: another screen coming (3) isn't it; 2 back is.
        #expect(StageScreens.change(filling: nil, waitingFor: 2, screens: [1, 3]) == .none)
        #expect(StageScreens.change(filling: nil, waitingFor: 2, screens: [1, 2]) == .back)
        // Rehearsing in a window from the start: nothing ever moves.
        #expect(StageScreens.change(filling: nil, waitingFor: nil, screens: [1, 2]) == .none)
    }
}
