import Testing
@testable import DrommerAgent

/// FLASH-AND-STOP-REVIEW S1: Stop, then a new step of the same kind, then the stopped one ends late.
@Suite struct WindowStepTests {
    @Test func aStoppedStepEndingLateLeavesTheNewerOneAlone() {
        let first = WindowStep(label: "ai.generating", paid: true)
        let second = WindowStep(label: "ai.generating", paid: true)   // the same kind of step, started after Stop
        #expect(first != second)
        #expect(WindowStep.after(first, current: second) == second)    // the newer step keeps its Stop
        #expect(WindowStep.after(second, current: second) == nil)      // its own end clears it
        #expect(WindowStep.after(first, current: nil) == nil)
    }
}
