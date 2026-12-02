import AVFoundation

/// The terminal intro's quiet key clicks (presenter-2 `terminalSound.ts`, PLAN §2.4): synthesized, no audio file. A
/// click is 25 ms of noise through a band-pass around 1.8–2.5 kHz with a fast decay, over a 16 ms square chirp from
/// 1100 Hz down to 480 Hz, very low. Output only: nothing here touches an input, so the microphone is never involved.
public enum TerminalClick {
    public static let sampleRate = 44_100.0
    public static let duration = 0.025

    /// One click's samples, mono. `seed` varies the noise and the band (presenter-2 drew a new one each time); the same
    /// seed gives the same click.
    public static func samples(seed: UInt64, sampleRate: Double = sampleRate) -> [Float] {
        var rng = seed &* 6364136223846793005 &+ 1442695040888963407
        func random() -> Double {   // PCG-style step, 0..<1
            rng = rng &* 6364136223846793005 &+ 1442695040888963407
            return Double((rng >> 33) & 0xFFFFFF) / Double(0x1000000)
        }
        let count = Int(sampleRate * duration)
        // A band-pass biquad (RBJ cookbook, constant 0 dB peak gain).
        let f0 = 1800 + random() * 700, q = 0.7
        let w0 = 2 * Double.pi * f0 / sampleRate, alpha = sin(w0) / (2 * q)
        let a0 = 1 + alpha
        let b0 = alpha / a0, b2 = -alpha / a0, a1 = -2 * cos(w0) / a0, a2 = (1 - alpha) / a0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0
        var out = [Float](repeating: 0, count: count)
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let x = random() * 2 - 1
            let y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1; x1 = x; y2 = y1; y1 = y
            // presenter-2's exponential ramps: noise 0.17 → 0.001 over 25 ms, tone 0.025 → 0.0001 over 18 ms.
            let noiseGain = 0.17 * pow(0.001 / 0.17, t / 0.025)
            var tone = 0.0
            if t < 0.018 {
                let freq = 1100 * pow(480.0 / 1100.0, min(t, 0.016) / 0.016)
                phase += freq / sampleRate
                tone = (phase.truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : -1) * 0.025 * pow(0.0001 / 0.025, t / 0.018)
            }
            out[i] = Float(y * noiseGain + tone)
        }
        return out
    }
}

/// Plays the clicks: a few made once, taken in turn. Starts its engine at the first click, output only.
@MainActor
public final class TerminalSound {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var buffers: [AVAudioPCMBuffer] = []
    private var next = 0
    private var failed = false
    /// Clicks played since the app started (e2e-stage reads it through a Debug-only call).
    public private(set) var clicks = 0

    public init() {}

    public func click() {
        guard !failed else { return }
        if buffers.isEmpty {
            guard let format = AVAudioFormat(standardFormatWithSampleRate: TerminalClick.sampleRate, channels: 1) else { failed = true; return }
            buffers = (0..<6).compactMap { seed in
                let s = TerminalClick.samples(seed: UInt64(seed))
                guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)) else { return nil }
                b.frameLength = AVAudioFrameCount(s.count)
                s.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }
                return b
            }
            engine.attach(node)
            do { try engine.connectNode(node, to: engine.mainMixerNode, format: format) } catch { failed = true; return }
        }
        if !engine.isRunning {
            do { try engine.start() } catch { failed = true; return }
        }
        guard !buffers.isEmpty else { return }
        node.scheduleBuffer(buffers[next % buffers.count], completionHandler: nil)
        next += 1
        clicks += 1
        if !node.isPlaying {
            do { try node.playAudio() } catch { failed = true }
        }
    }

    /// The engine stops between talks, so nothing keeps the audio hardware awake.
    public func stop() {
        node.stop()
        if engine.isRunning { engine.stop() }
    }
}
