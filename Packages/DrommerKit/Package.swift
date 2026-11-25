// swift-tools-version: 6.2
import PackageDescription

// Everything in Drömmer that can be tested without a window. The app (App/) is AppKit + SwiftUI on top.
// Targets come with the phase that fills them (docs/PLAN.md §2.1): Voice, Remote and AI later.
let package = Package(
    name: "DrommerKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "DrommerCore", targets: ["DrommerCore"]),
        .library(name: "DrommerSession", targets: ["DrommerSession"]),
        .library(name: "DrommerAgent", targets: ["DrommerAgent"]),
        .library(name: "DrommerStage", targets: ["DrommerStage"]),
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
        .testTarget(name: "DrommerStageTests", dependencies: ["DrommerStage", "DrommerCore", "DrommerSession"]),
        .testTarget(name: "DrommerCoreTests", dependencies: ["DrommerCore"]),
        .testTarget(name: "DrommerSessionTests", dependencies: ["DrommerSession", "DrommerCore"]),
        .testTarget(name: "DrommerAgentTests", dependencies: ["DrommerAgent", "DrommerCore", "DrommerSession"]),
    ]
)
