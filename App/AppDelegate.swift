import AppKit
import DrommerAgent
import DrommerCore
import DrommerSession
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var agentsWindow: NSWindow?
    private var importWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build(target: self)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        AgentServer.shared.start()
        RequirementStatus.shared.refresh()
        offerToContinue()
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Quitting mid-talk keeps the journal, so the next start offers Continue the Talk (IMPROVEMENTS §1 acceptance:
        // stop and start the app mid-talk, get the same picture back). Only Stop Presenting ends a talk.
        PresentationController.shared.quitting = true
        return .terminateNow
    }

    // MARK: Continue the Talk

    /// After a crash or a forced quit mid-talk: Continue the Talk on the same step, or Start Over (IMPROVEMENTS §1).
    private func offerToContinue() {
        let controller = PresentationController.shared
        switch controller.journal.read() {
        case .none:
            return
        case .unreadable(let message):
            let a = NSAlert()
            a.alertStyle = .warning
            a.messageText = L10n.t("continue.unreadableTitle")
            a.informativeText = message
            a.addButton(withTitle: L10n.t("common.ok"))
            a.runModal()
        case .entry(let entry):
            let steps = StepRef.steps(of: entry.talk).count
            let a = NSAlert()
            a.messageText = L10n.f("continue.title", entry.documentName)
            a.informativeText = L10n.f("continue.text", min(entry.state.step + 1, steps), steps)
            a.addButton(withTitle: L10n.t("continue.continue"))
            a.addButton(withTitle: L10n.t("continue.startOver"))
            if a.runModal() == .alertFirstButtonReturn {
                controller.resume(entry)
            } else {
                controller.stop()
                try? controller.journal.clear()
            }
        }
    }

    // MARK: App commands from the register

    @objc func performAppCommand(_ sender: NSMenuItem) {
        switch sender.representedObject as? String {
        case "present.stop": PresentationController.shared.stop()
        case "present.phone": PresentationController.shared.showPhone()
        case "present.next": PresentationController.shared.tap(.next)
        case "present.prev": PresentationController.shared.tap(.prev)
        case "present.hold": PresentationController.shared.tap(.hold)
        case "present.blackout": PresentationController.shared.tap(.blackout)
        case "present.timer": PresentationController.shared.tap(.timer)
        case "present.film": PresentationController.shared.tap(.video)
        case "present.listen": VoiceController.shared.toggleListening()
        case "file.importPresenter2": importPresenter2()
        case "library.show": LibraryWindow.show()
        case "app.palette": CommandPalette.show()
        default: NSSound.beep()
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        guard item.action == #selector(performAppCommand(_:)) else { return true }
        switch item.representedObject as? String {
        case "present.stop", "present.phone", "present.next", "present.prev", "present.hold", "present.blackout", "present.timer", "present.film", "present.listen":
            let on = PresentationController.shared.isPresenting
            item.toolTip = on ? nil : L10n.t("reason.notPresenting")
            return on
        default:
            return true
        }
    }

    // MARK: Import from presenter-2

    /// Only when the user asks (PLAN §2.11): pick presenter-2's folder, pick a talk; its media is copied into the new talk.
    func importPresenter2() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = L10n.t("import.choose")
        panel.prompt = L10n.t("import.choosePrompt")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let source = try Presenter2Import(root: url)
            showImportList(source)
        } catch {
            let a = NSAlert()
            a.alertStyle = .warning
            a.messageText = L10n.t("import.failedTitle")
            a.informativeText = error.message
            a.addButton(withTitle: L10n.t("common.ok"))
            a.runModal()
        }
    }

    private func showImportList(_ source: Presenter2Import) {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 460), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        w.title = L10n.t("import.windowTitle")
        w.isReleasedWhenClosed = false
        w.host(ImportView(source: source) { [weak self, weak w] entry in
            w?.close()
            self?.importTalk(entry, from: source)
        })
        w.contentMinSize = NSSize(width: 440, height: 320)
        w.center()
        w.makeKeyAndOrderFront(nil)
        importWindow = w
    }

    private func importTalk(_ entry: Presenter2Import.Entry, from source: Presenter2Import) {
        Task {
            // Films are read mapped, off the main thread.
            let result = await Task.detached { () -> Result<Presenter2Import.Result, Presenter2Import.ImportError> in
                do throws(Presenter2Import.ImportError) { return .success(try source.convert(entry.id)) } catch { return .failure(error) }
            }.value
            switch result {
            case .failure(let error):
                let a = NSAlert()
                a.alertStyle = .warning
                a.messageText = L10n.t("import.failedTitle")
                a.informativeText = error.message
                a.addButton(withTitle: L10n.t("common.ok"))
                a.runModal()
            case .success(let r):
                let doc = TalkDocument()
                doc.load(r.talk, media: r.media)
                doc.requestedName = entry.title
                NSDocumentController.shared.addDocument(doc)
                doc.makeWindowControllers()
                doc.showWindows()
                if !r.warnings.isEmpty { Self.report(r.warnings, title: entry.title, on: doc.windowControllers.first?.window) }
            }
        }
    }

    /// What was left out, said once after the import, with every line readable and copyable.
    static func report(_ warnings: [String], title: String, on window: NSWindow?) {
        let a = NSAlert()
        a.messageText = L10n.f("import.reportTitle", title)
        a.informativeText = L10n.f("import.reportText", warnings.count)
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 460, height: 180))
        text.string = warnings.map { "• " + $0 }.joined(separator: "\n")
        text.isEditable = false
        let scroll = NSScrollView(frame: text.frame)
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        a.accessoryView = scroll
        a.addButton(withTitle: L10n.t("common.ok"))
        if let window { a.beginSheetModal(for: window) } else { a.runModal() }
    }

    @objc func showSettings(_ sender: Any?) { SettingsWindow.show() }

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

/// presenter-2's talks to choose from.
struct ImportView: View {
    let source: Presenter2Import
    let pick: (Presenter2Import.Entry) -> Void
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("import.explain")).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            List(source.entries, selection: $selection) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.title)
                    Text(L10n.f(e.edited ? "import.rowEdited" : "import.row", e.slides, e.subslides)).font(.caption).foregroundStyle(.secondary)
                }
                .tag(e.id)
            }
            .overlay { if source.entries.isEmpty { Text(L10n.t("import.none")).foregroundStyle(.secondary) } }
            HStack {
                Spacer()
                Button(L10n.t("import.import")) {
                    if let id = selection, let e = source.entries.first(where: { $0.id == id }) { pick(e) }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
        }
        .padding(20)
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
