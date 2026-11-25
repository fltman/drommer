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
        let selected = target ?? model.selection
        let location = selected.flatMap(talk.locate)
        switch id {
        case "slide.add": return .on
        case "present.start":
            if PresentationController.shared.isPresenting { return .off("reason.alreadyPresenting") }
            return DrommerSession.StepRef.steps(of: talk).isEmpty ? .off("reason.nothingToPresent") : .on
        case "slide.addSubslide", "slide.duplicate", "slide.delete":
            return location == nil ? .off("reason.selectSlide") : .on
        case "slide.skip":
            guard let s = selected, let c = talk.content(of: s) else { return .off("reason.selectSlide") }
            return Availability(enabled: true, checked: !c.enabled)
        case "slide.moveUp", "slide.moveDown":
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
            case "slide.add":
                let new = UUID()
                // After the selected main slide (or the one the selected subslide belongs to), else at the end.
                let placement: Placement = switch location {
                case .slide(let i), .subslide(let i, _): .after(talk.slides[i].id)
                case nil: .end
                }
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
                let new = UUID()
                try apply([.copySlide(id: model.selection!, newID: new, placement: nil)], actionName: L10n.t("op.slide_copy"), separate: false)
                model.selection = new
            case "slide.delete":
                let next = neighbour(of: model.selection!, in: talk)
                try apply([.removeSlide(id: model.selection!)], actionName: L10n.t("op.slide_remove"), separate: false)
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
                let s = model.selection!
                let skipped = !(talk.content(of: s)?.enabled ?? true)
                var p = SlidePatch()
                p.enabled = skipped
                try apply([.updateSlide(id: s, patch: p)], actionName: L10n.t(skipped ? "undo.include" : "undo.skip"), separate: false)
            default:
                break
            }
        } catch {
            // The register's checks above make this rare; when it happens, it is said where it happened (COMFORT 54).
            model.status = L10n.f("status.refused", error.message)
        }
    }

    /// The check before presenting, as a sheet on the talk's window.
    func showPreflight() {
        guard let window = windowControllers.first?.window else { return }
        let sheet = NSWindow(contentRect: .zero, styleMask: [.titled], backing: .buffered, defer: false)
        sheet.contentViewController = NSHostingController(rootView: PreflightView(document: self) { [weak window, weak sheet] in
            if let sheet { window?.endSheet(sheet) }
        })
        window.beginSheet(sheet)
    }

    /// The step to select after this one is deleted: the next sibling, else the one before, else its main slide.
    private func neighbour(of id: UUID, in talk: Talk) -> UUID? {
        switch talk.locate(id) {
        case .slide(let i):
            return i + 1 < talk.slides.count ? talk.slides[i + 1].id : (i > 0 ? talk.slides[i - 1].id : nil)
        case .subslide(let i, let j):
            let subs = talk.slides[i].subslides
            return j + 1 < subs.count ? subs[j + 1].id : (j > 0 ? subs[j - 1].id : talk.slides[i].id)
        case nil:
            return nil
        }
    }
}
