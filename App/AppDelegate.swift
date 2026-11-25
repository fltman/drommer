import AppKit
import DrommerAgent
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var agentsWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build(target: self)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentServer.shared.start()
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { true }

    /// The empty talk at launch is marked, so an agent's first new talk can take its place (SIBLINGS §3).
    func applicationOpenUntitledFile(_ sender: NSApplication) -> Bool {
        let doc = TalkDocument()
        doc.openedAtLaunch = true
        NSDocumentController.shared.addDocument(doc)
        doc.makeWindowControllers()
        doc.showWindows()
        return true
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    // MARK: Help › Agents…

    @objc func showAgents(_ sender: Any?) {
        if agentsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 220), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = L10n.t("agents.title")
            w.isReleasedWhenClosed = false
            w.contentViewController = NSHostingController(rootView: AgentsView())
            w.center()
            agentsWindow = w
        }
        agentsWindow?.makeKeyAndOrderFront(sender)
    }
}

/// Where agents reach Drömmer, and the line to give them (with a Copy button, COMFORT 73).
struct AgentsView: View {
    @State private var server = AgentServer.shared
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let port = server.port, let prompt = server.agentPrompt {
                Text(L10n.f("agents.running", "http://127.0.0.1:\(port)"))
                Text(L10n.t("agents.prompt")).foregroundStyle(.secondary)
                Text(prompt).font(.body.monospaced()).textSelection(.enabled)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(.quaternary))
                HStack {
                    Spacer()
                    if copied { Label(L10n.t("agents.copied"), systemImage: "checkmark.circle").foregroundStyle(.secondary) }
                    Button(L10n.t("agents.copy")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(prompt, forType: .string)
                        copied = true
                        Task { try? await Task.sleep(for: .seconds(2)); copied = false }
                    }
                }
            } else if server.failed {
                Label(L10n.t("agents.failed"), systemImage: "xmark.square.fill")
            } else {
                HStack { ProgressView().controlSize(.small); Text(L10n.t("agents.starting")) }
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
