import DrommerAgent
import DrommerAI
import DrommerCore
import DrommerSession
import Foundation

// ai-probe <out folder> [--image]: real calls to OpenRouter with invented material, to see that Drömmer's AI parts
// work with a real provider (Anders said yes on 2026-11-25: text and one image). The key comes from the environment
// (OPENROUTER_API_KEY) for this run only; it is never printed, logged or written.
let args = CommandLine.arguments
guard args.count >= 2 else { print("usage: ai-probe <out folder> [--image]"); exit(2) }
let out = URL(fileURLWithPath: args[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
guard let key = ProcessInfo.processInfo.environment["OPENROUTER_API_KEY"], !key.isEmpty else { print("no OPENROUTER_API_KEY in the environment"); exit(2) }
let send: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse) = { r in
    let (d, resp) = try await URLSession.shared.data(for: r)
    return (d, resp as! HTTPURLResponse)
}
let modelID = Provider.openRouter.defaultTextModel ?? "google/gemini-3.5-flash-lite"
let text = OpenRouterModel(model: modelID, key: key, send: send)
var failures = 0
@MainActor func report(_ name: String, _ ok: Bool, _ detail: String) {
    print("\(ok ? "ok  " : "FAIL") \(name): \(detail)")
    if !ok { failures += 1 }
}

// 1. Live analysis on invented utterances.
let talk = Talk(settings: TalkSettings(title: "Från svar till handling", speaker: "A. Talare", audience: "Påhittat ledningsteam", brief: "Ett påhittat föredrag om AI-agenter.",
                                       language: "sv", spokenLanguage: "sv", insightLanguage: "sv"))
let current = SlideContent(title: "Vi har lärt oss", accent: "att fråga.", notes: ["Beskriv det bekanta."])
let next = SlideContent(title: "Men tänk om AI också", accent: "kunde göra jobbet.", cue: "Men tänk om AI också kan göra jobbet åt oss.", keywords: ["agent"])
for line in ["Vi behöver fortfarande människor som granskar det som AI föreslår.",
             "Men tänk om AI också kan göra jobbet åt oss. Nu går vi från assistent till agent.",
             "Vi ska inte gå vidare än, en sak till om frågorna.",
             "Kan vi visa sliden om barnskyddsteamet?"] {
    let start = Date()
    do {
        let a = try await LiveAnalysis.analyze(line, talk: talk, current: current, next: next, recent: [], model: text)
        report("live analysis", true, "\(Int(Date().timeIntervalSince(start) * 1000)) ms · advance \(a.advance) · insight \"\(a.insight)\" · request \(a.slideRequest ?? "-") · coach \"\(a.coach.prefix(60))\"")
    } catch {
        report("live analysis", false, error.message)
    }
}

// 2. Translation.
do {
    let t = try await Translation.translate(SlideContent(title: "Vi har lärt oss", accent: "att fråga.", notes: ["Beskriv det bekanta.", "Ta ett enkelt exempel."]), to: "en", model: text)
    report("translation", t.title != nil && t.notes?.count == 2, "\(t.title ?? "-") / \(t.accent ?? "-") / \(t.notes ?? [])")
} catch {
    report("translation", false, error.message)
}

// 3. The editor chat builds a short talk from an invented brief, with the register's operations.
do {
    let tools = OpenRouterToolModel(model: modelID, key: key, send: send)
    let ops = EditorChat.operationTools(Operations.all.map { ($0.name, $0.description, $0.params.json) })
    let start = Date()
    let o = try await EditorChat.run(message: "Bygg ett föredrag på 10 minuter utifrån briefen: tre huvudslides, och en subslide under den andra. Korta talaranteckningar.",
                                     history: [], talk: talk, language: "sv", model: tools, operations: ops, readers: .none,
                                     toEdits: { name, args, t in
                                         guard let op = Operations.named(name) else { throw EditError("unknown", name) }
                                         do throws(Schema.Failure) { return try Operations.edits(for: op, params: args, talk: t) } catch { throw EditError("bad", error.description) }
                                     })
    let built = try talk.applying(o.edits)
    let outline = built.slides.map { "\($0.content.title) [\($0.subslides.count)]" }.joined(separator: " · ")
    report("editor chat", !o.edits.isEmpty, "\(Int(Date().timeIntervalSince(start) * 1000)) ms · \(o.done.count) operations · \(outline) · reply \"\(o.reply.prefix(120))\" · held back \(o.heldBack.count)")
} catch {
    report("editor chat", false, "\(error)")
}

// 4. One image (paid; Anders said yes to one).
if args.contains("--image") {
    do {
        let data = try await ImageAI.generate(prompt: "A calm, abstract night-blue sky over invented hills, no text, no people.", base: nil, model: ImageAI.defaultModel, key: key, send: send)
        let file = out.appending(path: "generated.png")
        try data.write(to: file)
        report("image", MediaAsset.sniff(data)?.kind == .image, "\(data.count) bytes → \(file.path)")
    } catch {
        report("image", false, "\(error)")
    }
}
print(failures == 0 ? "\nall calls worked" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
