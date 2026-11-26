import AVFoundation
import DrommerCore
import DrommerVoice
import SwiftUI

/// Captions for a film slide (PLAN §2.4): which track the stage shows, and Transcribe with Jämmer (once per film, on
/// this Mac, through Jämmer's whole-file route; the sound goes in the request, never as a path).
@MainActor
@Observable
final class FilmCaptions {
    static let shared = FilmCaptions()
    private(set) var working: String?
    private(set) var progress: Double = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    func transcribe(_ document: TalkDocument, slide: UUID, asset: String) {
        guard working == nil, let file = document.model.talk.asset(asset)?.file, let data = document.mediaData(file: file) else { NSSound.beep(); return }
        guard document.model.aiWork == nil else { document.model.status = L10n.t("ai.busy"); NSSound.beep(); return }
        let language = document.model.talk.settings.spokenLanguage == "en" ? "en-US" : "sv-SE"
        working = asset
        progress = 0
        document.model.status = L10n.t("captions.exporting")
        // The window's visible job: the footer says it with Stop, whatever is selected (as Generate Image). Stop
        // cancels this task, and the client then stops the job in Jämmer (DELETE).
        let work = AIWork(label: "captions.working", paid: false)
        document.model.aiWork = work
        task = Task {
            defer {
                working = nil
                task = nil
                if document.model.aiWork == work { document.model.aiWork = nil; document.model.aiTask = nil }
            }
            guard let audio = await Self.sound(of: data) else { document.model.status = L10n.t("captions.noSound"); return }
            document.model.status = L10n.t("captions.working")
            let jammer = Self.jammer()
            do throws(TranscriptionError) {
                let r = try await jammer.transcribe(audio, contentType: "audio/mp4", language: language) { p in
                    Task { @MainActor in FilmCaptions.shared.progress = p }
                }
                let cues = Captions.cues(from: r.words)
                guard !cues.isEmpty else { document.model.status = L10n.t("captions.noWords"); return }
                let old = document.model.talk.asset(asset)?.captions
                let set = CaptionSet(language: String(r.language.prefix(2)), engine: r.engine, cues: cues, translations: old?.translations ?? [:])
                var p = SlidePatch()
                p.captionTrack = .some("original")
                try? document.apply([.setCaptions(asset: asset, captions: set), .updateSlide(id: slide, patch: p)], actionName: L10n.t("undo.transcribeFilm"), separate: true)
                // Stop came after Jämmer had finished (S5): the words come only once, so they are used, and said so.
                if r.stoppedAfterFinishing { document.model.status = L10n.count("captions.alreadyFinished", cues.count) }
                else { document.model.receipt(L10n.f("captions.done", cues.count, r.engine)) }
            } catch {
                if !Task.isCancelled { document.model.status = L10n.f("captions.failed", error.message) }
            }
        }
        document.model.aiTask = task
    }

    func stop() { task?.cancel() }

    nonisolated static func jammer() -> JammerFileTranscriber {
        JammerFileTranscriber(ownBundleID: Bundle.main.bundleIdentifier ?? "com.brattoo.drommer") { r in
            let (d, resp) = try await LocalHTTP.session.data(for: r)   // Jämmer on 127.0.0.1: nothing cached (COMFORT 620092e)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            return (d, http)
        }
    }

    /// An agent's captions_transcribe: the same route as the window's button, but the captions are returned, not
    /// applied (the agent sets them with captions_set). Cancelling the task stops the job in Jämmer.
    // Its errors go to agents (captions_transcribe's job error), in English as the API's words are.
    static func captions(of film: Data, language: String, engine: String,
                         progress: @escaping @MainActor (Double) -> Void) async throws(TranscriptionError) -> CaptionSet {
        // The requirement first (SIBLINGS 0e3ae19): no sound is exported when no Jämmer answers.
        let jammer = jammer()
        guard await jammer.isAvailable() else { throw .unavailable("Jämmer is not running.") }
        guard let audio = await sound(of: film) else { throw .failed("The film has no sound to transcribe.") }
        let r = try await jammer.transcribe(audio, contentType: "audio/mp4", language: language, engine: engine) { p in
            Task { @MainActor in progress(p) }
        }
        let cues = Captions.cues(from: r.words)
        guard !cues.isEmpty else { throw .failed("Jämmer heard no words in the film.") }
        return CaptionSet(language: String(r.language.prefix(2)), engine: r.engine, cues: cues)
    }

    /// The film's sound as m4a (AAC), in a temporary file only while it is read.
    nonisolated static func sound(of film: Data) async -> Data? {
        let dir = FileManager.default.temporaryDirectory.appending(path: "captions-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        guard (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return nil }
        let input = dir.appending(path: "film.mov"), output = dir.appending(path: "sound.m4a")
        guard (try? film.write(to: input)) != nil else { return nil }
        let asset = AVURLAsset(url: input)
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio), !tracks.isEmpty,
              let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return nil }
        do { try await export.export(to: output, as: .m4a) } catch { return nil }
        return try? Data(contentsOf: output)
    }
}

struct CaptionControls: View {
    /// "svenska" for "sv"; a code the catalog doesn't name stays as it is.
    static func languageName(_ code: String) -> String {
        switch code {
        case "sv": L10n.t("language.sv")
        case "en": L10n.t("language.en")
        default: code
        }
    }

    let document: TalkDocument
    let slide: UUID
    let asset: String
    let track: String?
    @State private var captions = FilmCaptions.shared

    var body: some View {
        let set = document.model.talk.asset(asset)?.captions
        if let set {
            Picker(L10n.t("captions.track"), selection: Binding(get: { track ?? "" }, set: { v in
                document.update(slide, "undo.captionTrack") { $0.captionTrack = .some(v.isEmpty ? nil : v) }
            })) {
                Text(L10n.t("captions.off")).tag("")
                Text(L10n.f("captions.original", Self.languageName(set.language))).tag("original")
                ForEach(set.translations.keys.sorted(), id: \.self) { Text(Self.languageName($0)).tag($0) }
            }
        }
        HStack {
            if captions.working == asset {
                ProgressView(value: captions.progress).frame(maxWidth: 140).accessibilityLabel(L10n.t("captions.working"))
                Button(L10n.t("captions.stop")) { captions.stop() }.accessibilityIdentifier("captionsStop")
            } else {
                Button(L10n.t(set == nil ? "captions.transcribe" : "captions.again")) { captions.transcribe(document, slide: slide, asset: asset) }
                    .disabled(captions.working != nil)
                    .help(L10n.t("captions.help"))
                    .accessibilityIdentifier("captionsTranscribe")
            }
        }
    }
}
