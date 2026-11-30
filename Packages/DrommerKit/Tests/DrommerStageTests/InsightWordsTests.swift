import Testing
@testable import DrommerStage

@Suite struct InsightWordsTests {
    @Test func emphasisPairsMarkTheirWordsAndTheMarksNeverShow() {
        let words = InsightWords.parse("AI can help, but isn't **always right**.")
        #expect(words.map(\.text) == ["AI", "can", "help,", "but", "isn't", "always", "right"])
        #expect(words.filter(\.emphasized).map(\.text) == ["always", "right"])
        #expect(words.last?.trailing == ".")   // the full stop stays on its word, in white
        #expect(!words.contains { $0.text.contains("*") })
    }

    @Test func aStrayAsteriskIsDroppedAndNothingIsEmphasized() {
        for line in ["Start **small this week", "One * task, one agent", "***x** and more"] {
            let words = InsightWords.parse(line)
            #expect(!words.contains { $0.text.contains("*") }, "\(line)")
        }
        #expect(InsightWords.parse("Start **small this week").allSatisfy { !$0.emphasized })
    }

    @Test func plainTextIsTheWordsOnly() {
        #expect(InsightWords.plain("Agenten kan testa, upptäcka fel och **försöka igen**.") == "Agenten kan testa, upptäcka fel och försöka igen.")
        #expect(InsightWords.plain("**Start** small, then grow") == "Start small, then grow")
        #expect(InsightWords.plain("") == "")
    }

    @Test func theWordsComeOneAfterAnotherWithinHalfASecond() {
        #expect(InsightWords.stagger(count: 1) == 0.080)
        #expect(InsightWords.stagger(count: 8) == 0.060)
        #expect(InsightWords.stagger(count: 20) == 0.040)
    }
}
