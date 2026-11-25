import Foundation

/// One list drives the key fields, the model lists, "key missing" messages, the agent API's key status and the manual
/// (PROVIDERS rule 2). Drömmer starts with OpenRouter for text; the rest of PROVIDERS' list comes when used.
public struct Provider: Sendable, Equatable, Identifiable {
    public var id: String          // the Keychain account and API slug (PROVIDERS rule 1)
    public var name: String
    public var keysURL: String
    public var termsURL: String
    /// True only after a real call from Drömmer has worked (PROVIDERS rule 3: otherwise the window says so).
    public var triedWithRealCall: Bool
    public var defaultTextModel: String

    // Tried with real calls on 2026-11-25 (Anders's yes; invented material): live analysis, translation, the editor
    // chat with tools, and one image (scripts/ai-probe.sh).
    public static let openRouter = Provider(id: "openrouter", name: "OpenRouter", keysURL: "https://openrouter.ai/settings/keys",
                                            termsURL: "https://openrouter.ai/terms", triedWithRealCall: true,
                                            // presenter-2's measured fast choice for live analysis (about 1 s, October 2026).
                                            defaultTextModel: "google/gemini-3.5-flash-lite")
    public static let all: [Provider] = [.openRouter]
}

/// OpenRouter's chat completions, JSON mode. The key goes with each call as an argument and is never kept here,
/// logged or written anywhere (PROVIDERS rule 1). Errors carry the provider's own words.
public struct OpenRouterModel: TextModel {
    public var name: String
    let key: String
    let send: @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)

    public init(model: String, key: String, send: @escaping @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)) {
        name = model
        self.key = key
        self.send = send
    }

    public func completeJSON(system: String, user: String, maxTokens: Int) async throws(AIError) -> String {
        guard !key.isEmpty else { throw AIError(.noKey, "Add an OpenRouter key in Settings to use live analysis.") }
        var r = URLRequest(url: URL(string: "https://openrouter.ai/api/v1/chat/completions")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 20
        r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // Only the app's name; nothing that identifies the person (Glimmer PLAN §2.10).
        r.setValue("Drömmer", forHTTPHeaderField: "X-Title")
        let body: [String: Any] = ["model": name, "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
                                   "response_format": ["type": "json_object"], "max_tokens": maxTokens]
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let data: Data, http: HTTPURLResponse
        do { (data, http) = try await send(r) } catch {
            if (error as? URLError)?.code == .cancelled || error is CancellationError { throw AIError(.canceled, "Canceled.") }
            throw AIError(.network, "OpenRouter couldn't be reached: \(error.localizedDescription)")
        }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard http.statusCode == 200 else {
            let words = ((obj?["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(http.statusCode)"
            throw AIError(http.statusCode == 402 ? .credits : .http, "OpenRouter: \(words)")
        }
        guard let content = ((obj?["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String, !content.isEmpty else {
            throw AIError(.unreadable, "OpenRouter's answer was empty.")
        }
        return content
    }
}
