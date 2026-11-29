#if DEBUG
import DrommerAI
import Foundation

/// Debug only (`-DrommerTestChatStub YES`): the editor chat on a scripted model, so a GUI round can try what the chat's
/// changes do in the window (COMFORT 56: the added slide selected and shown) without a key or a paid call. Nothing
/// leaves the Mac, and no notice is asked. Compiled out of Release (scripts/check-debug-only.py, check-release-binary.sh).
/// It answers every message the same way: one slide added at the end of the talk, then its closing words.
final class DrommerTestChat: ToolModel, @unchecked Sendable {
    static var on: Bool { UserDefaults.standard.bool(forKey: "DrommerTestChatStub") }
    let name = "test-stub"

    func complete(messages: [[String: Any]], tools: [[String: Any]]) async throws(AIError) -> ChatReply {
        try? await Task.sleep(for: .milliseconds(600))   // a moment, as a real answer takes: a click meanwhile can be tried
        if messages.last?["role"] as? String == "tool" {
            let words = "Added a slide at the end with one example (test stub)."
            return ChatReply(text: words, toolCalls: [], message: ["role": "assistant", "content": words])
        }
        let args: [String: Any] = ["fields": ["title": "Example from customer support",
                                              "accent": "One ticket sorted by an agent, checked by a person"]]
        let call = ToolCall(id: "stub-\(UUID().uuidString.prefix(8))", name: "slide_add",
                            arguments: String(decoding: (try? JSONSerialization.data(withJSONObject: args)) ?? Data(), as: UTF8.self))
        return ChatReply(text: "", toolCalls: [call], message: [
            "role": "assistant", "content": "",
            "tool_calls": [["id": call.id, "type": "function", "function": ["name": call.name, "arguments": call.arguments]]],
        ])
    }
}
#endif
