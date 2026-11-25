// swift-tools-version: 6.2
import PackageDescription

// Everything in Drömmer that can be tested without a window. The app (App/) is AppKit + SwiftUI on top.
// Targets come with the phase that fills them (docs/PLAN.md §2.1): Remote later.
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
        .executable(name: "speech-bench", targets: ["SpeechBench"]),
        .executable(name: "ai-probe", targets: ["AIProbe"]),
    ],
    targets: [
        // The talk model, its edits (pure value changes; undo is the previous value) and the .drommer package.
        .target(name: "DrommerCore"),
        // The live session: a pure reducer over the frozen talk, its projections and the crash journal.
        .target(name: "DrommerSession", dependencies: ["DrommerCore"]),
        // The local agent API: parsing, security rules, the operation register, the router and the guide.
        .target(name: "DrommerAgent", dependencies: ["DrommerCore", "DrommerSession"]),
        // What the audience sees: the stage scene, its media, backgrounds and transitions (SwiftUI, AVFoundation, WebKit).
        .target(name: "DrommerStage", dependencies: ["DrommerCore", "DrommerSession"],
                linkerSettings: [.linkedFramework("AVFoundation"), .linkedFramework("WebKit"), .linkedFramework("CoreImage")]),
        // Speech: turns of live audio, the engines behind one interface (Apple on the Mac, Jämmer via the sibling route).
        .target(name: "DrommerVoice", dependencies: ["DrommerCore"], linkerSettings: [.linkedFramework("Speech"), .linkedFramework("AVFoundation")]),
        .testTarget(name: "DrommerVoiceTests", dependencies: ["DrommerVoice"]),
        // Measures the speech engines on a recording (WER and time to text per turn); scripts/speech-bench.sh runs it.
        .executableTarget(name: "SpeechBench", dependencies: ["DrommerVoice"]),
        // Real calls to the AI provider with invented material, only on Anders's yes (scripts/ai-probe.sh).
        .executableTarget(name: "AIProbe", dependencies: ["DrommerAI", "DrommerAgent", "DrommerCore", "DrommerSession"]),
        // The live analysis: insights with presenter-2's filters, private support, navigation intent, library requests.
        .target(name: "DrommerAI", dependencies: ["DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerAITests", dependencies: ["DrommerAI", "DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerStageTests", dependencies: ["DrommerStage", "DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerCoreTests", dependencies: ["DrommerCore"]),
        .testTarget(name: "DrommerSessionTests", dependencies: ["DrommerSession", "DrommerCore"]),
        .testTarget(name: "DrommerAgentTests", dependencies: ["DrommerAgent", "DrommerCore", "DrommerSession"]),
    ]
)
