import AVFoundation
import DrommerCore
import DrommerVoice
import Foundation
import Speech

// speech-bench <audio file> <language, e.g. en-US> <reference text file> [engine: apple|jammer]
// Cuts the recording into turns with the app's own turn detector, transcribes each turn with the engine, and prints
// the time to text per turn and the word error rate against the reference. Nothing is downloaded or sent anywhere.
let args = CommandLine.arguments

// speech-bench install-apple <language>: installs Apple's speech model for the dictation engine (Anders said yes to the
// Swedish one on 2026-11-25). Only run on a person's yes; in the app it's the person's click in Settings › Speech.
if args.count == 3, args[1] == "install-apple" {
    let locale = Locale(identifier: args[2].replacingOccurrences(of: "-", with: "_"))
    let module = DictationTranscriber(locale: locale, preset: .shortDictation)
    do {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
            print("downloading Apple's model for \(args[2])…")
            try await request.downloadAndInstall()
            print("installed")
        } else {
            print("already installed (nothing to download)")
        }
        let installed = await DictationTranscriber.installedLocales.map(\.identifier).sorted()
        print("DictationTranscriber installed:", installed)
        exit(0)
    } catch {
        print("couldn't install: \(error)")
        exit(1)
    }
}

guard args.count >= 4 else { print("usage: speech-bench <audio> <language> <reference.txt> [apple|jammer]"); exit(2) }
let audioURL = URL(fileURLWithPath: args[1]), language = args[2]
let reference = (try? String(contentsOfFile: args[3], encoding: .utf8)) ?? ""
let engineName = args.count > 4 ? args[4] : "apple"

func load16k(_ url: URL) throws -> [Float] {
    let file = try AVAudioFile(forReading: url)
    let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioTurn.sampleRate, channels: 1, interleaved: false)!
    let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
    try file.read(into: input)
    let conv = AVAudioConverter(from: file.processingFormat, to: target)!
    let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(file.length) * 16_000 / file.processingFormat.sampleRate) + 1024)!
    nonisolated(unsafe) var given = false
    var err: NSError?
    conv.convert(to: out, error: &err) { _, s in if given { s.pointee = .endOfStream; return nil }; given = true; s.pointee = .haveData; return input }
    if let err { throw err }
    return Array(UnsafeBufferPointer(start: out.floatChannelData![0], count: Int(out.frameLength)))
}

func words(_ s: String) -> [String] {
    s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
        .split { !$0.isLetter && !$0.isNumber }.map(String.init)
}

func wer(_ ref: [String], _ hyp: [String]) -> (errors: Int, words: Int) {
    var d = Array(0...hyp.count)
    for i in 1...max(1, ref.count) where !ref.isEmpty {
        var row = [i] + Array(repeating: 0, count: hyp.count)
        for j in 1...max(1, hyp.count) where !hyp.isEmpty {
            row[j] = min(d[j] + 1, row[j - 1] + 1, d[j - 1] + (ref[i - 1] == hyp[j - 1] ? 0 : 1))
        }
        d = row
    }
    return (ref.isEmpty ? hyp.count : d[hyp.count], ref.count)
}

let samples = try load16k(audioURL)
var settings = TurnDetector.Settings()
settings.cutAtQuietest = ProcessInfo.processInfo.environment["CUT"] == "quiet"
if let q = ProcessInfo.processInfo.environment["QUIET_MS"].flatMap(Double.init) { settings.quietLength = q }
var detector = TurnDetector(settings: settings)
var turns: [[Float]] = []
for start in stride(from: 0, to: samples.count, by: 1600) {
    if case .turn(let t) = detector.push(Array(samples[start..<min(start + 1600, samples.count)])) { turns.append(t) }
}
for _ in 0..<10 { if case .turn(let t) = detector.push([Float](repeating: 0, count: 1600)) { turns.append(t) } }

// "jammer" asks Jämmer for engine=auto; "jammer:whisper" or "jammer:pianissimo" for that engine.
let engine: any TurnTranscriber = engineName.hasPrefix("jammer")
    ? JammerTranscriber(engine: engineName.split(separator: ":").dropFirst().first.map(String.init) ?? "auto", ownBundleID: "com.brattoo.drommer.debug") { r in
        let (d, resp) = try await LocalHTTP.session.data(for: r); return (d, resp as! HTTPURLResponse) }   // Jämmer: nothing cached
    : AppleTranscriber()

var heard: [String] = []
var times: [Int] = []
for (i, t) in turns.enumerated() {
    let turn = AudioTurn(samples: t, language: language, endedAt: Date())
    do {
        let r = try await engine.transcribe(turn)
        heard.append(r.text); times.append(r.milliseconds)
        print(String(format: "turn %2d  %4.1f s audio  %5d ms  %@", i + 1, turn.seconds, r.milliseconds, r.text))
    } catch {
        print("turn \(i + 1): \(error.message)")
        exit(1)
    }
}
let (errors, count) = wer(words(reference), words(heard.joined(separator: " ")))
let sorted = times.sorted()
let p95 = sorted.isEmpty ? 0 : sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.95))]
print(String(format: "\n%@ %@ (%@ cut): %d turns, WER %.1f %% (%d/%d words), time to text median %d ms, p95 %d ms",
             engineName, language, settings.cutAtQuietest ? "quietest" : "hard", turns.count, count == 0 ? 0 : 100 * Double(errors) / Double(count), errors, count,
             sorted.isEmpty ? 0 : sorted[sorted.count / 2], p95))
