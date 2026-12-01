import Foundation

/// One list drives the key fields, the model lists, "key missing" messages, the agent API's key status, the guide and
/// the manual (PROVIDERS rule 2). The same list as the other apps in the series (Anders 2026-11-27, the-apps
/// PROVIDERS.md 918041c). Ids, endpoints and request shapes were read on the providers' own pages on 2026-11-27, not
/// from memory or from a sibling's code; each entry says where.
public struct Provider: Sendable, Equatable, Identifiable {
    public enum Kind: String, Sendable { case cloud, local }
    public enum Capability: String, Sendable, CaseIterable { case text, image }
    /// How a provider is asked for text (the request and answer shapes differ; one adapter per shape).
    public enum TextAdapter: String, Sendable {
        /// `POST {base}/chat/completions`, OpenAI's older shape that most providers copy.
        case chatCompletions
        /// `POST {base}/responses`, OpenAI's and xAI's current shape (tool calling on their newest models needs it).
        case responses
        /// `POST {base}/messages`, Anthropic's own API.
        case anthropicMessages
    }
    /// How a provider makes a picture (Generate Image).
    public enum ImageAdapter: String, Sendable { case openRouter, openAIImages, geminiGenerateContent, falSync, hedraJobs }

    public var id: String          // the Keychain account and API slug (PROVIDERS rule 1)
    public var name: String
    public var kind: Kind = .cloud
    public var serves: Set<Capability>
    public var textAdapter: TextAdapter?
    public var imageAdapter: ImageAdapter?
    public var baseURL: String
    /// Whether `GET {base}/models` needs the key (Berget's and Grunden's lists are public).
    public var modelsNeedKey = true
    /// Whether the provider takes a JSON-object answer format; without it the prompt asks for JSON and the answer is
    /// cut out of any fence around it (`JSONText.extract`).
    public var jsonMode = true
    public var keysURL: String
    public var termsURL: String
    /// True only after a real call from Drömmer has worked (PROVIDERS rule 3: otherwise the window says so).
    public var triedWithRealCall = false
    public var defaultTextModel: String?
    public var defaultImageModel: String?
    /// A model of this service that takes a picture with the question (Describe with AI follows the text service, and
    /// uses this model on it); nil when none is documented. Read on 2026-12-01: OpenAI's and xAI's image guides send
    /// `input_image` to gpt-6.2-astra and grok-4.7; Anthropic's vision page lists claude-sonnet-5-5; Google's
    /// OpenAI-compatible page: "Gemini models are natively multimodal"; Berget's and Grunden's public model lists mark
    /// zai-org/GLM-5.3-Flash and deepseek-v4.1-flash-1017 `vision`.
    public var visionModel: String?
    /// The localized short terms shown at the key field (rule 8): `terms.<id>` in the app's string catalog.
    public var termsKey: String { "terms.\(id)" }
    public var needsKey: Bool { kind == .cloud }

    // Tried with real calls on 2026-11-25 (Anders's yes; invented material): live analysis, translation, the editor
    // chat with tools, and one image (scripts/ai-probe.sh); the chat again in phase 4's acceptance test, 2026-11-27.
    public static let openRouter = Provider(
        id: "openrouter", name: "OpenRouter", serves: [.text, .image], textAdapter: .chatCompletions, imageAdapter: .openRouter,
        baseURL: "https://openrouter.ai/api/v1", keysURL: "https://openrouter.ai/settings/keys", termsURL: "https://openrouter.ai/terms",
        triedWithRealCall: true,
        // presenter-2's measured fast choice for live analysis (about 1 s, October 2026).
        defaultTextModel: "google/gemini-3.5-flash-lite", defaultImageModel: ImageAI.defaultModel, visionModel: "google/gemini-3.5-flash-lite")

    // developers.openai.com: "GPT-6 Astra and GPT-6.1 Sol require the Responses API for tool calling"; "If you're not
    // sure where to start, use GPT-6.2 Astra". Images: /v1/images/generations and /edits, base64 back; gpt-image-1 was
    // shut down on October 23, 2026, "Use gpt-image-2.5-sunburst or gpt-image-2.5-flare instead".
    public static let openAI = Provider(
        id: "openai", name: "OpenAI", serves: [.text, .image], textAdapter: .responses, imageAdapter: .openAIImages,
        baseURL: "https://api.openai.com/v1", keysURL: "https://platform.openai.com/api-keys", termsURL: "https://openai.com/policies/",
        defaultTextModel: "gpt-6.2-astra", defaultImageModel: "gpt-image-2.5-sunburst", visionModel: "gpt-6.2-astra")

    // platform.claude.com: Messages, `anthropic-version: 2026-10-21` (temperature, top_p and top_k removed: sending
    // one is a 400). "start with Claude Opus 5.5 for most workloads"; Sonnet 5.5 is the default here for speed and price.
    public static let anthropic = Provider(
        id: "anthropic", name: "Anthropic", serves: [.text], textAdapter: .anthropicMessages,
        baseURL: "https://api.anthropic.com/v1", jsonMode: false, keysURL: "https://platform.claude.com/settings/keys",
        termsURL: "https://www.anthropic.com/legal/commercial-terms", defaultTextModel: "claude-sonnet-5-5", visionModel: "claude-sonnet-5-5")

    // docs.x.ai: "The Responses API is the recommended way"; Chat Completions is "Deprecated". "For everything else,
    // including code, use Grok 4.7."
    public static let xAI = Provider(
        id: "xai", name: "xAI", serves: [.text], textAdapter: .responses,
        baseURL: "https://api.x.ai/v1", keysURL: "https://console.x.ai", termsURL: "https://x.ai/legal/terms-of-service-enterprise",
        defaultTextModel: "grok-4.7", visionModel: "grok-4.7")

    // aistudio.google.com/docs/openai: the OpenAI-compatible base (beta), Bearer key; response_format is shown only with
    // a schema, so JSON is asked for in the prompt. Images: the native generateContent with inline base64 (documented,
    // the docs call it "legacy" beside the newer Interactions API but supported; chosen because its REST fields are
    // documented in full, and the Interactions shape only in part). "Gemini 4 Hydrogen or 3.5 Flash-Lite" for new
    // projects: Flash-Lite here, for live analysis's speed.
    public static let google = Provider(
        id: "google", name: "Google Gemini", serves: [.text, .image], textAdapter: .chatCompletions, imageAdapter: .geminiGenerateContent,
        baseURL: "https://generativelanguage.googleapis.com/v1beta/openai", jsonMode: false,
        keysURL: "https://aistudio.google.com/apikey", termsURL: "https://ai.google.dev/gemini-api/terms",
        defaultTextModel: "gemini-3.5-flash-lite", defaultImageModel: "gemini-nano-banana-2.1", visionModel: "gemini-3.5-flash-lite")

    // docs.berget.ai and api.berget.ai/openapi.json: OpenAI-compatible, response_format json_object, tools, a public
    // model list with capabilities. Tried in Glimmer with a real call on 2026-11-16, not yet from Drömmer.
    public static let berget = Provider(
        id: "berget", name: "Berget AI", serves: [.text], textAdapter: .chatCompletions,
        baseURL: "https://api.berget.ai/v1", modelsNeedKey: false, keysURL: "https://console.berget.ai",
        termsURL: "https://berget.ai/terms", defaultTextModel: "zai-org/GLM-5.3-Flash", visionModel: "zai-org/GLM-5.3-Flash")

    // grunden.ai and api.grunden.ai/openapi.json: chat completions with tools; no response_format documented, so JSON is
    // asked for in the prompt; a public model list. reasoning_effort "omitted = max": low is sent for short answers.
    public static let grunden = Provider(
        id: "grunden", name: "Grunden", serves: [.text], textAdapter: .chatCompletions,
        baseURL: "https://api.grunden.ai/v1", modelsNeedKey: false, jsonMode: false, keysURL: "https://grunden.ai",
        termsURL: "https://grunden.ai/terms", defaultTextModel: "deepseek-v4.1-flash-1017", visionModel: "deepseek-v4.1-flash-1017")

    // fal.ai docs: `https://fal.run/{endpoint}` holds the connection ("no queue and no status polling"),
    // `Authorization: Key …`; `sync_mode` returns the picture as a data URI; input pictures as data URIs.
    // Anders 2026-11-27: "drömmer ska kunnna använda fal".
    public static let fal = Provider(
        id: "fal", name: "fal", serves: [.image], imageAdapter: .falSync,
        baseURL: "https://fal.run", keysURL: "https://fal.ai/dashboard/keys", termsURL: "https://fal.ai/terms",
        defaultImageModel: "google/nano-banana-2.1")

    // hedra.com/docs (v3): `Authorization: Key <key_id>:<secret>`; a picture is uploaded as bytes to /v3/files (its
    // answer's url is Hedra's own handle, valid an hour), the job is POST /v3/models/{model}, polled at
    // /v3/jobs/{id}/status, and its outputs[].url is a presigned download. Only gpt-image-2.5-sunburst's input fields
    // are documented in full, so it is the default. Anders 2026-11-28, after reading the API terms' clause against
    // integrating it: "hedra yes".
    public static let hedra = Provider(
        id: "hedra", name: "Hedra", serves: [.image], imageAdapter: .hedraJobs,
        baseURL: "https://api.hedra.com/v3", keysURL: "https://www.hedra.com/docs/pages/developer/v3/authentication",
        termsURL: "https://www.hedra.com/api-terms", defaultImageModel: "gpt-image-2.5-sunburst")

    // docs.ollama.com: OpenAI-compatible /v1 on this Mac (the key is ignored); JSON mode and tools, no tool_choice.
    // Offered only once a model has passed Drömmer's own evaluation (rule 6: ollama-eval, Swedish and tool calls), so
    // it isn't in `all` until then. 2026-11-28, Ollama 0.15.6 on this Mac: none passed. gemma3:1b and gemma3:4b
    // "do not support tools" and translated nothing; qwen3:8b made one of three tool calls right (the others carried
    // fields the schema refuses), left a translation in English and timed out on another.
    public static let ollama = Provider(
        id: "ollama", name: "Ollama", kind: .local, serves: [.text], textAdapter: .chatCompletions,
        baseURL: "http://127.0.0.1:11434/v1", modelsNeedKey: false, keysURL: "https://ollama.com", termsURL: "https://ollama.com",
        triedWithRealCall: false)

    /// What Settings and the agent API list.
    public static let all: [Provider] = [.openRouter, .openAI, .anthropic, .xAI, .google, .berget, .grunden, .fal, .hedra]
    public static func named(_ id: String) -> Provider? { (all + [.ollama]).first { $0.id == id } }
    public static var forText: [Provider] { all.filter { $0.serves.contains(.text) } }
    public static var forImages: [Provider] { all.filter { $0.serves.contains(.image) } }
    /// The text services Describe with AI can use (a model there takes a picture).
    public static var forDescribing: [Provider] { forText.filter { $0.visionModel != nil } }
}

/// The JSON object in a model's answer when the provider has no JSON mode: fences and words around it cut away.
public enum JSONText {
    public static func extract(_ text: String) -> String {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return text }
        return String(text[start...end])
    }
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
