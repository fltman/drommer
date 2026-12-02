import AppKit
import DrommerAgent
import DrommerCore
import DrommerSession
import SwiftUI

/// The register's commands (DrommerAgent `Operations.commands`) as the window runs them: the menu bar, the slide
/// list's context menu and (later) ⌘K all ask here, so they share conditions, names and reasons (COMFORT 4, 6, 37).
@MainActor
extension TalkDocument {
    struct Availability {
        var enabled: Bool
        /// Why it is off, in the window's language (COMFORT 6).
        var reason: String?
        /// A checkmark in the menu (Skip Slide on a skipped slide).
        var checked = false
        static let on = Availability(enabled: true)
        static func off(_ key: String) -> Availability { Availability(enabled: false, reason: L10n.t(key)) }
    }

    /// Whether a command can run on `target` (the selection when nil).
    func availability(_ id: String, for target: UUID? = nil) -> Availability {
        let talk = model.talk
        let chosen: Set<UUID> = target.map { [$0] } ?? model.selected
        let one = chosen.count == 1 ? chosen.first : nil
        let location = one.flatMap(talk.locate)
        switch id {
        case "slide.add", "talk.settings", "file.share", "view.inspector", "view.overview": return .on
        case "present.start":
            if PresentationController.shared.isPresenting { return .off("reason.alreadyPresenting") }
            return StepRef.steps(of: talk).isEmpty ? .off("reason.nothingToPresent") : .on
        case "slide.delete", "slide.duplicate":
            return chosen.isEmpty ? .off("reason.selectSlide") : .on
        case "slide.addSubslide", "slide.saveToLibrary":
            if chosen.count > 1 { return .off("reason.oneSlide") }
            return location == nil ? .off("reason.selectSlide") : .on
        case "media.editInGlimmer", "media.editInFlimmer":
            guard let one, location != nil else { return .off(chosen.count > 1 ? "reason.oneSlide" : "reason.selectSlide") }
            // A slide is chosen: one without a picture or film is told what it lacks, not to select a slide (seen in
            // the accessibility pass, 2026-12-01, where the palette read "Select a slide first." on a chosen slide).
            let media = talk.content(of: one)?.media
            let image: Bool = if case .image = media { true } else { false }
            let film: Bool = if case .video = media { true } else { false }
            return (id == "media.editInGlimmer" ? image : film) ? .on : .off(id == "media.editInGlimmer" ? "reason.needImage" : "reason.needFilm")
        case "slide.skip":
            guard !chosen.isEmpty else { return .off("reason.selectSlide") }
            return Availability(enabled: true, checked: chosen.allSatisfy { talk.content(of: $0)?.enabled == false })
        case "slide.moveUp", "slide.moveDown":
            if chosen.count > 1 { return .off("reason.oneSlide") }
            guard let location else { return .off("reason.selectSlide") }
            let up = id == "slide.moveUp"
            switch location {
            case .slide(let i): return up ? (i == 0 ? .off("reason.first") : .on) : (i == talk.slides.count - 1 ? .off("reason.last") : .on)
            case .subslide(let i, let j): return up ? (j == 0 ? .off("reason.first") : .on) : (j == talk.slides[i].subslides.count - 1 ? .off("reason.last") : .on)
            }
        default:
            return .off("reason.unknown")
        }
    }

    func perform(_ id: String) {
        guard availability(id).enabled else { NSSound.beep(); return }
        let talk = model.talk
        let location = model.selection.flatMap(talk.locate)
        do throws(EditError) {
            switch id {
            case "present.start":
                showPreflight()
            case "talk.settings":
                showTalkSettings()
            case "view.overview":
                showSheet { close in SlideOverview(document: self, model: self.model, close: close) }
            case "file.share":
                showShare()
            case "media.editInGlimmer", "media.editInFlimmer":
                if let one = model.selection { LinkedEdits.shared.edit(self, slide: one, in: id == "media.editInGlimmer" ? "glimmer" : "flimmer") }
            case "view.inspector":
                NotificationCenter.default.post(name: .toggleInspector, object: windowControllers.first?.window)
            case "slide.add":
                let new = UUID()
                // After the selected main slide (or the one the selected subslide belongs to), else at the end.
                let anchor = model.selected.compactMap(talk.locate).map { l -> Int in
                    switch l { case .slide(let i), .subslide(let i, _): i }
                }.max()
                let placement: Placement = anchor.map { .after(talk.slides[$0].id) } ?? .end
                try apply([.addSlide(id: new, parent: nil, placement: placement, patch: SlidePatch())], actionName: L10n.t("op.slide_add"), separate: false)
                model.selection = new
            case "slide.addSubslide":
                let new = UUID()
                let (parent, placement): (UUID, Placement) = switch location! {
                case .slide(let i): (talk.slides[i].id, .end)
                case .subslide(let i, let j): (talk.slides[i].id, .after(talk.slides[i].subslides[j].id))
                }
                try apply([.addSlide(id: new, parent: parent, placement: placement, patch: SlidePatch())], actionName: L10n.t("undo.addSubslide"), separate: false)
                model.selection = new
            case "slide.duplicate":
                // Several selected: one step, each copy right after its original (COMFORT 32).
                let ids = ordered(model.selected, in: talk)
                let copies = ids.map { _ in UUID() }
                try apply(zip(ids, copies).map { .copySlide(id: $0, newID: $1, placement: nil) }, actionName: L10n.t("op.slide_copy"), separate: false)
                model.selected = Set(copies)
            case "slide.delete":
                let ids = ordered(model.selected, in: talk)
                let next = ids.last.flatMap { neighbour(of: $0, in: talk, avoiding: Set(ids)) }
                // A main slide's subslides go with it; removing them as well would find them gone.
                let mains = Set(ids.filter { if case .slide = talk.locate($0) { true } else { false } })
                let removals = ids.filter { id in
                    if case .subslide(let i, _) = talk.locate(id) { return !mains.contains(talk.slides[i].id) }
                    return true
                }
                try apply(removals.map { .removeSlide(id: $0) }, actionName: L10n.t("op.slide_remove"), separate: false)
                model.selection = next
            case "slide.moveUp", "slide.moveDown":
                let up = id == "slide.moveUp"
                let s = model.selection!
                let (siblings, parent): ([UUID], UUID?) = switch location! {
                case .slide: (talk.slides.map(\.id), nil)
                case .subslide(let i, _): (talk.slides[i].subslides.map(\.id), talk.slides[i].id)
                }
                let k = siblings.firstIndex(of: s)!
                let placement: Placement = up ? .before(siblings[k - 1]) : .after(siblings[k + 1])
                try apply([.moveSlide(id: s, parent: parent, placement: placement)], actionName: L10n.t("op.slide_move"), separate: false)
            case "slide.skip":
                let ids = ordered(model.selected, in: talk)
                let skipNow = !ids.allSatisfy { talk.content(of: $0)?.enabled == false }
                var p = SlidePatch()
                p.enabled = !skipNow
                try apply(ids.map { .updateSlide(id: $0, patch: p) }, actionName: L10n.t(skipNow ? "undo.skip" : "undo.include"), separate: false)
            case "slide.saveToLibrary":
                let entry = try Library.entry(from: talk, slide: model.selection!)
                try LibraryController.shared.save(entry, from: self)
                model.receipt(L10n.f("status.savedToLibrary", entry.title.isEmpty ? L10n.t("studio.untitledSlide") : entry.title),
                              action: .init(title: L10n.t("status.showLibrary")) { LibraryWindow.show() })
            default:
                break
            }
        } catch {
            // The register's checks above make this rare; when it happens, it is said where it happened (COMFORT 54).
            model.status = L10n.f("status.refused", error.message)
        }
    }

    /// Ids in the order they stand in the talk.
    func ordered(_ ids: Set<UUID>, in talk: Talk) -> [UUID] {
        talk.slides.flatMap { [$0.id] + $0.subslides.map(\.id) }.filter(ids.contains)
    }

    /// The step to select after these are deleted: the next one left, else the one before.
    private func neighbour(of id: UUID, in talk: Talk, avoiding gone: Set<UUID>) -> UUID? {
        let flat = talk.slides.flatMap { s in [(s.id, Optional<UUID>.none)] + s.subslides.map { ($0.id, Optional(s.id)) } }
        guard let k = flat.firstIndex(where: { $0.0 == id }) else { return nil }
        let removedParents = Set(flat.filter { gone.contains($0.0) && $0.1 == nil }.map(\.0))
        func alive(_ e: (UUID, UUID?)) -> Bool { !gone.contains(e.0) && !(e.1.map(removedParents.contains) ?? false) }
        return flat[(k + 1)...].first(where: alive)?.0 ?? flat[..<k].last(where: alive)?.0
    }

    // MARK: Sheets

    /// The check before presenting, as a sheet on the talk's window.
    func showPreflight() {
        PresentationController.shared.preflightAsked()
        showSheet { close in PreflightView(document: self, close: close) }
    }

    func showTalkSettings() {
        showSheet { close in TalkSettingsView(document: self, model: self.model, close: close) }
    }

    func showShare() {
        showSheet { close in ShareView(document: self, close: close) }
    }

    func showSheet<V: View>(_ make: (@escaping () -> Void) -> V) {
        guard let window = windowControllers.first?.window, window.attachedSheet == nil else { return }
        let sheet = SheetWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        sheet.followsSystemAppearance()   // sheets follow the system (THEME.md), even on the dark talk window
        let close = { [weak window, weak sheet] in
            if let sheet { window?.endSheet(sheet) }
        }
        sheet.onEscape = close
        sheet.contentViewController = hostingController(make(close), .system)
        window.beginSheet(sheet)
    }
}

/// A talk's sheet, which Escape puts away like its Cancel, Close or Done (COMFORT 42) when nothing in it takes the key
/// first: a Cancel button's own shortcut, or a field with an edit to undo. Found by the keyboard pass (2026-12-01):
/// with Full Keyboard Access off the focus can only be in a field, and the field kept every Escape, so Talk Settings
/// never closed with it.
final class SheetWindow: NSWindow {
    var onEscape: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    /// From a field that has nothing of its own to undo: Escape goes on to the sheet it is in, if it is in one.
    static func escape() {
        (NSApp.keyWindow as? SheetWindow)?.cancelOperation(nil)
    }
}
