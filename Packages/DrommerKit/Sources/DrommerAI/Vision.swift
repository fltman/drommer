import Foundation

/// Describe with AI on the chosen text service (Glimmer's check of the siblings, 2026-12-01: it always went to
/// OpenRouter). The picture goes with the question in each adapter's documented form, read on 2026-12-01:
/// chat completions an `image_url` part with a data URL (OpenAI's shape, Google's compatible page, OpenRouter, Berget,
/// Grunden), Responses an `input_image` part with a data URL (OpenAI's and xAI's image guides), Anthropic an `image`
/// block with base64 `source` and its `media_type`. The picture is sent as a JPEG of at most 1568 pixels on its longest
/// side, under every service's limit (Anthropic's 8000 px and 10 MB the smallest).
public extension Provider {
    /// What the picture shows, for the speaker's private notes and the chat (never the stage), in two or three
    /// sentences in `language`, from `visionModel`. A service without one is refused before anything is sent.
    func describe(_ image: Data, language: String, key: String, send: @escaping Send) async throws(AIError) -> String {
        guard let model = visionModel, let adapter = textAdapter else { throw AIError(.unsupported, "\(name) can't describe pictures.") }
        guard !needsKey || !key.isEmpty else { throw AIError(.noKey, "Add a \(name) key in Settings.") }
        let ask = "Describe what this image shows in two or three plain sentences in \(LiveAnalysis.languageName(language)), for a speaker's private notes. Only what is visible; no guesses about who people are."
        let jpeg = ImageData.smallJPEG(image, maxPixels: 1568)
        let mime = ImageData.mime(jpeg)
        let dataURL = "data:\(mime);base64,\(jpeg.base64EncodedString())"
        let text: String
        switch adapter {
        case .chatCompletions:
            var headers = Wire.bearer(key)
            if id == Provider.openRouter.id { headers["X-Title"] = "Drömmer" }   // only the app's name (Glimmer PLAN §2.10)
            let body: [String: Any] = ["model": model, "max_tokens": 300, "messages": [["role": "user", "content": [
                ["type": "text", "text": ask], ["type": "image_url", "image_url": ["url": dataURL]]]]]]
            let obj = try await Wire.post(URL(string: baseURL + "/chat/completions")!, headers: headers, body: body, timeout: 120, provider: name, send: send)
            text = ChatCompletionsModel.message(obj)?["content"] as? String ?? ""
        case .responses:
            let body: [String: Any] = ["model": model, "store": false, "max_output_tokens": 300, "input": [["role": "user", "content": [
                ["type": "input_text", "text": ask], ["type": "input_image", "image_url": dataURL]]]]]
            let obj = try await Wire.post(URL(string: baseURL + "/responses")!, headers: Wire.bearer(key), body: body, timeout: 120, provider: name, send: send)
            text = ResponsesModel.text(obj)
        case .anthropicMessages:
            let body: [String: Any] = ["model": model, "max_tokens": 300, "messages": [["role": "user", "content": [
                ["type": "image", "source": ["type": "base64", "media_type": mime, "data": jpeg.base64EncodedString()]],
                ["type": "text", "text": ask]]]]]
            let headers = ["Authorization": "Bearer \(key)", "anthropic-version": AnthropicModel.version]
            let obj = try await Wire.post(URL(string: baseURL + "/messages")!, headers: headers, body: body, timeout: 120, provider: name, send: send)
            text = AnthropicModel.text(obj)
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIError(.unreadable, "\(name)'s answer was empty.") }
        return trimmed
    }
}
