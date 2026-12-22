import UIKit

/// Original table + generative-music themes that ship with the layout
/// packs. No audio or image files: the music is synthesized in code by
/// ``MusicEngine`` (pentatonic scales + a per-pack ``MusicCharacter``),
/// so nothing is licensed from anyone and the app size is unchanged.
/// A pack theme is selectable only while its pack is unlocked.
enum PackThemes {
    private static func c(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    /// Slow tide: soft, long releases, five-note ostinato.
    private static let tide = MusicCharacter(
        bpm: 60, notesPerBar: 5, pattern: .ostinato, bassMode: .longHeld,
        melodyTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.12, fifthHarmonic: 0.05,
                            sawMix: 0, squareMix: 0, detune: 0.004),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.08,
                          sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.24, bassVelocity: 0.15, melodyAttack: 0.05, melodyRelease: 0.50,
        noteDurationRatio: 0.9, masterVolume: 0.5, restProbability: 0.25)

    /// Great hall: steady, low, leaping minor lines over a half-beat bass.
    private static let hall = MusicCharacter(
        bpm: 66, notesPerBar: 4, pattern: .leapingMinor, bassMode: .halfBeat,
        melodyTimbre: .init(sineMix: 0.85, thirdHarmonic: 0.15, fifthHarmonic: 0.15,
                            sawMix: 0.08, squareMix: 0, detune: 0.003),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.12,
                          sawMix: 0.05, squareMix: 0, detune: 0),
        melodyVelocity: 0.27, bassVelocity: 0.19, melodyAttack: 0.03, melodyRelease: 0.35,
        noteDurationRatio: 0.85, masterVolume: 0.52, restProbability: 0.30)

    /// Night air: high glassy bells with a lot of silence between them.
    private static let bells = MusicCharacter(
        bpm: 54, notesPerBar: 6, pattern: .ascendingArpeggio, bassMode: .longHeld,
        melodyTimbre: .init(sineMix: 0.9, thirdHarmonic: 0.06, fifthHarmonic: 0.28,
                            sawMix: 0, squareMix: 0, detune: 0.002),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.04, fifthHarmonic: 0.05,
                          sawMix: 0, squareMix: 0, detune: 0.003),
        melodyVelocity: 0.21, bassVelocity: 0.13, melodyAttack: 0.008, melodyRelease: 0.60,
        noteDurationRatio: 0.95, masterVolume: 0.5, restProbability: 0.45)

    /// Walking pace: a plucked line over a steady half-beat drum-like bass.
    private static let caravan = MusicCharacter(
        bpm: 84, notesPerBar: 6, pattern: .randomWalk, bassMode: .halfBeat,
        melodyTimbre: .init(sineMix: 0.75, thirdHarmonic: 0.30, fifthHarmonic: 0.12,
                            sawMix: 0.10, squareMix: 0, detune: 0.006),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.10, fifthHarmonic: 0.0,
                          sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.25, bassVelocity: 0.19, melodyAttack: 0.005, melodyRelease: 0.16,
        noteDurationRatio: 0.6, masterVolume: 0.52, restProbability: 0.22)

    /// Fairground organ: reedy, bouncing three-in-a-bar.
    private static let organ = MusicCharacter(
        bpm: 108, notesPerBar: 6, pattern: .ostinato, bassMode: .pulse,
        melodyTimbre: .init(sineMix: 0.65, thirdHarmonic: 0.28, fifthHarmonic: 0.16,
                            sawMix: 0, squareMix: 0.14, detune: 0.004),
        bassTimbre: .init(sineMix: 0.9, thirdHarmonic: 0.15, fifthHarmonic: 0.0,
                          sawMix: 0, squareMix: 0.08, detune: 0),
        melodyVelocity: 0.21, bassVelocity: 0.15, melodyAttack: 0.015, melodyRelease: 0.10,
        noteDurationRatio: 0.55, masterVolume: 0.48, restProbability: 0.08)

    /// Shanty: a rolling concertina tune with a stamp on the half beat.
    private static let shanty = MusicCharacter(
        bpm: 92, notesPerBar: 6, pattern: .leapingMinor, bassMode: .halfBeat,
        melodyTimbre: .init(sineMix: 0.7, thirdHarmonic: 0.22, fifthHarmonic: 0.10,
                            sawMix: 0.16, squareMix: 0.05, detune: 0.007),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.06, fifthHarmonic: 0.10,
                          sawMix: 0.04, squareMix: 0, detune: 0),
        melodyVelocity: 0.23, bassVelocity: 0.18, melodyAttack: 0.03, melodyRelease: 0.18,
        noteDurationRatio: 0.7, masterVolume: 0.5, restProbability: 0.16)

    /// Heavy footsteps: low, sparse and slow over a pulsing bass.
    private static let valley = MusicCharacter(
        bpm: 58, notesPerBar: 4, pattern: .leapingMinor, bassMode: .pulse,
        melodyTimbre: .init(sineMix: 0.95, thirdHarmonic: 0.24, fifthHarmonic: 0.0,
                            sawMix: 0.04, squareMix: 0, detune: 0.004),
        bassTimbre: .init(sineMix: 1.0, thirdHarmonic: 0.14, fifthHarmonic: 0.0,
                          sawMix: 0.05, squareMix: 0, detune: 0),
        melodyVelocity: 0.27, bassVelocity: 0.22, melodyAttack: 0.02, melodyRelease: 0.30,
        noteDurationRatio: 0.75, masterVolume: 0.54, restProbability: 0.34)

    /// Eight-bit: square waves, quick arpeggios, almost no rests.
    private static let chip = MusicCharacter(
        bpm: 118, notesPerBar: 8, pattern: .ascendingArpeggio, bassMode: .pulse,
        melodyTimbre: .init(sineMix: 0.25, thirdHarmonic: 0, fifthHarmonic: 0,
                            sawMix: 0, squareMix: 0.70, detune: 0),
        bassTimbre: .init(sineMix: 0.45, thirdHarmonic: 0, fifthHarmonic: 0,
                          sawMix: 0, squareMix: 0.50, detune: 0),
        melodyVelocity: 0.16, bassVelocity: 0.15, melodyAttack: 0.002, melodyRelease: 0.05,
        noteDurationRatio: 0.45, masterVolume: 0.42, restProbability: 0.06)

    private static func make(_ slug: String, face: UIColor, bevel: UIColor, stroke: UIColor,
                             bg: (UIColor, UIColor, UIColor), accent: UIColor,
                             mode: Theme.Mode, root: Int, music: MusicCharacter) -> Theme {
        Theme(id: .pack(slug),
              displayName: PackCatalog.shared.pack(slug: slug)?.name ?? slug.capitalized,
              tileFace: face, tileBevel: bevel, tileStroke: stroke,
              tileHighlight: UIColor(white: 1, alpha: 0.5),
              backgroundTop: bg.0, backgroundMid: bg.1, backgroundBottom: bg.2,
              accent: accent, textOnAccent: .black,
              musicMode: mode, musicRoot: root, musicCharacter: music)
    }

    /// Display names resolve lazily so localized pack names are used.
    static var all: [Theme] {
        [
            make("zen", face: c(0.93, 0.92, 0.88), bevel: c(0.62, 0.64, 0.58),
                 stroke: c(0.30, 0.36, 0.30, 0.85),
                 bg: (c(0.10, 0.13, 0.11), c(0.15, 0.20, 0.16), c(0.06, 0.08, 0.07)),
                 accent: c(0.60, 0.82, 0.72), mode: .kumoiPentatonic, root: 60,
                 music: MusicCharacters.shakuhachi),
            make("ocean", face: c(0.88, 0.95, 0.98), bevel: c(0.45, 0.65, 0.75),
                 stroke: c(0.10, 0.28, 0.40, 0.85),
                 bg: (c(0.02, 0.09, 0.18), c(0.04, 0.17, 0.30), c(0.01, 0.05, 0.11)),
                 accent: c(0.35, 0.80, 0.95), mode: .majorPentatonic, root: 57, music: tide),
            make("cosmos", face: c(0.16, 0.14, 0.26), bevel: c(0.07, 0.06, 0.13),
                 stroke: c(0.70, 0.60, 1.00, 0.9),
                 bg: (c(0.03, 0.02, 0.09), c(0.09, 0.05, 0.20), c(0.01, 0.01, 0.04)),
                 accent: c(0.75, 0.65, 1.00), mode: .minorPentatonic, root: 52,
                 music: MusicCharacters.midnight),
            make("forest", face: c(0.88, 0.94, 0.84), bevel: c(0.40, 0.58, 0.38),
                 stroke: c(0.14, 0.28, 0.14, 0.9),
                 bg: (c(0.03, 0.10, 0.05), c(0.06, 0.18, 0.09), c(0.02, 0.06, 0.03)),
                 accent: c(0.55, 0.88, 0.45), mode: .majorPentatonic, root: 55,
                 music: MusicCharacters.koto),
            make("castle", face: c(0.86, 0.85, 0.88), bevel: c(0.45, 0.45, 0.52),
                 stroke: c(0.35, 0.10, 0.14, 0.9),
                 bg: (c(0.09, 0.08, 0.11), c(0.17, 0.10, 0.14), c(0.04, 0.03, 0.05)),
                 accent: c(0.90, 0.40, 0.42), mode: .minorPentatonic, root: 50, music: hall),
            make("neon", face: c(0.08, 0.10, 0.16), bevel: c(0.03, 0.04, 0.08),
                 stroke: c(0.20, 1.00, 0.85, 1.0),
                 bg: (c(0.05, 0.01, 0.10), c(0.14, 0.03, 0.22), c(0.01, 0.00, 0.03)),
                 accent: c(1.00, 0.30, 0.80), mode: .minorPentatonic, root: 57,
                 music: MusicCharacters.cyber),
            make("desert", face: c(0.98, 0.92, 0.80), bevel: c(0.78, 0.58, 0.36),
                 stroke: c(0.45, 0.24, 0.10, 0.9),
                 bg: (c(0.20, 0.10, 0.06), c(0.30, 0.16, 0.08), c(0.13, 0.06, 0.03)),
                 accent: c(1.00, 0.70, 0.30), mode: .insenPentatonic, root: 57, music: caravan),
            make("arctic", face: c(0.90, 0.96, 1.00), bevel: c(0.50, 0.66, 0.82),
                 stroke: c(0.12, 0.28, 0.46, 0.9),
                 bg: (c(0.02, 0.10, 0.17), c(0.05, 0.16, 0.26), c(0.02, 0.06, 0.13)),
                 accent: c(0.45, 0.95, 0.80), mode: .majorPentatonic, root: 69, music: bells),
            make("carnival", face: c(1.00, 0.96, 0.90), bevel: c(0.86, 0.40, 0.38),
                 stroke: c(0.50, 0.10, 0.16, 0.9),
                 bg: (c(0.17, 0.04, 0.10), c(0.26, 0.07, 0.15), c(0.11, 0.02, 0.07)),
                 accent: c(1.00, 0.82, 0.28), mode: .majorPentatonic, root: 62, music: organ),
            make("pirate", face: c(0.93, 0.87, 0.74), bevel: c(0.52, 0.40, 0.26),
                 stroke: c(0.22, 0.15, 0.10, 0.9),
                 bg: (c(0.03, 0.09, 0.12), c(0.06, 0.15, 0.18), c(0.02, 0.06, 0.08)),
                 accent: c(0.95, 0.76, 0.36), mode: .minorPentatonic, root: 55, music: shanty),
            make("dino", face: c(0.90, 0.93, 0.80), bevel: c(0.48, 0.56, 0.32),
                 stroke: c(0.20, 0.26, 0.10, 0.9),
                 bg: (c(0.08, 0.11, 0.04), c(0.13, 0.18, 0.07), c(0.05, 0.07, 0.03)),
                 accent: c(0.98, 0.56, 0.26), mode: .minorPentatonic, root: 45, music: valley),
            make("pixel", face: c(0.12, 0.13, 0.22), bevel: c(0.05, 0.05, 0.11),
                 stroke: c(0.45, 0.95, 0.40, 1.0),
                 bg: (c(0.04, 0.03, 0.12), c(0.08, 0.07, 0.20), c(0.02, 0.02, 0.07)),
                 accent: c(1.00, 0.35, 0.45), mode: .majorPentatonic, root: 60, music: chip),
        ]
    }

    static func contains(id raw: String) -> Bool {
        PackCatalog.shippedSlugs.contains { ("pack." + $0) == raw }
    }

    static func theme(for id: Theme.ID) -> Theme? { all.first { $0.id == id } }

    static func slug(for id: Theme.ID) -> String? {
        id.rawValue.hasPrefix("pack.") ? String(id.rawValue.dropFirst(5)) : nil
    }

    static func isLocked(_ id: Theme.ID, unlocked: Set<String> = PackCatalog.unlockedSlugs) -> Bool {
        guard let slug = slug(for: id) else { return false }
        return !unlocked.contains(slug)
    }

    static func ids(unlocked: Set<String>) -> [Theme.ID] {
        PackCatalog.shippedSlugs.filter { unlocked.contains($0) }.map { .pack($0) }
    }
}
