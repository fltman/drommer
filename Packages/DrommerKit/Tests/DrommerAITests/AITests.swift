import DrommerCore
import DrommerSession
import Foundation
import Testing
@testable import DrommerAI

/// presenter-2's insight cases (tests/insights.test.ts), ported one by one; all utterances invented.
@Suite struct InsightFilterTests {
    @Test func aFaithfulParaphraseKeepsItsEmphasis() {
        let latest = "Vi behöver fortfarande människor som granskar det som AI föreslår."
        let insight = "AI:s förslag behöver fortfarande **mänsklig granskning**."
        #expect(InsightFilter.grounded(insight, evidence: latest, latest: latest, language: nil) == insight)
    }

    @Test func commentaryNeverReachesTheStage() {
        let latest = "Vi behöver människor som granskar AI. Sådär, nu var det slut."
        for c in ["Talaren indikerade ett slut på något.", "Presentatören förklarar att människor behövs.", "Talarens budskap handlar om mänsklig granskning.",
                  "The speaker indicated the end of something.", "Han säger att människor behövs.", "Yttrandet antyder en övergång till nästa ämne."] {
            #expect(InsightFilter.grounded(c, evidence: latest, latest: latest, language: nil).isEmpty, "\(c)")
        }
    }

    @Test func onlyTheLatestSpeechCanSupportIt() {
        let insight = "AI:s förslag behöver mänsklig granskning.", previous = "AI:s förslag behöver alltid mänsklig granskning."
        #expect(InsightFilter.grounded(insight, evidence: previous, latest: "Nu ska vi se vad som händer.", language: nil).isEmpty)
        #expect(InsightFilter.grounded(insight, evidence: "", latest: previous, language: nil).isEmpty)
        #expect(InsightFilter.grounded(insight, evidence: "AI:s förslag behöver påhittad mänsklig granskning.", latest: previous, language: nil).isEmpty)
    }

    @Test func endingsAndDirectionsGiveNothing() {
        for latest in ["Sådär, nu var det slut.", "Nu går vi vidare till nästa bild.", "Vi stannar kvar här.", "Tack för idag.", "That's it.", "We're done.", "Next slide please."] {
            #expect(InsightFilter.isOnlyStageDirection(latest), "\(latest)")
            #expect(InsightFilter.grounded("AI ger oss nya möjligheter.", evidence: latest, latest: latest, language: nil).isEmpty)
        }
        #expect(!InsightFilter.isOnlyStageDirection("AI gör att vi kan gå från idé till prototyp."))
        #expect(!InsightFilter.isOnlyStageDirection("Det är inte slut på möjligheterna."))
    }

    @Test func questionsNumbersAndLongLinesAreDiscarded() {
        let latest = "AI kan hjälpa oss att sammanfatta material och hitta nya idéer för vårt dagliga arbete i teamet."
        #expect(InsightFilter.grounded("Kan AI hjälpa oss?", evidence: latest, latest: latest, language: nil).isEmpty)
        #expect(InsightFilter.grounded("AI sparar 50% av tiden.", evidence: latest, latest: latest, language: nil).isEmpty)
        #expect(InsightFilter.grounded(latest, evidence: latest, latest: latest, language: nil).isEmpty)
        let ok = "AI kan hjälpa oss att sammanfatta material och hitta **nya idéer**."
        #expect(InsightFilter.grounded(ok, evidence: latest, latest: latest, language: nil) == ok)
        #expect(InsightFilter.grounded("**AI kan hjälpa oss sammanfatta material.**", evidence: latest, latest: latest, language: nil) == "AI kan hjälpa oss sammanfatta material.")
    }

    @Test func theOtherLanguageIsDiscarded() {
        let latest = "We didn't say stop when the train ran fast, did we?"
        #expect(InsightFilter.grounded("Vi sa inte stopp när tåget gick fort", evidence: latest, latest: latest, language: "en").isEmpty)
        #expect(InsightFilter.grounded("We didn't say **stop** when the train ran fast.", evidence: latest, latest: latest, language: "en") == "We didn't say **stop** when the train ran fast.")
        let sv = "Vi behöver fortfarande människor som granskar det som AI föreslår."
        #expect(InsightFilter.grounded("We still need **human review** of AI.", evidence: sv, latest: sv, language: "sv").isEmpty)
        #expect(!InsightFilter.isOtherLanguage("**Everything is possible** gäller verkligen AI", language: "sv"))
        #expect(!InsightFilter.isOtherLanguage("Volvo builds cars in Göteborg", language: "en"))
    }

    @Test func holdWords() {
        #expect(InsightFilter.isExplicitHold("Vi ska inte gå vidare än"))
        #expect(InsightFilter.isExplicitHold("Not yet, one more thing"))
        #expect(!InsightFilter.isExplicitHold("Nu går vi vidare"))
    }
}

/// A model that answers what it is told, and remembers what it was asked.
actor FakeModel: TextModel {
    nonisolated let name = "fake"
    var answer: String
    var asked: [(system: String, user: String)] = []
    init(_ answer: String) { self.answer = answer }
    func completeJSON(system: String, user: String, maxTokens: Int) async throws(AIError) -> String {
        asked.append((system, user))
        return answer
    }
}

@Suite struct AnalysisTests {
    let talk = Talk(settings: TalkSettings(title: "Invented", speaker: "A. Speaker", brief: "Brief", language: "en", spokenLanguage: "sv", insightLanguage: "en"))

    @Test func theAnswerGoesThroughTheFilters() async throws {
        let latest = "Vi behöver fortfarande människor som granskar det som AI föreslår."
        let model = FakeModel(#"{"advance": true, "reason": "Talaren går vidare", "insight": "AI suggestions still need **human review**.", "insightEvidence": "Vi behöver fortfarande människor som granskar det som AI föreslår", "coach": "Pause.", "question": "", "answer": "", "slideRequest": ""}"#)
        let a = try await LiveAnalysis.analyze(latest, talk: talk, current: SlideContent(title: "Now"), next: SlideContent(title: "Next"), recent: [], model: model)
        #expect(a.advance && a.insight == "AI suggestions still need **human review**." && a.coach == "Pause." && a.slideRequest == nil)
        let asked = await model.asked
        #expect(asked.first?.system.contains("insight is ALWAYS written in English") == true)
        #expect(asked.first?.system.contains("latest: \"Vi behöver fortfarande människor som granskar det som AI föreslår.\"\ninsight: \"AI suggestions still need **human review**.\"") == true)
    }

    @Test func hardRulesOverTheModel() throws {
        let hold = try LiveAnalysis.parse(#"{"advance": true, "insight": "", "insightEvidence": ""}"#, latest: "Vi går inte vidare än", insightLanguage: "sv", hasNext: true)
        #expect(!hold.advance)
        let last = try LiveAnalysis.parse(#"{"advance": true}"#, latest: "Nu kör vi", insightLanguage: "sv", hasNext: false)
        #expect(!last.advance)
        let request = try LiveAnalysis.parse(#"{"advance": true, "insight": "Teamet är viktigt för oss", "insightEvidence": "visa sliden om teamet", "slideRequest": "teamet"}"#, latest: "Kan vi visa sliden om teamet", insightLanguage: "sv", hasNext: true)
        #expect(!request.advance && request.insight.isEmpty && request.slideRequest == "teamet")
        #expect(throws: AIError.self) { try LiveAnalysis.parse("not json", latest: "x", insightLanguage: "sv", hasNext: true) }
        #expect(throws: AIError.self) { try LiveAnalysis.parse(#"{"advance": "yes"}"#, latest: "x", insightLanguage: "sv", hasNext: true) }
        let fenced = try LiveAnalysis.parse("```json\n{\"advance\": false}\n```", latest: "x", insightLanguage: "sv", hasNext: true)
        #expect(!fenced.advance)
    }

    @Test func thePrivateContextGoesToTheModelNotTheStage() {
        let payload = LiveAnalysis.userPayload(talk: talk, current: SlideContent(title: "Now", notes: ["Note"]), next: nil, recent: ["a", "latest"], latest: "latest")
        #expect(payload.contains("\"brief\":\"Brief\"") && payload.contains("\"recent\":[\"a\"]") && payload.contains("\"nextForNavigationOnly\":null"))
    }

    @Test func rehearsalSuggestsOnTheCueOrATransitionWithAKeyword() {
        let next = SlideContent(title: "Agent", cue: "Men tänk om AI också kan göra jobbet åt oss.", keywords: ["agent", "göra jobbet"])
        #expect(RehearsalAnalysis.analyze("Men tänk om AI också kan göra jobbet åt oss!", current: nil, next: next).advance)
        #expect(RehearsalAnalysis.analyze("Nu går vi till agenten, agent alltså", current: nil, next: next).advance)
        #expect(!RehearsalAnalysis.analyze("En agent är spännande", current: nil, next: next).advance, "a topic alone isn't a move")
        #expect(!RehearsalAnalysis.analyze("Nu ska vi inte prata om agent än", current: nil, next: next).advance)
        #expect(!RehearsalAnalysis.analyze("Nästa agent", current: nil, next: nil).advance)
    }
}

@Suite struct SlideRequestTests {
    func library() -> Library {
        Library(slides: [LibrarySlide(slide: Slide(content: SlideContent(title: "Barnskyddsteamet", accent: "Vilka vi är")), assets: []),
                         LibrarySlide(slide: Slide(content: SlideContent(title: "Poll", media: .poll(question: "?", options: ["a", "b"]))), assets: [])])
    }

    @Test func findsTheChosenSlideAndLeavesPollsOut() async throws {
        let lib = library()
        let model = FakeModel(#"{"id": "\#(lib.slides[0].id.uuidString)", "reason": "matches"}"#)
        let found = try await SlideRequest.find("barnskydds teamet", in: lib, language: "sv", model: model)
        #expect(found?.title == "Barnskyddsteamet")
        let asked = await model.asked
        #expect(asked.first?.user.contains("Poll") == false, "polls belong to their own moment")
        let none = try await SlideRequest.find("rollercoaster", in: lib, language: "sv", model: FakeModel(#"{"id": "", "reason": "none"}"#))
        #expect(none == nil)
    }

    @Test func aDetourShowsTheSlideAndItsShownSubslides() {
        let s = LibrarySlide(slide: Slide(content: SlideContent(title: "Main"), subslides: [Subslide(content: SlideContent(title: "Hidden", enabled: false)), Subslide(content: SlideContent(title: "Shown"))]), assets: [])
        #expect(SlideRequest.detour(s, query: "q", language: "en").steps.map(\.title) == ["Main", "Shown"])
    }
}

@Suite struct OpenRouterTests {
    @Test func theKeyGoesOnlyInTheCallAndErrorsAreTheProvidersWords() async throws {
        final class Seen: @unchecked Sendable { var auth: String?; var title: String? }
        let seen = Seen()
        let ok = OpenRouterModel(model: "m", key: "sk-test") { r in
            seen.auth = r.value(forHTTPHeaderField: "Authorization"); seen.title = r.value(forHTTPHeaderField: "X-Title")
            let body = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": "{\"advance\": false}"]]]])
            return (body, HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        #expect(try await ok.completeJSON(system: "s", user: "u", maxTokens: 10) == "{\"advance\": false}")
        #expect(seen.auth == "Bearer sk-test" && seen.title == "Drömmer")
        let broke = OpenRouterModel(model: "m", key: "k") { r in
            (try JSONSerialization.data(withJSONObject: ["error": ["message": "Insufficient credits"]]), HTTPURLResponse(url: r.url!, statusCode: 402, httpVersion: nil, headerFields: nil)!)
        }
        await #expect(throws: AIError(.credits, "OpenRouter: Insufficient credits")) { try await broke.completeJSON(system: "s", user: "u", maxTokens: 10) }
        await #expect(throws: AIError.self) { try await OpenRouterModel(model: "m", key: "") { _ in throw URLError(.badURL) }.completeJSON(system: "", user: "", maxTokens: 1) }
    }
}


@Suite struct LocalRequestTests {
    @Test func explicitRequestsAreFoundWithoutAI() {
        #expect(RehearsalAnalysis.libraryRequest("Visa sliden om barnskyddsteamet.") == "barnskyddsteamet")
        #expect(RehearsalAnalysis.libraryRequest("Kan vi ta fram bilden på berg- och dalbanan?") == "berg- och dalbanan")
        #expect(RehearsalAnalysis.libraryRequest("Show me the slide about the rollercoaster") == "the rollercoaster")
        #expect(RehearsalAnalysis.libraryRequest("Som ni ser på bilden är det svårt") == nil, "pointing at the picture is no request")
        #expect(RehearsalAnalysis.libraryRequest("Nästa bild, tack") == nil)
        let a = RehearsalAnalysis.analyze("Visa sliden om teamet", current: nil, next: SlideContent(title: "Next", cue: "Visa sliden om teamet"))
        #expect(a.slideRequest == "teamet" && !a.advance)
    }

    @Test func theLibrarysOwnSearchPicksTheSlide() {
        let lib = Library(slides: [LibrarySlide(slide: Slide(content: SlideContent(title: "Barnskyddsteamet")), assets: []),
                                   LibrarySlide(slide: Slide(content: SlideContent(title: "Barnskydd quiz", media: .poll(question: "?", options: ["a", "b"]))), assets: [])])
        #expect(RehearsalAnalysis.findLocally("barnskydsteamet", in: lib)?.title == "Barnskyddsteamet")
        #expect(RehearsalAnalysis.findLocally("rollercoaster", in: lib) == nil)
    }
}

@Suite struct SMSAnswerTests {
    @Test func onlyPublicMaterialGoesToTheService() async throws {
        let talk = Talk(settings: TalkSettings(title: "Invented", language: "sv"), slides: [
            Slide(content: SlideContent(title: "Relays", accent: "forward only", notes: ["PRIVATE NOTE"], summary: "What a relay does")),
        ])
        let model = FakeModel(#"{"answer": "Det  vidarebefordrar krypterade paket."}"#)
        let a = try await SMSAnswer.answer("Vad gör reläet?", talk: talk, model: model)
        #expect(a == "Det vidarebefordrar krypterade paket.")
        let asked = try #require(await model.asked.first)
        #expect(asked.user.contains("Relays") && asked.user.contains("Vad gör reläet?"))
        #expect(!asked.user.contains("PRIVATE NOTE"), "notes are never sent")
        #expect(asked.system.contains("Swedish"))
    }
}

@Suite struct CreditTests {
    func r(_ s: Int, _ json: String) -> (status: Int, body: Data) { (s, Data(json.utf8)) }

    @Test func balanceKeyLimitAndUnknown() {
        let b = CreditBalance.from(credits: r(200, #"{"data":{"total_credits":20,"total_usage":7.5}}"#), key: r(200, #"{"data":{"limit":null,"limit_remaining":null}}"#))
        #expect(b.status == .balance && b.remainingUSD == 12.5 && !b.limitedByKey)
        let k = CreditBalance.from(credits: r(200, #"{"data":{"total_credits":20,"total_usage":7.5}}"#), key: r(200, #"{"data":{"limit":5,"limit_remaining":3}}"#))
        #expect(k.remainingUSD == 3 && k.limitedByKey && k.accountUSD == 12.5, "the key's lower limit is what the app can spend")
        let only = CreditBalance.from(credits: r(403, "{}"), key: r(200, #"{"data":{"limit":5,"limit_remaining":-1}}"#))
        #expect(only.status == .keyLimit && only.remainingUSD == 0)
        #expect(CreditBalance.from(credits: r(401, "{}"), key: nil).status == .unverified)
        #expect(CreditBalance.from(credits: nil, key: nil).status == .unavailable)
        #expect(CreditBalance.from(credits: r(200, #"{"data":{"total_credits":true,"total_usage":1}}"#), key: nil).status == .unavailable)
    }
}

/// Live insights as aipresenterv5 had them (2026-12-01): the insights already shown on the slide go to the model as a
/// list not to repeat, and each insight has a kind: a quote only when its words were really said.
@Suite struct InsightKindAndHistoryTests {
    let talk = Talk(settings: TalkSettings(title: "Invented", language: "en", spokenLanguage: "en", insightLanguage: "en"))
    let latest = "Agents can test their own work."

    @Test func theInsightsShownOnTheSlideGoToTheModelAsOnesNotToRepeat() async throws {
        let model = FakeModel(#"{"advance": false, "insight": "", "insightEvidence": ""}"#)
        _ = try await LiveAnalysis.analyze(latest, talk: talk, current: SlideContent(title: "Now"), next: nil, recent: [],
                                           shown: ["Older **point** one.", "Older point two."], model: model)
        let asked = try #require(await model.asked.first)
        #expect(asked.user.contains(#""shownOnThisSlide":["Older **point** one.","Older point two."]"#))
        #expect(asked.system.contains("shownOnThisSlide lists the insights the audience has already seen on this slide. Never repeat them"))
        #expect(asked.system.contains(#""insightKind":"quote|statement|insight""#))
    }

    func parse(_ insight: String, kind: String?, evidence: String = "Agents can test their own work", latest: String? = nil, recent: [String] = []) throws -> Analysis {
        var o: [String: Any] = ["advance": false, "insight": insight, "insightEvidence": evidence]
        if let kind { o["insightKind"] = kind }
        let json = String(decoding: try JSONSerialization.data(withJSONObject: o), as: UTF8.self)
        return try LiveAnalysis.parse(json, latest: latest ?? self.latest, insightLanguage: "en", hasNext: false, recent: recent)
    }

    @Test func theKindIsTheModelsWhenItHoldsAndAQuoteMustBeVerbatim() throws {
        #expect(try parse("Agents can test **their own work**.", kind: "quote").insightKind == .quote)
        #expect(try parse("Agents check **their own** output.", kind: "quote").insightKind == .statement, "words that weren't said are no quote")
        #expect(try parse("Agents check **their own** output.", kind: "statement").insightKind == .statement)
        #expect(try parse("Agents **self-test**.", kind: "INSIGHT", evidence: "Agents can test their own work").insightKind == .insight)
        // A quote of what was said a moment before (in recent) is verbatim too.
        #expect(try parse("A **person** still has to look", kind: "quote", evidence: "Agents can test their own work",
                          recent: ["And a person still has to look at it."]).insightKind == .quote)
    }

    @Test func aMissingOrUnknownKindIsDerived() throws {
        #expect(try parse("Agents can test **their own work**.", kind: nil).insightKind == .quote)
        #expect(try parse("Agents check **their own** output.", kind: "slogan").insightKind == .statement)
    }
}
