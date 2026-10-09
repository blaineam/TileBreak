import AVFoundation
import Foundation

/// Procedural sound effects. Each sound is synthesized once into a
/// PCM buffer at startup, then played via AVAudioEngine. No bundled .wav
/// files. Cheap to invoke; respects ``GameSettings.sfxEnabled``.
@MainActor
final class SoundFX {
    static let shared = SoundFX()

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!

    private var tapBuffer: AVAudioPCMBuffer?
    private var matchBuffers: [AVAudioPCMBuffer] = []   // base + 4 combo variants
    private var invalidBuffer: AVAudioPCMBuffer?
    private var winBuffer: AVAudioPCMBuffer?
    private var deadlockBuffer: AVAudioPCMBuffer?

    // A small pool of players so overlapping sounds don't cut each other.
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private var started = false

    private var enabled: Bool { GameSettings.shared.sfxEnabled }

    private init() {
        buildBuffers()
    }

    /// Lazily starts the engine the first time a sound is requested.
    private func startIfNeeded() {
        guard !started else { return }
        AudioSessionSetup.configureOnce()
        do {
            for _ in 0..<6 {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
                players.append(p)
            }
            try engine.start()
            #if DEBUG
            if AudioSessionSetup.debugMuted { engine.mainMixerNode.outputVolume = 0 }
            #endif
            for p in players { p.play() }
            started = true
        } catch {
            // Audio is best-effort; the game still plays without it.
            started = false
        }
    }

    func play(_ buffer: AVAudioPCMBuffer?) {
        guard enabled, let buffer else { return }
        startIfNeeded()
        guard started else { return }
        let player = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
    }

    #if DEBUG
    /// Debug-only: whether the engine has been started by a sound.
    var debugIsStarted: Bool { started }
    #endif

    func playTap() { play(tapBuffer) }
    func playMatch(combo: Int) {
        let idx = min(matchBuffers.count - 1, max(0, combo - 1))
        play(matchBuffers[idx])
    }
    func playInvalid() { play(invalidBuffer) }
    func playWin() { play(winBuffer) }
    func playDeadlock() { play(deadlockBuffer) }

    // MARK: - Synthesis

    private func buildBuffers() {
        let twoPi: Float = 2 * .pi
        tapBuffer = makeBuffer(seconds: 0.07) { t in
            let tf = Float(t)
            let env = expf(-tf * 110)
            return env * Float.random(in: -0.4...0.4)
        }
        invalidBuffer = makeBuffer(seconds: 0.18) { t in
            let tf = Float(t)
            let env = expf(-tf * 12)
            let a = sinf(twoPi * 110 * tf)
            let b = sinf(twoPi * 138 * tf)
            return env * (a + b) * 0.25
        }
        deadlockBuffer = makeBuffer(seconds: 0.7) { t in
            let tf = Float(t)
            let env = max(Float(0), 1 - tf / 0.7)
            let freq: Float = (tf < 0.35) ? 320 : 240
            return env * sinf(twoPi * freq * tf) * 0.30
        }
        winBuffer = makeBuffer(seconds: 1.0) { t in
            let steps: [Float] = [261.63, 329.63, 392.00, 523.25, 659.25]
            let tf = Float(t)
            let stepDur: Float = 1.0 / Float(steps.count)
            let idx = min(steps.count - 1, Int(tf / stepDur))
            let phaseInStep = tf - Float(idx) * stepDur
            let env = expf(-phaseInStep * 6)
            return env * sinf(twoPi * steps[idx] * tf) * 0.32
        }
        // Match: base + 4 combo variants pitched up by perfect fifths.
        let matchFreqs: [Float] = [880, 988, 1108, 1245, 1480]
        matchBuffers = matchFreqs.map { freq in
            makeBuffer(seconds: 0.22) { t in
                let tf = Float(t)
                let env = expf(-tf * 18)
                let fundamental = sinf(twoPi * freq * tf)
                let harmonic    = 0.35 * sinf(twoPi * freq * 2 * tf)
                return env * (fundamental + harmonic) * 0.30
            }
        }
    }

    private func makeBuffer(seconds: Double,
                            sample: (_ t: Double) -> Float) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        guard let channel = buffer.floatChannelData?[0] else { return buffer }
        for i in 0..<Int(frames) {
            let t = Double(i) / format.sampleRate
            channel[i] = sample(t)
        }
        return buffer
    }
}
