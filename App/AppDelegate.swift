import AppKit
import DrommerAgent
import DrommerCore
import DrommerSession
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var importWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.build(target: self)
        #if DEBUG
        // A test copy can see the light pair of Settings, sheets and alerts without touching the Mac's own setting:
        // -DrommerTestAppearance aqua (the dark windows stay dark), or darkAqua: everything dark, for the film's shots
        // (the presenter and the sheets follow the Mac, which a test never changes).
        switch UserDefaults.standard.string(forKey: "DrommerTestAppearance") {
        case "aqua": NSApp.appearance = NSAppearance(named: .aqua)
        case "darkAqua": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        // A performance run's frame-gap counter (scripts/e2e-perf.sh): -DrommerTestHitchMeter YES.
        if DrommerTestHitchMeter.wanted { DrommerTestHitchMeter.shared.start() }
        #endif
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        OutputDevice.shared.watch()   // the sound output's name for the check before presenting, read off the main thread
        Microphone.shared.watch()     // the inputs for the voice bar's microphone menu, read off the main thread (no permission)
        AgentServer.shared.start()
        RequirementStatus.shared.refresh()
        offerToContinue()
        // After a crash the Continue question comes first; the splash waits until it is answered, so Return and
        // VoiceOver start in the question, not behind it.
        if continueWindow == nil { AgentSplash.showAtLaunch() } else { splashAfterContinue = true }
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
    /// An ordinary window, not an app-modal alert: behind a modal one every menu item was off, Quit, Help and Agent
    /// Access too (2026-11-25; COMFORT). The journal is untouched until a button is pressed, so quitting meanwhile
    /// still offers it next time; starting another talk puts the question away (`dismissContinue`).
    private func offerToContinue() {
        switch PresentationController.shared.journal.read() {
        case .none:
            return
        case .unreadable(let message):
            ask(L10n.t("continue.unreadableTitle"), message, buttons: ["common.ok"], style: .warning, entry: nil)
        case .entry(let entry):
            let steps = StepRef.steps(of: entry.talk).count
            ask(L10n.f("continue.title", entry.documentName), L10n.f("continue.text", min(entry.state.step + 1, steps), steps),
                buttons: ["continue.continue", "continue.startOver"], style: .informational, entry: entry)
        }
    }

    private var continueWindow: NSWindow?
    private var splashAfterContinue = false
    private var continueEntry: JournalEntry?

    private func ask(_ title: String, _ text: String, buttons: [String], style: NSAlert.Style, entry: JournalEntry?) {
        continueEntry = entry
        let w = NSPanel(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        w.title = title                 // not drawn (the heading says it); what VoiceOver and the Window menu call it
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.contentView = hostingView(ContinueQuestion(title: title, text: text, warning: style == .warning,
                                                    buttons: buttons.map { L10n.t($0) }) { [weak self] i in
            self?.continueAnswered(i)
        }, .system)
        w.setContentSize(w.contentView!.fittingSize)
        w.center()
        w.makeKeyAndOrderFront(nil)
        continueWindow = w
    }

    private func continueAnswered(_ index: Int) {
        let entry = continueEntry
        dismissContinue()
        // The splash follows Start Over; after Continue a talk is on the stage again, and it stays out of the way.
        if splashAfterContinue { splashAfterContinue = false; if index != 0 { AgentSplash.showAtLaunch() } }
        let controller = PresentationController.shared
        guard let entry, !controller.isPresenting else { return }
        if index == 0 {
            controller.resume(entry)
        } else {
            try? controller.journal.clear()
        }
    }

    /// Puts the question away without touching the journal (another talk is starting; it writes its own).
    func dismissContinue() {
        continueWindow?.orderOut(nil)
        continueWindow = nil
        continueEntry = nil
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
        case "help.agentAccess": AgentSplash.show()
        case "help.agentGuide": AgentSplash.openGuide()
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
        }, .system)
        w.contentMinSize = NSSize(width: 440, height: 320)
        w.center()
        w.makeKeyAndOrderFront(nil)
        importWindow = w
    }

    #if DEBUG
    /// e2e-a11y: the import list as File › Import presenter-2 Talk… shows it, on an invented folder in presenter-2's
    /// format written to the app's own temporary folder (two talks, one with a subslide). The open panel is the
    /// system's, in another process, so a test never presses in it; nothing of presenter-2's is read.
    func debugShowImportList() -> [String: Any] {
        let root = FileManager.default.temporaryDirectory.appending(path: "a11y-invented-p2")
        let local = root.appending(path: ".local")
        let library: [String: Any] = ["version": 1, "assets": [:] as [String: String], "decks": [
            ["deck": ["id": "tea", "title": "Invented Tea Talk"],
             "steps": [["id": "deck-0", "title": "Tea"], ["id": "deck-0-sub-0", "title": "Leaves", "parentId": "deck-0"], ["id": "deck-1", "title": "Cups"]]],
            ["deck": ["id": "sky", "title": "Invented Sky Talk"], "steps": [["id": "deck-0", "title": "Sky"]]],
        ]]
        do {
            try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
            try JSONSerialization.data(withJSONObject: library).write(to: local.appending(path: "library.json"))
            let source = try Presenter2Import(root: root)
            showImportList(source)
            return ["talks": source.entries.map(\.title)]
        } catch {
            return ["error": String(describing: error)]
        }
    }
    #endif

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
        a.informativeText = L10n.count("import.reportText", warnings.count)
        let text = NSTextView(frame: NSRect(x: 0, y: 0, width: 460, height: 180))
        text.string = warnings.map { "• " + $0 }.joined(separator: "\n")
        text.isEditable = false
        let scroll = NSScrollView(frame: text.frame)
        scroll.documentView = text
        scroll.setAccessibilityLabel(L10n.t("import.reportListLabel"))
        scroll.hasVerticalScroller = true
        a.accessoryView = scroll
        a.addButton(withTitle: L10n.t("common.ok"))
        if let window { a.beginSheetModal(for: window) } else { a.runModal() }
    }

    @objc func showSettings(_ sender: Any?) { SettingsWindow.show() }
}

/// presenter-2's talks to choose from.
struct ImportView: View {
    let source: Presenter2Import
    let pick: (Presenter2Import.Entry) -> Void
    @State private var selection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("import.explain")).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
            List(source.entries, selection: $selection) { e in
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.title)
                    Text(L10n.f(e.edited ? "import.rowEdited" : "import.row", L10n.count("count.slides", e.slides), L10n.count("count.subslides", e.subslides))).font(.caption).foregroundStyle(Theme.secondary)
                }
                .accessibilityElement(children: .combine)
                .tag(e.id)
                .chosenRow(selection == e.id)
            }
            .overlay { if source.entries.isEmpty { Text(L10n.t("import.none")).foregroundStyle(Theme.secondary) } }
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

/// Continue the Talk or Start Over, in a window of its own (not app-modal). The first button is the default (Return);
/// there is no Esc, which would have to pick one of the two.
private struct ContinueQuestion: View {
    let title: String
    let text: String
    let warning: Bool
    let buttons: [String]
    let answer: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Label { Text(title).font(.headline) } icon: { if warning { Image(systemName: "exclamationmark.triangle.fill") } }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(warning ? L10n.f("continue.warningTitle", title) : title)
                        .accessibilityAddTraits(.isHeader)
                        .labelStyle(.titleAndIcon)
                    Text(text).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack {
                Spacer()
                ForEach(Array(buttons.enumerated()).reversed(), id: \.offset) { i, b in
                    if i == 0 {
                        Button(b) { answer(i) }.keyboardShortcut(.defaultAction)
                    } else {
                        Button(b) { answer(i) }
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}
