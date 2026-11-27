// swift-tools-version: 6.2
import PackageDescription

// Everything in Drömmer that can be tested without a window. The app (App/) is AppKit + SwiftUI on top.
// Every target of docs/PLAN.md §2.1 is here.
let package = Package(
    name: "DrommerKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "DrommerCore", targets: ["DrommerCore"]),
        .library(name: "DrommerSession", targets: ["DrommerSession"]),
        .library(name: "DrommerAgent", targets: ["DrommerAgent"]),
        .library(name: "DrommerStage", targets: ["DrommerStage"]),
        .library(name: "DrommerVoice", targets: ["DrommerVoice"]),
        .library(name: "DrommerAI", targets: ["DrommerAI"]),
        .library(name: "DrommerRemote", targets: ["DrommerRemote"]),
        .executable(name: "speech-bench", targets: ["SpeechBench"]),
        .executable(name: "ai-probe", targets: ["AIProbe"]),
        .executable(name: "ollama-eval", targets: ["OllamaEval"]),
        .executable(name: "relay-probe", targets: ["RelayProbe"]),
    ],
    targets: [
        // The talk model, its edits (pure value changes; undo is the previous value) and the .drommer package.
        .target(name: "DrommerCore"),
        // The live session: a pure reducer over the frozen talk, its projections and the crash journal.
        .target(name: "DrommerSession", dependencies: ["DrommerCore"]),
        // The local agent API: parsing, security rules, the operation register, the router and the guide.
        // The relay's setup guide is served at GET /drommer/relay-setup: a copy of relay/README.md (scripts/check-relay.py).
        .target(name: "DrommerAgent", dependencies: ["DrommerCore", "DrommerSession", "DrommerAI"], resources: [.copy("Resources/relay-setup.md")]),
        // What the audience sees: the stage scene, its media, backgrounds and transitions (SwiftUI, AVFoundation, WebKit).
        .target(name: "DrommerStage", dependencies: ["DrommerCore", "DrommerSession"],
                linkerSettings: [.linkedFramework("AVFoundation"), .linkedFramework("WebKit"), .linkedFramework("CoreImage")]),
        // Speech: turns of live audio, the engines behind one interface (Apple on the Mac, Jämmer via the sibling route).
        .target(name: "DrommerVoice", dependencies: ["DrommerCore"], linkerSettings: [.linkedFramework("Speech"), .linkedFramework("AVFoundation")]),
        .testTarget(name: "DrommerVoiceTests", dependencies: ["DrommerVoice"]),
        // Measures the speech engines on a recording (WER and time to text per turn); scripts/speech-bench.sh runs it.
        .executableTarget(name: "SpeechBench", dependencies: ["DrommerVoice", "DrommerCore"]),
        // Real calls to the AI provider with invented material, only on Anders's yes (scripts/ai-probe.sh).
        .executableTarget(name: "AIProbe", dependencies: ["DrommerAI", "DrommerAgent", "DrommerCore", "DrommerSession"]),
        // Drömmer's own evaluation of local models in Ollama (Swedish and tool calls), run by hand under the model lock.
        .executableTarget(name: "OllamaEval", dependencies: ["DrommerAI", "DrommerAgent", "DrommerCore"]),
        // The live analysis: insights with presenter-2's filters, private support, navigation intent, library requests.
        .target(name: "DrommerAI", dependencies: ["DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerAITests", dependencies: ["DrommerAI", "DrommerCore", "DrommerSession"]),
        // The phone and the audience: presenter-2's relay protocol (host side), the phone's snapshot, polls, SMS.
        .target(name: "DrommerRemote", dependencies: ["DrommerCore", "DrommerSession"]),
        // Drömmer as relay host against presenter-2's relay run on this Mac (scripts/relay-check.sh).
        .executableTarget(name: "RelayProbe", dependencies: ["DrommerRemote", "DrommerSession", "DrommerCore"]),
        .testTarget(name: "DrommerRemoteTests", dependencies: ["DrommerRemote", "DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerStageTests", dependencies: ["DrommerStage", "DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerCoreTests", dependencies: ["DrommerCore"]),
        .testTarget(name: "DrommerSessionTests", dependencies: ["DrommerSession", "DrommerCore"]),
        .testTarget(name: "DrommerAgentTests", dependencies: ["DrommerAgent", "DrommerCore", "DrommerSession", "DrommerAI"]),
    ]
)
