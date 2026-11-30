import DrommerAgent
import DrommerAI
import DrommerCore
import Foundation

// Drömmer's own evaluation of local models in Ollama (PROVIDERS rule 6): a model is offered only once it has passed,
// in Swedish and in tool calls. Free and on this Mac; run under the series' model lock, one model at a time, each
// unloaded after (keep_alive 0):
//   ~/Projekt/the-apps/tools/with-model-lock.sh drommer -- Packages/DrommerKit/.build/debug/ollama-eval [model …]
// With no models named, every model Ollama lists except embedders. Invented material only.
//   ollama-eval --chat "<request>" --times N <model>   one chat request through Drömmer's own chat turn (EditorChat.run,
//   the register's tools, each call checked as in the window), N times on an invented talk: did it add a slide, which,
//   and how long it took (2026-11-30, the series film's clip D1).

let base = "http://127.0.0.1:11434"
// Ollama on 127.0.0.1: through LocalHTTP, which caches nothing (the shared session kept redirects, a964872).
let send: Send = { r in
    let (d, resp) = try await LocalHTTP.session.data(for: r)
    return (d, resp as! HTTPURLResponse)
}

func listed() async -> [String] {
    (try? await Provider.ollama.models(key: nil, send: send))?.filter { !$0.hasPrefix("bge") && !$0.contains("embed") } ?? []
}

func unload(_ model: String) async {
    var r = URLRequest(url: URL(string: base + "/api/generate")!)
    r.httpMethod = "POST"
    r.httpBody = try? JSONSerialization.data(withJSONObject: ["model": model, "keep_alive": 0])
    _ = try? await LocalHTTP.session.data(for: r)
}

/// Swedish enough: Swedish letters or common Swedish words, and not the English it came from.
func swedish(_ s: String, notEqualTo english: String = "") -> Bool {
    let l = " " + s.lowercased() + " "
    // (2026-11-28: "Sveriges huvudstad heter Stockholm." was failed for want of these words; "heter" and the like added.)
    let words = [" och ", " är ", " till ", " med ", " för ", " vi ", " det ", " en ", " ett ", " på ", " heter ", " kallas ", " vad ", "välkommen", "säg", "huvudstad"]
    return !s.isEmpty && s != english && (l.contains("å") || l.contains("ä") || l.contains("ö") || words.contains { l.contains($0) })
}

struct Outcome { var name: String; var ok: Bool; var detail: String; var seconds: Double }

func timed(_ name: String, _ body: () async -> (Bool, String)) async -> Outcome {
    let start = Date()
    let (ok, detail) = await body()
    return Outcome(name: name, ok: ok, detail: detail, seconds: Date().timeIntervalSince(start))
}

func evaluate(_ model: String) async -> [Outcome] {
    guard let text = Provider.ollama.textModel(model, key: "", send: send), let tools = Provider.ollama.toolModel(model, key: "", send: send) else { return [] }
    var out: [Outcome] = []
    // Swedish: Drömmer's own translation request, twice, and a Swedish JSON answer.
    let slides = [SlideContent(title: "Welcome to the kickoff", accent: "for an invented team", notes: ["Say hello and thank everyone for coming."]),
                  SlideContent(title: "What we learned this year", accent: "three short lessons", notes: ["Keep it short; ask for questions at the end."])]
    for (i, c) in slides.enumerated() {
        out.append(await timed("translate \(i + 1) to Swedish") {
            do throws(AIError) {
                let t = try await Translation.translate(c, to: "sv-SE", model: text)
                let title = t.title ?? "", note = t.notes?.first ?? ""
                return (swedish(title, notEqualTo: c.title) && swedish(note, notEqualTo: c.notes[0]), "\(title) / \(note)")
            } catch { return (false, error.message) }
        })
    }
    out.append(await timed("Swedish JSON answer") {
        do throws(AIError) {
            let a = try await text.completeJSON(system: "Du svarar alltid på svenska, med ett JSON-objekt {\"svar\": \"...\"}.",
                                                user: "Vad heter Sveriges huvudstad, och vad kallas den ibland? Svara med en mening.", maxTokens: 200)
            let svar = ((try? JSONSerialization.jsonObject(with: Data(a.utf8))) as? [String: Any])?["svar"] as? String ?? ""
            return (svar.contains("Stockholm") && swedish(svar), svar.isEmpty ? a : svar)
        } catch { return (false, error.message) }
    })
    // Tool calls: Drömmer's own operations as tools; the model must add the named slide with slide_add.
    let ops = EditorChat.operationTools(Operations.all.map { ($0.name, $0.description, $0.params.json) })
    let asks = [("Add a slide titled Plan at the end of the talk.", "Plan"),
                ("Please add one new slide whose title is Budget.", "Budget"),
                ("Lägg till en slide med rubriken Tidplan.", "Tidplan")]
    for (ask, title) in asks {
        out.append(await timed("tool call: \(title)") {
            let messages: [[String: Any]] = [
                ["role": "system", "content": "You change a talk in the presentation app Drömmer with the tools. The talk has no slides yet. Use slide_add to add slides; put the title in fields.title."],
                ["role": "user", "content": ask]]
            do throws(AIError) {
                let reply = try await tools.complete(messages: messages, tools: ops)
                guard let call = reply.toolCalls.first(where: { $0.name == "slide_add" }) else {
                    return (false, "no slide_add: \(reply.toolCalls.map(\.name)) \(reply.text.prefix(120))")
                }
                let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? [String: Any]
                let got = (args?["fields"] as? [String: Any])?["title"] as? String
                // The call must also pass Drömmer's own schema check, as a real chat step would.
                let op = Operations.named("slide_add")!
                let valid = (try? Operations.edits(for: op, params: args ?? [:], talk: Talk())) != nil
                return (got == title && valid, "\(call.arguments.prefix(160))\(valid ? "" : " (refused by the schema)")")
            } catch { return (false, error.message) }
        })
    }
    return out
}

/// The chat turn the window runs, on an invented talk; what it added each time.
func chatProbe(_ model: String, request: String, times: Int) async -> Int {
    guard let tools = Provider.ollama.toolModel(model, key: "", send: send) else { return 0 }
    var talk = Talk()
    talk.settings.title = "Agents at Work"
    talk.settings.audience = "Team leads who already use AI chat every day"
    talk.slides = ["Agents at Work", "Where the hours go", "From asking to handing over", "You stay in charge"].map { Slide(content: SlideContent(title: $0)) }
    let ops = EditorChat.operationTools(Operations.all.map { ($0.name, $0.description, $0.params.json) })
    let toEdits: @Sendable (String, [String: Any], Talk) throws -> (edits: [TalkEdit], created: UUID?) = { name, args, talk in
        guard let op = Operations.named(name) else { throw EditError("unknown_op", "\(name) isn't an operation.") }
        do throws(Schema.Failure) { return try Operations.edits(for: op, params: args, talk: talk) } catch { throw EditError("bad_params", error.description) }
    }
    var good = 0
    for i in 1...times {
        let start = Date()
        var line = ""
        do throws(AIError) {
            let o = try await EditorChat.run(message: request, history: [], talk: talk, language: "en", model: tools, operations: ops, readers: .none, toEdits: toEdits)
            let after = (try? talk.applying(o.edits)) ?? talk
            let had = Set(talk.slides.map(\.id))
            let added: [SlideContent] = after.slides.flatMap { s in (had.contains(s.id) ? [] : [s.content]) + s.subslides.map(\.content) }
            let ok = added.count == 1 && added[0].title.lowercased().contains("start small")
            if ok { good += 1 }
            line = "\(ok ? "ok  " : "FAIL") added \(added.map { "\"\($0.title)\" / \"\($0.accent)\"" }) done \(o.done) reply \"\(o.reply.prefix(100))\""
        } catch { line = "FAIL \(error.message)" }
        print(String(format: "  %d  %5.1f s  %@", i, Date().timeIntervalSince(start), line))
    }
    await unload(model)
    print("  \(model): \(good)/\(times) added the slide asked for")
    return good
}

var models = Array(CommandLine.arguments.dropFirst())
if let c = models.firstIndex(of: "--chat"), c + 1 < models.count {
    let request = models[c + 1]
    var times = 5
    if let t = models.firstIndex(of: "--times"), t + 1 < models.count { times = Int(models[t + 1]) ?? 5; models.removeSubrange(t...(t + 1)) }
    models.removeAll { $0 == "--chat" || $0 == request }
    guard let m = models.first else { print("name the model"); exit(2) }
    print("== \(m), chat: \(request)")
    exit(await chatProbe(m, request: request, times: times) == times ? 0 : 1)
}
if models.isEmpty { models = await listed() }
guard !models.isEmpty else { print("Ollama lists no models (is it running on 127.0.0.1:11434?)"); exit(2) }
var passed: [String] = []
for m in models {
    print("== \(m)")
    let results = await evaluate(m)
    await unload(m)
    for r in results { print(String(format: "  %@ %-28@ %5.1f s  %@", r.ok ? "ok  " : "FAIL", r.name as NSString, r.seconds, String(r.detail.prefix(140)))) }
    let ok = !results.isEmpty && results.allSatisfy(\.ok)
    print("  \(m): \(ok ? "PASSED" : "not passed") (\(results.filter(\.ok).count)/\(results.count))")
    if ok { passed.append(m) }
}
print("passed: \(passed)")
