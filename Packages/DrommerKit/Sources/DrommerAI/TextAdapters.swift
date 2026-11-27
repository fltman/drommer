import Foundation

/// How a request leaves: injectable, so tests answer in each provider's documented form with no key and no network.
public typealias Send = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

/// One POST to a provider and its JSON answer, with the provider's own words on an error (PROVIDERS rule 3).
enum Wire {
    static func post(_ url: URL, headers: [String: String], body: [String: Any], timeout: TimeInterval, provider: String,
                     send: Send) async throws(AIError) -> [String: Any] {
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.timeoutInterval = timeout
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await send(r) } catch {
            if (error as? URLError)?.code == .cancelled || error is CancellationError { throw AIError(.canceled, "Stopped.") }
            throw AIError(.network, "\(provider) couldn't be reached: \(error.localizedDescription)")
        }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard (200..<300).contains(http.statusCode) else {
            throw AIError(http.statusCode == 402 ? .credits : http.statusCode == 401 || http.statusCode == 403 ? .noKey : .http,
                          "\(provider): \(words(obj) ?? "HTTP \(http.statusCode)")")
        }
        guard let obj else { throw AIError(.unreadable, "\(provider)'s answer wasn't JSON.") }
        return obj
    }

    /// Where each provider puts its message: `error.message` (OpenAI, Anthropic, Berget, Grunden, Google),
    /// `error` as text (Ollama), `detail` (fal).
    static func words(_ obj: [String: Any]?) -> String? {
        if let e = obj?["error"] as? [String: Any], let m = e["message"] as? String { return m }
        if let e = obj?["error"] as? String { return e }
        if let d = obj?["detail"] as? String { return d }
        if let d = obj?["detail"] as? [[String: Any]], let m = d.first?["msg"] as? String { return m }
        return nil
    }

    static func bearer(_ key: String) -> [String: String] { key.isEmpty ? [:] : ["Authorization": "Bearer \(key)"] }
}

// MARK: Chat completions (Google's compatible endpoint, Berget, Grunden, Ollama)

/// `POST {base}/chat/completions`: JSON mode by `response_format` where the provider documents it, tools as
/// `tool_calls` with arguments as JSON text, results back as `role: tool` with `tool_call_id`.
public struct ChatCompletionsModel: TextModel, ToolModel {
    public var name: String
    let provider: Provider
    let key: String
    let send: Send

    public init(provider: Provider, model: String, key: String, send: @escaping Send) {
        self.provider = provider
        name = model
        self.key = key
        self.send = send
    }

    var url: URL { URL(string: provider.baseURL + "/chat/completions")! }
    var extra: [String: Any] { provider.id == Provider.grunden.id ? ["reasoning_effort": "low"] : [:] }

    public func completeJSON(system: String, user: String, maxTokens: Int) async throws(AIError) -> String {
        guard !provider.needsKey || !key.isEmpty else { throw AIError(.noKey, "Add a \(provider.name) key in Settings.") }
        var body: [String: Any] = ["model": name, "max_tokens": maxTokens, "messages": [
            ["role": "system", "content": provider.jsonMode ? system : system + "\n\nAnswer with one JSON object only."],
            ["role": "user", "content": user]]]
        if provider.jsonMode { body["response_format"] = ["type": "json_object"] }
        body.merge(extra) { a, _ in a }
        // A model on this Mac may think for a while before it answers (qwen3 took over 30 s, 2026-11-28).
        let obj = try await Wire.post(url, headers: Wire.bearer(key), body: body, timeout: provider.kind == .local ? 120 : 30, provider: provider.name, send: send)
        guard let text = Self.message(obj)?["content"] as? String, !text.isEmpty else { throw AIError(.unreadable, "\(provider.name)'s answer was empty.") }
        return provider.jsonMode ? text : JSONText.extract(text)
    }

    public func complete(messages: [[String: Any]], tools: [[String: Any]]) async throws(AIError) -> ChatReply {
        guard !provider.needsKey || !key.isEmpty else { throw AIError(.noKey, "Add a \(provider.name) key in Settings.") }
        var body: [String: Any] = ["model": name, "messages": messages, "max_tokens": 6_000]
        if !tools.isEmpty {
            body["tools"] = tools
            if provider.id != Provider.ollama.id { body["tool_choice"] = "auto" }   // Ollama: tool_choice not supported
        }
        body.merge(extra) { a, _ in a }
        let obj = try await Wire.post(url, headers: Wire.bearer(key), body: body, timeout: provider.kind == .local ? 180 : 90, provider: provider.name, send: send)
        guard let message = Self.message(obj) else { throw AIError(.unreadable, "\(provider.name)'s answer was empty.") }
        let calls = (message["tool_calls"] as? [[String: Any]] ?? []).enumerated().compactMap { i, c -> ToolCall? in
            guard let f = c["function"] as? [String: Any], let name = f["name"] as? String else { return nil }
            // Arguments are JSON text in the documented form; an object (as Ollama's own API sends) is written out.
            let args = (f["arguments"] as? String) ?? (f["arguments"].flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { String(data: $0, encoding: .utf8) }) ?? "{}"
            return ToolCall(id: c["id"] as? String ?? "call_\(i)", name: name, arguments: args)
        }
        var kept: [String: Any] = ["role": "assistant", "content": message["content"] as? String ?? ""]
        if !calls.isEmpty {
            kept["tool_calls"] = calls.map { ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]] }
        }
        return ChatReply(text: message["content"] as? String ?? "", toolCalls: calls, message: kept)
    }

    static func message(_ obj: [String: Any]) -> [String: Any]? { (obj["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any] }
}

// MARK: Responses (OpenAI, xAI)

/// `POST {base}/responses`, stateless (`store: false`): the conversation goes as input items each time. Tools as
/// `{type: function, name, parameters}`, calls back as `function_call` items with `call_id` and arguments as JSON text,
/// results as `function_call_output`.
public struct ResponsesModel: TextModel, ToolModel {
    public var name: String
    let provider: Provider
    let key: String
    let send: Send

    public init(provider: Provider, model: String, key: String, send: @escaping Send) {
        self.provider = provider
        name = model
        self.key = key
        self.send = send
    }

    var url: URL { URL(string: provider.baseURL + "/responses")! }

    public func completeJSON(system: String, user: String, maxTokens: Int) async throws(AIError) -> String {
        guard !key.isEmpty else { throw AIError(.noKey, "Add a \(provider.name) key in Settings.") }
        // OpenAI: json_object needs the word JSON somewhere in the context ("the API will throw an error" otherwise).
        let body: [String: Any] = ["model": name, "store": false, "max_output_tokens": maxTokens,
                                   "instructions": system + "\n\nAnswer with one JSON object.",
                                   "input": [["role": "user", "content": user]],
                                   "text": ["format": ["type": "json_object"]]]
        let obj = try await Wire.post(url, headers: Wire.bearer(key), body: body, timeout: 30, provider: provider.name, send: send)
        let text = Self.text(obj)
        guard !text.isEmpty else { throw AIError(.unreadable, "\(provider.name)'s answer was empty.") }
        return text
    }

    public func complete(messages: [[String: Any]], tools: [[String: Any]]) async throws(AIError) -> ChatReply {
        guard !key.isEmpty else { throw AIError(.noKey, "Add a \(provider.name) key in Settings.") }
        var body: [String: Any] = ["model": name, "store": false, "max_output_tokens": 6_000, "input": Self.input(messages)]
        if let system = messages.first(where: { $0["role"] as? String == "system" })?["content"] as? String { body["instructions"] = system }
        if !tools.isEmpty { body["tools"] = Self.tools(tools) }
        let obj = try await Wire.post(url, headers: Wire.bearer(key), body: body, timeout: 90, provider: provider.name, send: send)
        let output = obj["output"] as? [[String: Any]] ?? []
        let calls = output.filter { $0["type"] as? String == "function_call" }.compactMap { c -> ToolCall? in
            guard let id = c["call_id"] as? String, let name = c["name"] as? String else { return nil }
            return ToolCall(id: id, name: name, arguments: c["arguments"] as? String ?? "{}")
        }
        let text = Self.text(obj)
        var kept: [String: Any] = ["role": "assistant", "content": text]
        if !calls.isEmpty {
            kept["tool_calls"] = calls.map { ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]] }
        }
        return ChatReply(text: text, toolCalls: calls, message: kept)
    }

    /// The text of the answer: every `output_text` part of every `message` item.
    static func text(_ obj: [String: Any]) -> String {
        (obj["output"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "message" }
            .flatMap { $0["content"] as? [[String: Any]] ?? [] }
            .filter { $0["type"] as? String == "output_text" }
            .compactMap { $0["text"] as? String }.joined()
    }

    /// Chat-completions tools as Responses tools (the function's fields at the top level).
    static func tools(_ tools: [[String: Any]]) -> [[String: Any]] {
        tools.compactMap { t in
            guard let f = t["function"] as? [String: Any] else { return nil }
            var out: [String: Any] = ["type": "function", "name": f["name"] ?? ""]
            if let d = f["description"] { out["description"] = d }
            if let p = f["parameters"] { out["parameters"] = p }
            return out
        }
    }

    /// The chat-completions history as input items (the system prompt goes as `instructions`).
    static func input(_ messages: [[String: Any]]) -> [[String: Any]] {
        var items: [[String: Any]] = []
        for m in messages {
            switch m["role"] as? String {
            case "user": items.append(["role": "user", "content": m["content"] as? String ?? ""])
            case "assistant":
                if let t = m["content"] as? String, !t.isEmpty { items.append(["role": "assistant", "content": t]) }
                for c in m["tool_calls"] as? [[String: Any]] ?? [] {
                    let f = c["function"] as? [String: Any] ?? [:]
                    items.append(["type": "function_call", "call_id": c["id"] ?? "", "name": f["name"] ?? "", "arguments": f["arguments"] ?? "{}"])
                }
            case "tool": items.append(["type": "function_call_output", "call_id": m["tool_call_id"] ?? "", "output": m["content"] as? String ?? ""])
            default: break
            }
        }
        return items
    }
}

// MARK: Anthropic Messages

/// `POST {base}/messages`, `anthropic-version: 2026-10-21` (no temperature, top_p or top_k: a 400 on that version).
/// The system prompt at the top level; tools as `{name, description, input_schema}`; calls back as `tool_use` blocks with
/// an object as input; results as `tool_result` blocks first in the next user message, all of a turn's in one message.
public struct AnthropicModel: TextModel, ToolModel {
    public var name: String
    let provider: Provider
    let key: String
    let send: Send
    static let version = "2026-10-21"

    public init(provider: Provider = .anthropic, model: String, key: String, send: @escaping Send) {
        self.provider = provider
        name = model
        self.key = key
        self.send = send
    }

    var url: URL { URL(string: provider.baseURL + "/messages")! }
    var headers: [String: String] { ["Authorization": "Bearer \(key)", "anthropic-version": Self.version] }

    public func completeJSON(system: String, user: String, maxTokens: Int) async throws(AIError) -> String {
        guard !key.isEmpty else { throw AIError(.noKey, "Add an Anthropic key in Settings.") }
        let body: [String: Any] = ["model": name, "max_tokens": maxTokens, "system": system + "\n\nAnswer with one JSON object only.",
                                   "messages": [["role": "user", "content": user]]]
        let obj = try await Wire.post(url, headers: headers, body: body, timeout: 30, provider: provider.name, send: send)
        let text = Self.text(obj)
        guard !text.isEmpty else { throw AIError(.unreadable, "Anthropic's answer was empty.") }
        return JSONText.extract(text)
    }

    public func complete(messages: [[String: Any]], tools: [[String: Any]]) async throws(AIError) -> ChatReply {
        guard !key.isEmpty else { throw AIError(.noKey, "Add an Anthropic key in Settings.") }
        var body: [String: Any] = ["model": name, "max_tokens": 6_000, "messages": Self.messages(messages)]
        if let system = messages.first(where: { $0["role"] as? String == "system" })?["content"] as? String { body["system"] = system }
        if !tools.isEmpty { body["tools"] = Self.tools(tools) }
        let obj = try await Wire.post(url, headers: headers, body: body, timeout: 90, provider: provider.name, send: send)
        let blocks = obj["content"] as? [[String: Any]] ?? []
        let calls = blocks.filter { $0["type"] as? String == "tool_use" }.compactMap { b -> ToolCall? in
            guard let id = b["id"] as? String, let name = b["name"] as? String else { return nil }
            let input = (b["input"] as? [String: Any]) ?? [:]
            let args = (try? JSONSerialization.data(withJSONObject: input)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
            return ToolCall(id: id, name: name, arguments: args)
        }
        let text = Self.text(obj)
        var kept: [String: Any] = ["role": "assistant", "content": text]
        if !calls.isEmpty {
            kept["tool_calls"] = calls.map { ["id": $0.id, "type": "function", "function": ["name": $0.name, "arguments": $0.arguments]] }
        }
        return ChatReply(text: text, toolCalls: calls, message: kept)
    }

    static func text(_ obj: [String: Any]) -> String {
        (obj["content"] as? [[String: Any]] ?? []).filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
    }

    static func tools(_ tools: [[String: Any]]) -> [[String: Any]] {
        tools.compactMap { t in
            guard let f = t["function"] as? [String: Any] else { return nil }
            return ["name": f["name"] ?? "", "description": f["description"] ?? "", "input_schema": f["parameters"] ?? ["type": "object"]]
        }
    }

    /// The chat-completions history as Anthropic messages: assistant tool calls as `tool_use` blocks, the tool results
    /// that follow gathered into one user message of `tool_result` blocks (first, as the docs require).
    static func messages(_ messages: [[String: Any]]) -> [[String: Any]] {
        var out: [[String: Any]] = []
        var results: [[String: Any]] = []
        func flush() {
            guard !results.isEmpty else { return }
            out.append(["role": "user", "content": results])
            results = []
        }
        for m in messages {
            switch m["role"] as? String {
            case "tool":
                results.append(["type": "tool_result", "tool_use_id": m["tool_call_id"] ?? "", "content": m["content"] as? String ?? ""])
            case "user":
                flush()
                out.append(["role": "user", "content": m["content"] as? String ?? ""])
            case "assistant":
                flush()
                var blocks: [[String: Any]] = []
                if let t = m["content"] as? String, !t.isEmpty { blocks.append(["type": "text", "text": t]) }
                for c in m["tool_calls"] as? [[String: Any]] ?? [] {
                    let f = c["function"] as? [String: Any] ?? [:]
                    let input = (f["arguments"] as? String).flatMap { $0.data(using: .utf8) }.flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? [String: Any]()
                    blocks.append(["type": "tool_use", "id": c["id"] ?? "", "name": f["name"] ?? "", "input": input])
                }
                if !blocks.isEmpty { out.append(["role": "assistant", "content": blocks]) }
            default: break
            }
        }
        flush()
        return out
    }
}

// MARK: From the register

public extension Provider {
    /// The text model for this provider (JSON answers: live analysis, translation, suggestions, the phone).
    func textModel(_ model: String, key: String, send: @escaping Send) -> (any TextModel)? {
        switch textAdapter {
        case .chatCompletions?: id == Provider.openRouter.id ? OpenRouterModel(model: model, key: key, send: send) : ChatCompletionsModel(provider: self, model: model, key: key, send: send)
        case .responses?: ResponsesModel(provider: self, model: model, key: key, send: send)
        case .anthropicMessages?: AnthropicModel(provider: self, model: model, key: key, send: send)
        case nil: nil
        }
    }

    /// The tool-calling model for this provider (the editor chat).
    func toolModel(_ model: String, key: String, send: @escaping Send) -> (any ToolModel)? {
        switch textAdapter {
        case .chatCompletions?: id == Provider.openRouter.id ? OpenRouterToolModel(model: model, key: key, send: send) : ChatCompletionsModel(provider: self, model: model, key: key, send: send)
        case .responses?: ResponsesModel(provider: self, model: model, key: key, send: send)
        case .anthropicMessages?: AnthropicModel(provider: self, model: model, key: key, send: send)
        case nil: nil
        }
    }

    /// The provider's model list (`GET {base}/models`; ids in `data[].id` for all of these), text models only where
    /// the list says what a model is.
    func models(key: String?, send: @escaping Send) async throws(AIError) -> [String] {
        var r = URLRequest(url: URL(string: baseURL + "/models" + (id == Provider.anthropic.id ? "?limit=1000" : ""))!)
        r.timeoutInterval = 15
        if modelsNeedKey {
            guard let key, !key.isEmpty else { throw AIError(.noKey, "Add a \(name) key in Settings to list its models.") }
            r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            if id == Provider.anthropic.id { r.setValue(AnthropicModel.version, forHTTPHeaderField: "anthropic-version") }
        }
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await send(r) } catch { throw AIError(.network, "\(name) couldn't be reached: \(error.localizedDescription)") }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard http.statusCode == 200, let list = obj?["data"] as? [[String: Any]] else {
            throw AIError(.http, "\(name): \(Wire.words(obj) ?? "HTTP \(http.statusCode)")")
        }
        return list.filter { m in
            // Berget's and Grunden's lists say what a model is; keep the chat models.
            if let t = m["model_type"] as? String { return t == "text" || t == "chat" }
            if let t = m["type"] as? String, id != Provider.anthropic.id { return t == "chat" || t == "text" || t == "model" }
            return true
        }.compactMap { $0["id"] as? String }.sorted()
    }
}
