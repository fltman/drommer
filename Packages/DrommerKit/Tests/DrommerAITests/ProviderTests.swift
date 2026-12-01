import Foundation
import Testing
@testable import DrommerAI

/// The providers from the one register (PROVIDERS rules 1–3), each adapter against answers in its provider's documented
/// form (read 2026-11-27). Injected: no key in the environment, nothing leaves the Mac, nothing paid.
@Suite struct ProviderTests {
    /// Records each request and answers with the given JSON.
    final class Wire: @unchecked Sendable {
        var requests: [URLRequest] = []
        var answers: [Any]
        var status = 200
        init(_ answers: Any...) { self.answers = answers }
        var send: Send {
            { [self] r in
                requests.append(r)
                let a = answers.isEmpty ? [String: Any]() : answers.removeFirst()
                let data = try (a as? Data) ?? JSONSerialization.data(withJSONObject: a)   // raw bytes for a download
                return (data, HTTPURLResponse(url: r.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
            }
        }
        func body(_ i: Int = 0) -> [String: Any] { (try? JSONSerialization.jsonObject(with: requests[i].httpBody ?? Data())) as? [String: Any] ?? [:] }
    }

    @Test func theRegisterFollowsTheSeriesList() {
        let ids = Provider.all.map(\.id)
        #expect(ids == ["openrouter", "openai", "anthropic", "xai", "google", "berget", "grunden", "fal", "hedra"])
        #expect(!ids.contains("ollama"), "a local server only after Drömmer's own evaluation (rule 6)")
        for p in Provider.all {
            if p.serves.contains(.text) { #expect(p.textAdapter != nil && p.defaultTextModel != nil, "\(p.id) has no text adapter or default") }
            if p.serves.contains(.image) { #expect(p.imageAdapter != nil && p.defaultImageModel != nil, "\(p.id) has no image adapter or default") }
            #expect(p.baseURL.hasPrefix("https://"), "\(p.id): cloud over https")
            #expect(p.termsKey == "terms.\(p.id)")
        }
        #expect(Provider.all.filter(\.triedWithRealCall).map(\.id) == ["openrouter"], "only what a real call from Drömmer has worked for")
        #expect(Provider.forImages.map(\.id) == ["openrouter", "openai", "google", "fal", "hedra"])
    }

    @Test func chatCompletionsWithJSONMode() async throws {
        let w = Wire(["choices": [["message": ["content": #"{"ok":true}"#]]]])
        let m = try #require(Provider.berget.textModel("zai-org/GLM-5.3-Flash", key: "k", send: w.send))
        #expect(try await m.completeJSON(system: "S", user: "U", maxTokens: 50) == #"{"ok":true}"#)
        #expect(w.requests[0].url?.absoluteString == "https://api.berget.ai/v1/chat/completions")
        #expect(w.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer k")
        #expect((w.body()["response_format"] as? [String: Any])?["type"] as? String == "json_object")
    }

    @Test func withoutJSONModeTheObjectIsCutOutOfTheAnswer() async throws {
        let w = Wire(["choices": [["message": ["content": "Here you are:\n```json\n{\"ok\": 1}\n```"]]]])
        let m = try #require(Provider.grunden.textModel("deepseek-v4.1-flash-1017", key: "k", send: w.send))
        #expect(try await m.completeJSON(system: "S", user: "U", maxTokens: 50) == #"{"ok": 1}"#)
        #expect(w.body()["response_format"] == nil, "Grunden documents no response_format")
        #expect(w.body()["reasoning_effort"] as? String == "low", "omitted means max")
        #expect(((w.body()["messages"] as? [[String: Any]])?.first?["content"] as? String)?.contains("JSON") == true)
    }

    @Test func chatCompletionsToolCalls() async throws {
        let call: [String: Any] = ["id": "c1", "type": "function", "function": ["name": "slide_add", "arguments": #"{"fields":{"title":"A"}}"#]]
        let w = Wire(["choices": [["message": ["content": "", "tool_calls": [call]]]]])
        let m = try #require(Provider.google.toolModel("gemini-3.5-flash-lite", key: "k", send: w.send))
        let reply = try await m.complete(messages: [["role": "user", "content": "Add A"]], tools: [["type": "function", "function": ["name": "slide_add", "parameters": ["type": "object"]]]])
        #expect(reply.toolCalls == [ToolCall(id: "c1", name: "slide_add", arguments: #"{"fields":{"title":"A"}}"#)])
        #expect(w.requests[0].url?.absoluteString == "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")
        #expect(w.body()["tool_choice"] as? String == "auto")
        let o = Wire(["choices": [["message": ["content": "ok"]]]])
        _ = try await Provider.ollama.toolModel("qwen3", key: "", send: o.send)!.complete(messages: [], tools: [["type": "function", "function": ["name": "x"]]])
        #expect(o.body()["tool_choice"] == nil, "Ollama: tool_choice isn't supported")
        #expect(o.requests[0].value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func responsesForOpenAIAndXAI() async throws {
        let w = Wire(["output": [["type": "message", "content": [["type": "output_text", "text": #"{"a":1}"#]]]]])
        let m = try #require(Provider.openAI.textModel("gpt-6.2-astra", key: "k", send: w.send))
        #expect(try await m.completeJSON(system: "S", user: "U", maxTokens: 40) == #"{"a":1}"#)
        let b = w.body()
        #expect(w.requests[0].url?.absoluteString == "https://api.openai.com/v1/responses")
        #expect(b["store"] as? Bool == false, "stateless: nothing kept at the provider for us")
        #expect(((b["text"] as? [String: Any])?["format"] as? [String: Any])?["type"] as? String == "json_object")
        #expect((b["instructions"] as? String)?.contains("JSON") == true, "json_object needs the word JSON")

        let call: [String: Any] = ["type": "function_call", "call_id": "fc1", "name": "slide_add", "arguments": #"{"x":1}"#]
        let x = Wire(["output": [call]])
        let history: [[String: Any]] = [
            ["role": "system", "content": "Sys"], ["role": "user", "content": "Hi"],
            ["role": "assistant", "content": "", "tool_calls": [["id": "fc0", "type": "function", "function": ["name": "talk_read", "arguments": "{}"]]]],
            ["role": "tool", "tool_call_id": "fc0", "content": "{\"slides\":0}"],
        ]
        let reply = try await Provider.xAI.toolModel("grok-4.7", key: "k", send: x.send)!.complete(messages: history, tools: [["type": "function", "function": ["name": "slide_add", "description": "d", "parameters": ["type": "object"]]]])
        #expect(reply.toolCalls == [ToolCall(id: "fc1", name: "slide_add", arguments: #"{"x":1}"#)])
        let xb = x.body()
        #expect(x.requests[0].url?.absoluteString == "https://api.x.ai/v1/responses")
        #expect(xb["instructions"] as? String == "Sys")
        let input = xb["input"] as? [[String: Any]] ?? []
        #expect(input.map { ($0["type"] as? String) ?? ($0["role"] as? String) ?? "" } == ["user", "function_call", "function_call_output"])
        #expect(input.last?["call_id"] as? String == "fc0")
        #expect(((xb["tools"] as? [[String: Any]])?.first)?["name"] as? String == "slide_add", "tools flattened to Responses' shape")
    }

    @Test func anthropicMessages() async throws {
        let w = Wire(["content": [["type": "text", "text": "Sure: {\"ok\":true}"]]])
        let m = try #require(Provider.anthropic.textModel("claude-sonnet-5-5", key: "k", send: w.send))
        #expect(try await m.completeJSON(system: "S", user: "U", maxTokens: 40) == #"{"ok":true}"#)
        #expect(w.requests[0].url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(w.requests[0].value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        #expect(w.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer k")
        let b = w.body()
        #expect(b["temperature"] == nil && b["top_p"] == nil, "removed on 2026-10-21: a 400")
        #expect((b["system"] as? String)?.hasPrefix("S") == true && b["max_tokens"] as? Int == 40)

        let use: [String: Any] = ["type": "tool_use", "id": "tu1", "name": "slide_add", "input": ["fields": ["title": "B"]]]
        let t = Wire(["content": [["type": "text", "text": "Adding."], use], "stop_reason": "tool_use"])
        let history: [[String: Any]] = [
            ["role": "system", "content": "Sys"], ["role": "user", "content": "Hi"],
            ["role": "assistant", "content": "Reading", "tool_calls": [
                ["id": "a", "type": "function", "function": ["name": "talk_read", "arguments": "{}"]],
                ["id": "b", "type": "function", "function": ["name": "library_search", "arguments": #"{"q":"x"}"#]]]],
            ["role": "tool", "tool_call_id": "a", "content": "1"], ["role": "tool", "tool_call_id": "b", "content": "2"],
        ]
        let reply = try await Provider.anthropic.toolModel("claude-sonnet-5-5", key: "k", send: t.send)!.complete(messages: history, tools: [["type": "function", "function": ["name": "slide_add", "parameters": ["type": "object"]]]])
        #expect(reply.text == "Adding.")
        #expect(reply.toolCalls.first?.id == "tu1" && reply.toolCalls.first?.name == "slide_add")
        #expect(reply.toolCalls.first?.arguments.contains("\"title\":\"B\"") == true, "the input object as JSON text")
        let msgs = t.body()["messages"] as? [[String: Any]] ?? []
        #expect(msgs.map { $0["role"] as? String ?? "" } == ["user", "assistant", "user"], "both results in one user message")
        let results = msgs.last?["content"] as? [[String: Any]] ?? []
        #expect(results.map { $0["type"] as? String ?? "" } == ["tool_result", "tool_result"])
        #expect(results.map { $0["tool_use_id"] as? String ?? "" } == ["a", "b"])
        #expect(((msgs[1]["content"] as? [[String: Any]])?.last?["input"] as? [String: Any])?["q"] as? String == "x")
        #expect(((t.body()["tools"] as? [[String: Any]])?.first)?["input_schema"] != nil)
    }

    @Test func errorsAreTheProvidersOwnWords() async {
        let w = Wire(["type": "error", "error": ["type": "overloaded_error", "message": "Overloaded"]])
        w.status = 529
        await #expect(throws: AIError(.http, "Anthropic: Overloaded")) {
            _ = try await Provider.anthropic.textModel("m", key: "k", send: w.send)!.completeJSON(system: "", user: "", maxTokens: 1)
        }
        let o = Wire(["error": "model 'x' not found"])
        o.status = 404
        await #expect(throws: AIError(.http, "Ollama: model 'x' not found")) {
            _ = try await Provider.ollama.textModel("x", key: "", send: o.send)!.completeJSON(system: "", user: "", maxTokens: 1)
        }
        let n = Wire()
        await #expect(throws: AIError(.noKey, "Add a xAI key in Settings.")) {
            _ = try await Provider.xAI.textModel("grok-4.7", key: "", send: n.send)!.completeJSON(system: "", user: "", maxTokens: 1)
        }
        #expect(n.requests.isEmpty, "without a key nothing is sent")
    }

    static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])

    /// Describe with AI follows the text service (Glimmer's check, 2026-12-01: it always went to OpenRouter): the
    /// picture goes with the question in each adapter's documented form, to that service's model that sees pictures.
    @Test func describeGoesToTheTextServiceInItsOwnForm() async throws {
        #expect(Provider.forDescribing.map(\.id) == Provider.forText.map(\.id), "every text service has a model that sees pictures")
        let png = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")!
        let chat: [String: Any] = ["choices": [["message": ["content": " A red dot. "]]]]
        for p in [Provider.openRouter, .google, .berget, .grunden] {
            let w = Wire(chat)
            #expect(try await p.describe(png, language: "sv", key: "k", send: w.send) == "A red dot.")
            #expect(w.requests[0].url?.absoluteString == p.baseURL + "/chat/completions")
            #expect(w.requests[0].value(forHTTPHeaderField: "Authorization") == "Bearer k")
            let b = w.body()
            #expect(b["model"] as? String == p.visionModel, "\(p.id): its model that sees pictures")
            let parts = ((b["messages"] as? [[String: Any]])?.first?["content"] as? [[String: Any]]) ?? []
            #expect(parts.map { $0["type"] as? String ?? "" } == ["text", "image_url"], "\(p.id)")
            #expect(((parts.last?["image_url"] as? [String: Any])?["url"] as? String)?.hasPrefix("data:image/jpeg;base64,") == true, "\(p.id): a data URL")
            #expect((parts.first?["text"] as? String)?.contains("Swedish") == true)
        }
        for p in [Provider.openAI, .xAI] {
            let w = Wire(["output": [["type": "message", "content": [["type": "output_text", "text": "A dot."]]]]])
            #expect(try await p.describe(png, language: "en", key: "k", send: w.send) == "A dot.")
            #expect(w.requests[0].url?.absoluteString == p.baseURL + "/responses")
            let b = w.body()
            #expect(b["model"] as? String == p.visionModel && b["store"] as? Bool == false)
            let parts = ((b["input"] as? [[String: Any]])?.first?["content"] as? [[String: Any]]) ?? []
            #expect(parts.map { $0["type"] as? String ?? "" } == ["input_text", "input_image"], "\(p.id)")
            #expect((parts.last?["image_url"] as? String)?.hasPrefix("data:image/jpeg;base64,") == true, "\(p.id): a data URL as text")
        }
        let w = Wire(["content": [["type": "text", "text": "A dot."]]])
        #expect(try await Provider.anthropic.describe(png, language: "en", key: "k", send: w.send) == "A dot.")
        #expect(w.requests[0].url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(w.requests[0].value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        let parts = ((w.body()["messages"] as? [[String: Any]])?.first?["content"] as? [[String: Any]]) ?? []
        #expect(parts.map { $0["type"] as? String ?? "" } == ["image", "text"])
        let source = parts.first?["source"] as? [String: Any] ?? [:]
        #expect(source["type"] as? String == "base64" && source["media_type"] as? String == "image/jpeg", "raw base64 with its media type")
        #expect(Data(base64Encoded: source["data"] as? String ?? "")?.starts(with: [0xFF, 0xD8]) == true, "the picture as a JPEG")

        // A service with no model that sees pictures is refused before anything is sent; so is a missing key.
        var blind = Provider.grunden
        blind.visionModel = nil
        let none = Wire(chat)
        await #expect(throws: AIError(.unsupported, "Grunden can't describe pictures.")) { try await blind.describe(png, language: "en", key: "k", send: none.send) }
        await #expect(throws: AIError.self) { try await Provider.openAI.describe(png, language: "en", key: "", send: none.send) }
        #expect(none.requests.isEmpty, "nothing left")
    }

    @Test func openAIImagesGenerateAndEditWithBase64() async throws {
        let w = Wire(["data": [["b64_json": Self.png.base64EncodedString()]]], ["data": [["b64_json": Self.png.base64EncodedString()]]])
        #expect(try await Provider.openAI.generateImage(prompt: "sky", base: nil, model: "gpt-image-2.5-sunburst", key: "k", send: w.send) == Self.png)
        #expect(w.requests[0].url?.absoluteString == "https://api.openai.com/v1/images/generations")
        #expect(w.body()["model"] as? String == "gpt-image-2.5-sunburst" && w.body()["images"] == nil)
        _ = try await Provider.openAI.generateImage(prompt: "sky", base: Self.png, model: "gpt-image-2.5-sunburst", key: "k", send: w.send)
        #expect(w.requests[1].url?.absoluteString == "https://api.openai.com/v1/images/edits")
        let sent = ((w.body(1)["images"] as? [[String: Any]])?.first?["image_url"] as? String) ?? ""
        #expect(sent.hasPrefix("data:image/png;base64,"), "the picture as a data URL, never a link to fetch")
    }

    @Test func geminiImagesInlineBothWays() async throws {
        let answer: [String: Any] = ["candidates": [["content": ["parts": [["text": "Here."], ["inlineData": ["mimeType": "image/png", "data": Self.png.base64EncodedString()]]]]]]]
        let w = Wire(answer)
        #expect(try await Provider.google.generateImage(prompt: "sky", base: Self.png, model: "gemini-nano-banana-2.1", key: "k", send: w.send) == Self.png)
        #expect(w.requests[0].url?.absoluteString == "https://generativelanguage.googleapis.com/v1/models/gemini-nano-banana-2.1:generateContent")
        #expect(w.requests[0].value(forHTTPHeaderField: "x-goog-api-key") == "k")
        let parts = ((w.body()["contents"] as? [[String: Any]])?.first?["parts"] as? [[String: Any]]) ?? []
        #expect((parts.last?["inline_data"] as? [String: Any])?["data"] as? String == Self.png.base64EncodedString())
        #expect(((w.body()["generationConfig"] as? [String: Any])?["responseModalities"] as? [String]) == ["IMAGE"])
    }

    @Test func falSyncTakesOnlyThePictureItself() async throws {
        let w = Wire(["images": [["url": "data:image/png;base64,\(Self.png.base64EncodedString())"]]])
        #expect(try await Provider.fal.generateImage(prompt: "sky", base: nil, model: "google/nano-banana-2.1", key: "k", send: w.send) == Self.png)
        #expect(w.requests[0].url?.absoluteString == "https://fal.run/google/nano-banana-2.1")
        #expect(w.requests[0].value(forHTTPHeaderField: "Authorization") == "Key k")
        #expect(w.body()["sync_mode"] as? Bool == true && w.body()["image_urls"] == nil)
        let link = Wire(["images": [["url": "https://v3b.fal.media/files/x.png"]]])
        await #expect(throws: AIError.self) {
            _ = try await Provider.fal.generateImage(prompt: "sky", base: Self.png, model: "google/nano-banana-2.1", key: "k", send: link.send)
        }
        #expect(link.requests[0].url?.absoluteString == "https://fal.run/google/nano-banana-2.1/edit")
        #expect(((link.body()["image_urls"] as? [String])?.first ?? "").hasPrefix("data:image/"), "the input picture as a data URI, never fal's storage")
        let none = Wire()
        await #expect(throws: AIError.self) { _ = try await Provider.fal.generateImage(prompt: "x", base: nil, model: "m", key: "", send: none.send) }
        #expect(none.requests.isEmpty, "no key, no request")
    }

    @Test func hedraUploadsTheBytesThenPollsItsJob() async throws {
        Hedra.pollInterval = 0
        let w = Wire(["url": "https://files.hedra.com/u/abc?sig=1", "content_type": "image/png", "expires_at": "2026-11-28T13:00:00Z"],
                     ["job_id": "j1", "model": "gpt-image-2.5-sunburst", "status": "IN_QUEUE"],
                     ["job_id": "j1", "status": "IN_PROGRESS"], ["job_id": "j1", "status": "COMPLETED"],
                     ["job_id": "j1", "status": "COMPLETED", "outputs": [["status": "COMPLETED", "url": "https://cdn.hedra.com/out.png?sig=2"]]],
                     Self.png)
        #expect(try await Provider.hedra.generateImage(prompt: "sky", base: Self.png, model: "gpt-image-2.5-sunburst", key: "id:secret", send: w.send) == Self.png)
        #expect(w.requests.map { $0.url?.path ?? "" } == ["/v3/files", "/v3/models/gpt-image-2.5-sunburst", "/v3/jobs/j1/status", "/v3/jobs/j1/status", "/v3/jobs/j1", "/out.png"])
        #expect(w.requests[0].value(forHTTPHeaderField: "Authorization") == "Key id:secret")
        #expect(w.requests[0].value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
        #expect(w.requests[0].httpBody.map { $0.range(of: Self.png) != nil } == true, "the picture's bytes go up, never a link to the app")
        let input = w.body(1)["input"] as? [String: Any] ?? [:]
        #expect(input["prompt"] as? String == "sky" && input["aspect_ratio"] as? String == "16:9" && input["resolution"] as? String == "1K")
        #expect(((input["images"] as? [[String: Any]])?.first)?["url"] as? String == "https://files.hedra.com/u/abc?sig=1", "the handle passed back verbatim")
        #expect(w.requests[5].value(forHTTPHeaderField: "Authorization") == nil, "the presigned download goes without the key")

        let failed = Wire(["job_id": "j2"], ["status": "FAILED"], ["status": "FAILED", "error": ["code": "MODERATION_FAILED", "message": "The prompt was refused."]])
        await #expect(throws: AIError(.http, "Hedra: The prompt was refused.")) {
            _ = try await Provider.hedra.generateImage(prompt: "x", base: nil, model: "gpt-image-2.5-sunburst", key: "k", send: failed.send)
        }
        #expect(failed.requests.first?.url?.path == "/v3/models/gpt-image-2.5-sunburst", "no picture, no upload")
    }

    @Test func modelListsComeFromEachProvidersListEndpoint() async throws {
        let b = Wire(["data": [["id": "zai-org/GLM-5.3-Flash", "model_type": "text"], ["id": "some/embedder", "model_type": "embedding"]]])
        #expect(try await Provider.berget.models(key: nil, send: b.send) == ["zai-org/GLM-5.3-Flash"])
        #expect(b.requests[0].value(forHTTPHeaderField: "Authorization") == nil, "Berget's list is public: no key sent")
        let a = Wire(["data": [["id": "claude-sonnet-5-5", "type": "model"], ["id": "claude-haiku-5-5", "type": "model"]], "has_more": false])
        #expect(try await Provider.anthropic.models(key: "k", send: a.send) == ["claude-haiku-5-5", "claude-sonnet-5-5"])
        #expect(a.requests[0].value(forHTTPHeaderField: "anthropic-version") == "2026-10-21")
        await #expect(throws: AIError.self) { _ = try await Provider.openAI.models(key: nil, send: Wire().send) }
    }
}
