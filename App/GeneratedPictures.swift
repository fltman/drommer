import AppKit
import DrommerCore
import SwiftUI

/// The talk's generated pictures (COMFORT 59): every picture made with Generate Image stays in the talk, used or not,
/// so paid work is never lost to undo. Here the person sees them, puts one on the slide, and removes the unused ones,
/// after a question that says how many and that they were paid for. An agent never removes them.
@MainActor
extension TalkDocument {
    func showGenerated(for slide: UUID) {
        showSheet { close in GeneratedPicturesView(document: self, slide: slide, close: close) }
    }

    /// Remove Unused…: asks first (Cancel is the default; Return never removes), then one undo step.
    func removeUnusedGenerated(in window: NSWindow?) {
        let unused = model.talk.unusedPaidAssets
        guard !unused.isEmpty else { NSSound.beep(); return }
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = L10n.f("generated.removeTitle", unused.count)
        a.informativeText = L10n.t("generated.removeText")
        let cancel = a.addButton(withTitle: L10n.t("common.cancel"))
        cancel.keyEquivalent = "\r"
        let remove = a.addButton(withTitle: L10n.t("generated.removeButton"))
        remove.keyEquivalent = ""
        remove.hasDestructiveAction = true
        let ids = unused.map(\.id)
        let go: (NSApplication.ModalResponse) -> Void = { [weak self] response in
            guard let self, response == .alertSecondButtonReturn else { return }
            self.forgetPaid(ids)
            do throws(EditError) {
                try self.apply([.removeUnusedAssets(ids)], actionName: L10n.t("undo.removeGenerated"), separate: false)
                self.model.receipt(L10n.f("generated.removed", ids.count))
            } catch {
                self.model.status = L10n.f("status.refused", error.message)
            }
        }
        if let window { a.beginSheetModal(for: window, completionHandler: go) } else { go(a.runModal()) }
    }
}

struct GeneratedPicturesView: View {
    let document: TalkDocument
    let slide: UUID
    let close: () -> Void

    var body: some View {
        let talk = document.model.talk
        let used = talk.usedAssetIDs
        let generated = talk.assets.filter { $0.paid == true }
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.t("generated.title")).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Text(L10n.t("generated.explain")).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(generated) { asset in
                        VStack(spacing: 6) {
                            if let data = document.imageData(for: asset.id), let image = NSImage(data: data) {
                                Image(nsImage: image).resizable().aspectRatio(16 / 9, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .accessibilityLabel(asset.aiDescription ?? asset.name)
                            }
                            Text(L10n.t(used.contains(asset.id) ? "generated.used" : "generated.unused")).font(.caption).foregroundStyle(.secondary)
                            Button(L10n.t("generated.use")) {
                                document.update(slide, "undo.media") { $0.media = .some(.image(asset: asset.id)) }
                            }
                            .controlSize(.small)
                            .accessibilityLabel(L10n.f("generated.useNamed", asset.aiDescription ?? asset.name))
                        }
                    }
                }
            }
            .frame(minHeight: 180, maxHeight: 360)
            HStack {
                Button(L10n.t("generated.removeUnused")) { document.removeUnusedGenerated(in: document.windowControllers.first?.window?.attachedSheet) }
                    .disabled(talk.unusedPaidAssets.isEmpty)
                Spacer()
                Button(L10n.t("common.done")) { close() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 560)
    }
}
