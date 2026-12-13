import AVFoundation
import Foundation

/// Procedural ambient music. Each theme has a distinct *chord progression*
/// + *bar-role structure* (statement / answer / tension / resolution)
/// so the music sounds composed, not aimless.
///
/// Sample-accurate scheduling via AVAudioTime keeps playback seamless.
/// On theme change we flush the queued buffers and restart from the new
/// theme's first beat so the change is immediate, not lookahead-buffered.
final class MusicEngine: @unchecked Sendable {
    @MainActor static let shared = MusicEngine()

    private let queue = DispatchQueue(label: "com.blainemiller.tilebreak.music",
                                      qos: .utility)
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private let melodyNode = AVAudioPlayerNode()
    private let bassNode = AVAudioPlayerNode()

    private var engineStarted = false
    private var isRunning = false
    private var theme: Theme = ThemeCatalog.ivory
    private var generation: Int = 0
    private var melodyNextBarSample: AVAudioFramePosition = 0
    private var bassNextBarSample: AVAudioFramePosition = 0
    private var scheduledBars: Int = 0
    private var topUpTimer: DispatchSourceTimer?
    private let lookahead: Int = 2

    private init() {
        installSecondaryAudioObserver()
    }

    // MARK: - Public API

    @MainActor
    func startIfEnabled(theme: Theme) {
        let enabled = GameSettings.shared.musicEnabled
        let snapshot = theme
        queue.async { [self] in
            self.theme = snapshot
            guard enabled else { return }
            guard !AudioSessionSetup.isOtherAudioPlaying else { return }
            self.startInternal()
        }
    }

    @MainActor
    func updateTheme(_ theme: Theme) {
        let snapshot = theme
        queue.async { [self] in
            self.theme = snapshot
            if self.isRunning {
                // Tear down the current schedule and restart at sample 0
                // on the new player. This drops any lookahead buffers
                // queued for the old theme so the new mood starts now.
                self.stopInternal()
                self.startInternal()
            }
        }
    }

    @MainActor
    func stop() {
        queue.async { [self] in self.stopInternal() }
    }

    // MARK: - Store audition

    private var previewRestore: Bool?

    /// Plays `theme` for the pack store regardless of the Music setting
    /// (the player explicitly tapped "Hear it"). Remembers whether game
    /// music was running so ``endPreview()`` can put things back.
    @MainActor
    func preview(theme: Theme) {
        let snapshot = theme
        queue.async { [self] in
            if previewRestore == nil { previewRestore = isRunning }
            if isRunning { stopInternal() }
            self.theme = snapshot
            startInternal()
        }
    }

    /// Stops the audition and restores whatever was playing before it.
    @MainActor
    func endPreview() {
        let restoreTheme = GameSettings.shared.theme
        queue.async { [self] in
            guard let wasRunning = previewRestore else { return }
            previewRestore = nil
            stopInternal()
            self.theme = restoreTheme
            if wasRunning { startInternal() }
        }
    }

    #if DEBUG
    // MARK: - Test seams (Debug only)

    /// Starts playback for `theme` regardless of the Music setting or
    /// other apps' audio, so unit tests can drive the real scheduler.
    @MainActor
    func debugStart(theme: Theme) {
        let snapshot = theme
        queue.async { [self] in
            self.theme = snapshot
            self.startInternal()
        }
    }

    /// Blocks until every queued start/stop/theme change has run, then
    /// reports whether the engine is playing and how many bars it has
    /// scheduled since the last (re)start.
    func debugSnapshot() -> (isRunning: Bool, scheduledBars: Int) {
        queue.sync { (isRunning, scheduledBars) }
    }
    #endif

    // MARK: - System audio observer

    private func installSecondaryAudioObserver() {
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: AVAudioSession.sharedInstance(),
            queue: nil
        ) { [weak self] notification in
            guard let self else { return }
            guard let raw = notification.userInfo?[
                AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt,
                  let hint = AVAudioSession.SilenceSecondaryAudioHintType(rawValue: raw)
            else { return }
            self.queue.async {
                switch hint {
                case .begin: self.stopInternal()
                case .end:
                    Task { @MainActor in
                        if GameSettings.shared.musicEnabled {
                            self.startIfEnabled(theme: self.theme)
                        }
                    }
                @unknown default: break
                }
            }
        }
    }

    // MARK: - Engine

    private func ensureEngine() -> Bool {
        guard !engineStarted else { return true }
        AudioSessionSetup.configureOnce()
        do {
            engine.attach(melodyNode)
            engine.attach(bassNode)
            engine.connect(melodyNode, to: engine.mainMixerNode, format: format)
            engine.connect(bassNode, to: engine.mainMixerNode, format: format)
            try engine.start()
            engineStarted = true
            return true
        } catch {
            return false
        }
    }

    private func startInternal() {
        guard ensureEngine(), !isRunning else { return }
        isRunning = true
        generation &+= 1
        // Reset bar counter so the new theme's first phrase starts on
        // bar 0 (statement) — not mid-phrase from where the prior
        // theme left off.
        scheduledBars = 0
        melodyNode.stop()
        bassNode.stop()
        melodyNode.reset()
        bassNode.reset()
        melodyNextBarSample = 0
        bassNextBarSample = 0
        engine.mainMixerNode.outputVolume = theme.musicCharacter.masterVolume
        #if DEBUG
        if AudioSessionSetup.debugMuted { engine.mainMixerNode.outputVolume = 0 }
        #endif

        melodyNode.play()
        bassNode.play()

        for _ in 0..<lookahead { scheduleBar() }

        let beat = 60.0 / theme.musicCharacter.bpm
        let tick = max(0.25, beat)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + tick, repeating: tick)
        let myGen = generation
        timer.setEventHandler { [weak self] in
            guard let self, self.isRunning, self.generation == myGen else { return }
            while self.scheduledBars - self.playedBars() < self.lookahead {
                self.scheduleBar()
            }
        }
        topUpTimer = timer
        timer.resume()
    }

    private func playedBars() -> Int {
        guard let lastRender = melodyNode.lastRenderTime,
              let playerTime = melodyNode.playerTime(forNodeTime: lastRender)
        else { return 0 }
        let beat = 60.0 / theme.musicCharacter.bpm
        let framesPerBar = AVAudioFramePosition(beat * 4 * format.sampleRate)
        guard framesPerBar > 0 else { return 0 }
        return Int(playerTime.sampleTime / framesPerBar)
    }

    private func stopInternal() {
        isRunning = false
        generation &+= 1
        topUpTimer?.cancel()
        topUpTimer = nil
        if engineStarted {
            melodyNode.stop()
            bassNode.stop()
            // reset() drops any scheduled-but-not-yet-played buffers so
            // a subsequent restart starts at sample 0 on a clean queue.
            melodyNode.reset()
            bassNode.reset()
        }
        scheduledBars = 0
        melodyNextBarSample = 0
        bassNextBarSample = 0
    }

    // MARK: - Bar scheduling

    /// Synthesizes and queues one bar at the current bar's sample time.
    /// The phrase structure varies bar-to-bar (4-bar phrase: statement,
    /// answer, tension, resolution), so the music has shape instead of
    /// looping the same pattern every bar.
    private func scheduleBar() {
        let character = theme.musicCharacter
        let sampleRate = format.sampleRate
        let beat = 60.0 / character.bpm
        let framesPerBeat = AVAudioFramePosition(beat * sampleRate)
        let framesPerBar = framesPerBeat * 4

        let bar = scheduledBars
        let role = BarRole.allCases[bar % 4]

        // Choose the "chord" (set of allowed scale degrees) for this bar.
        let scale = pentatonicScale(mode: theme.musicMode,
                                    root: theme.musicRoot)
        let bassScale = pentatonicScale(mode: theme.musicMode,
                                        root: theme.musicRoot - 12)
        let chord = scaleDegrees(for: role, scale: scale)
        let bassNote = bassScale[bassDegree(for: role) % bassScale.count]

        // ----- Bass -----
        scheduleBass(midi: bassNote, character: character,
                     framesPerBeat: framesPerBeat, framesPerBar: framesPerBar,
                     sampleRate: sampleRate, beat: beat)
        bassNextBarSample += framesPerBar

        // ----- Melody -----
        let notes = character.notesPerBar
        let framesPerStep = framesPerBar / AVAudioFramePosition(notes)
        for step in 0..<notes {
            // Roll for a rest. More rests give breathing room.
            if shouldRest(role: role, step: step, character: character) { continue }
            let midi = pickNote(scale: scale, chord: chord,
                                step: step, bar: bar, role: role)
            let isAccent = step == 0 || (notes > 4 && step == notes / 2)
            let velocity: Float = isAccent
                ? character.melodyVelocity
                : character.melodyVelocity * 0.78
            let dur = (4 * beat / Double(notes)) * character.noteDurationRatio
            let buf = noteBuffer(midi: midi,
                                 seconds: dur,
                                 velocity: velocity,
                                 attack: character.melodyAttack,
                                 release: character.melodyRelease,
                                 timbre: character.melodyTimbre)
            let when = AVAudioTime(
                sampleTime: melodyNextBarSample
                    + AVAudioFramePosition(step) * framesPerStep,
                atRate: sampleRate
            )
            melodyNode.scheduleBuffer(buf, at: when, options: [],
                                      completionHandler: nil)
        }
        melodyNextBarSample += framesPerBar
        scheduledBars += 1
    }

    private func scheduleBass(midi: Int, character: MusicCharacter,
                              framesPerBeat: AVAudioFramePosition,
                              framesPerBar: AVAudioFramePosition,
                              sampleRate: Double, beat: Double) {
        switch character.bassMode {
        case .longHeld:
            let buf = noteBuffer(midi: midi,
                                 seconds: beat * 4 * 0.95,
                                 velocity: character.bassVelocity,
                                 attack: 0.06,
                                 release: beat * 1.5,
                                 timbre: character.bassTimbre)
            let when = AVAudioTime(sampleTime: bassNextBarSample, atRate: sampleRate)
            bassNode.scheduleBuffer(buf, at: when, options: [],
                                    completionHandler: nil)
        case .halfBeat:
            for step in stride(from: 0, to: 4, by: 2) {
                let buf = noteBuffer(midi: midi,
                                     seconds: beat * 0.45,
                                     velocity: character.bassVelocity,
                                     attack: 0.005,
                                     release: 0.18,
                                     timbre: character.bassTimbre)
                let when = AVAudioTime(
                    sampleTime: bassNextBarSample + AVAudioFramePosition(step) * framesPerBeat,
                    atRate: sampleRate
                )
                bassNode.scheduleBuffer(buf, at: when, options: [],
                                        completionHandler: nil)
            }
        case .pulse:
            for step in 0..<4 {
                let buf = noteBuffer(midi: midi,
                                     seconds: beat * 0.40,
                                     velocity: character.bassVelocity,
                                     attack: 0.005,
                                     release: 0.15,
                                     timbre: character.bassTimbre)
                let when = AVAudioTime(
                    sampleTime: bassNextBarSample + AVAudioFramePosition(step) * framesPerBeat,
                    atRate: sampleRate
                )
                bassNode.scheduleBuffer(buf, at: when, options: [],
                                        completionHandler: nil)
            }
        }
    }

    /// Four-bar phrase shape — each bar plays a different role so the
    /// music has dynamic motion instead of looping the same notes.
    private enum BarRole: CaseIterable {
        case statement   // tonic/3rd/5th — establishes the home key
        case answer      // similar but with a passing tone
        case tension     // notes from the dominant (5th) — feels unresolved
        case resolution  // returns to tonic — completes the phrase
    }

    /// Scale degrees (indices into the pentatonic scale array) that fit
    /// the bar's role. Pentatonic scale has 5 notes per octave × 2 octaves
    /// = 10 indices. Tonic = 0/5. Dominant = 3/8 (the 5th).
    private func scaleDegrees(for role: BarRole, scale: [Int]) -> [Int] {
        let raw: [Int]
        switch role {
        case .statement:  raw = [0, 2, 4, 5, 7]
        case .answer:     raw = [0, 1, 3, 4, 6]
        case .tension:    raw = [3, 4, 6, 7, 8]
        case .resolution: raw = [0, 2, 5, 7]
        }
        let maxIdx = scale.count - 1
        return raw.map { min(maxIdx, $0) }
    }

    private func bassDegree(for role: BarRole) -> Int {
        switch role {
        case .statement:  return 0     // tonic
        case .answer:     return 2     // 3rd
        case .tension:    return 3     // 5th
        case .resolution: return 0     // back to tonic
        }
    }

    /// Per-step rest probability. Cyber rarely rests (busy arpeggios);
    /// Midnight rests often (sparse ambient).
    private func shouldRest(role: BarRole, step: Int,
                            character: MusicCharacter) -> Bool {
        let baseChance = character.restProbability
        // Avoid rest on the downbeat (step 0) — every bar needs a start.
        if step == 0 { return false }
        // Resolution bars don't rest much (we want the resolution heard).
        if role == .resolution { return Double.random(in: 0...1) < baseChance * 0.5 }
        return Double.random(in: 0...1) < baseChance
    }

    /// Picks one MIDI note from the bar's chord. Step 0 always picks the
    /// strongest chord tone (downbeat). Other steps cycle through chord
    /// tones with a bar-offset so successive bars don't repeat exactly.
    private func pickNote(scale: [Int], chord: [Int],
                          step: Int, bar: Int, role: BarRole) -> Int {
        let chordIdx: Int
        if step == 0 {
            chordIdx = chord[0]
        } else {
            chordIdx = chord[(step + bar) % chord.count]
        }
        return scale[min(scale.count - 1, chordIdx)]
    }

    // MARK: - Synthesis

    private func noteBuffer(midi: Int,
                            seconds: Double,
                            velocity: Float,
                            attack: Double,
                            release: Double,
                            timbre: MusicCharacter.Timbre) -> AVAudioPCMBuffer {
        let scaleIndex = midi  // already a MIDI number
        let freq = Float(440.0 * pow(2.0, Double(scaleIndex - 69) / 12.0))
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let channel = buffer.floatChannelData![0]
        let sustainEnd = seconds - release
        let twoPi: Float = 2 * .pi
        let detune = timbre.detune
        for i in 0..<Int(frames) {
            let t = Double(i) / format.sampleRate
            let tf = Float(t)
            let env: Float
            if t < attack {
                env = Float(t / attack)
            } else if t < sustainEnd {
                env = 1.0
            } else {
                let r = Float((seconds - t) / release)
                env = max(0, r)
            }
            var s: Float = 0
            s += timbre.sineMix * sinf(twoPi * freq * tf)
            if timbre.thirdHarmonic > 0 {
                s += timbre.thirdHarmonic * sinf(twoPi * freq * 3 * tf)
            }
            if timbre.fifthHarmonic > 0 {
                s += timbre.fifthHarmonic * sinf(twoPi * freq * 1.5 * tf)
            }
            if timbre.sawMix > 0 {
                let phase = (Float(t) * freq).truncatingRemainder(dividingBy: 1)
                s += timbre.sawMix * (2 * phase - 1)
            }
            if timbre.squareMix > 0 {
                let phase = (Float(t) * freq).truncatingRemainder(dividingBy: 1)
                s += timbre.squareMix * (phase < 0.5 ? 1.0 : -1.0)
            }
            if detune > 0 {
                s += 0.20 * sinf(twoPi * freq * (1 + detune) * tf)
            }
            channel[i] = velocity * env * s
        }
        return buffer
    }

    private func pentatonicScale(mode: Theme.Mode, root: Int) -> [Int] {
        let intervals: [Int]
        switch mode {
        case .majorPentatonic: intervals = [0, 2, 4, 7, 9]
        case .minorPentatonic: intervals = [0, 3, 5, 7, 10]
        case .kumoiPentatonic: intervals = [0, 2, 3, 7, 9]
        case .insenPentatonic: intervals = [0, 1, 5, 7, 10]
        }
        var notes: [Int] = []
        for octave in 0..<2 {
            for step in intervals {
                notes.append(root + step + octave * 12)
            }
        }
        return notes
    }
}

/// Per-theme musical "voice" — combines tempo, timbre, pattern, and
/// rest density so each theme has a recognizable mood beyond its scale.
struct MusicCharacter: Sendable {
    enum Pattern: Sendable { case randomWalk, ascendingArpeggio, ostinato, leapingMinor }
    enum BassMode: Sendable { case longHeld, pulse, halfBeat }

    let bpm: Double
    let notesPerBar: Int
    let pattern: Pattern
    let bassMode: BassMode
    let melodyTimbre: Timbre
    let bassTimbre: Timbre
    let melodyVelocity: Float
    let bassVelocity: Float
    let melodyAttack: Double
    let melodyRelease: Double
    let noteDurationRatio: Double
    let masterVolume: Float
    /// 0…1 — probability that a non-downbeat melody step is silent.
    /// Sparse themes (Midnight) want ~0.4; busy themes (Cyber) ~0.05.
    let restProbability: Double

    struct Timbre: Sendable {
        let sineMix: Float
        let thirdHarmonic: Float
        let fifthHarmonic: Float
        let sawMix: Float
        let squareMix: Float
        let detune: Float
    }
}
