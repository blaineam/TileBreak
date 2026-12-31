import SwiftUI
import UIKit

/// Visual theme. Drives tile palette, background, accent, music scale.
/// Procedural — no bundled image assets.
struct Theme: Sendable, Identifiable, Hashable {
    /// Themes are identified by their ``id`` field; we don't compare the
    /// nested ``MusicCharacter`` (which isn't itself Hashable).
    static func == (lhs: Theme, rhs: Theme) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Extensible id: the six built-ins plus pack themes ("pack.<slug>").
    struct ID: RawRepresentable, Sendable, Hashable, Codable {
        let rawValue: String
        init(_ raw: String) { rawValue = raw }
        init?(rawValue: String) {
            guard Self.allCases.contains(where: { $0.rawValue == rawValue })
                    || PackThemes.contains(id: rawValue) else { return nil }
            self.rawValue = rawValue
        }
        static let ivory = ID("ivory")
        static let jade = ID("jade")
        static let midnight = ID("midnight")
        static let cherry = ID("cherry")
        static let lantern = ID("lantern")
        static let cyber = ID("cyber")
        /// Built-ins only; pack themes come from ``PackThemes``.
        static let allCases: [ID] = [.ivory, .jade, .midnight, .cherry, .lantern, .cyber]
        static func pack(_ slug: String) -> ID { ID("pack.\(slug)") }
    }

    /// Pentatonic mode used by the music engine. Theme-specific so the
    /// soundtrack matches the visual mood.
    enum Mode: String, Sendable, Hashable {
        case majorPentatonic   // bright, classic
        case minorPentatonic   // cool, sober
        case kumoiPentatonic   // Japanese, melancholy
        case insenPentatonic   // Japanese, mysterious
    }

    let id: ID
    let displayName: String
    let tileFace: UIColor
    let tileBevel: UIColor
    let tileStroke: UIColor
    let tileHighlight: UIColor
    let backgroundTop: UIColor
    let backgroundMid: UIColor
    let backgroundBottom: UIColor
    let accent: UIColor
    let textOnAccent: UIColor
    let musicMode: Mode
    /// MIDI-number root for the music engine. 60 = middle C.
    let musicRoot: Int
    /// Tempo, timbre, and pattern shaping per theme.
    let musicCharacter: MusicCharacter

    var accentColor: Color { Color(accent) }

    /// The gem button's tile, from what the home screen already shows: the
    /// accent of its main buttons. Where that accent is a gold or amber, the
    /// theme's own tile face stands in, so the gem is never a gold one.
    var gemColors: [Color] {
        accentIsGold ? [Color(tileFace), Color(tileBevel)]
                     : [accentColor, accentColor.opacity(0.75)]
    }
    var gemOnColor: Color {
        accentIsGold ? Color(tileStroke.withAlphaComponent(1)) : Color(textOnAccent)
    }
    var accentIsGold: Bool {
        var hue: CGFloat = 0, saturation: CGFloat = 0
        accent.getHue(&hue, saturation: &saturation, brightness: nil, alpha: nil)
        return saturation > 0.3 && (25.0 / 360 ... 65.0 / 360).contains(hue)
    }
    var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [Color(backgroundTop), Color(backgroundMid), Color(backgroundBottom)],
            startPoint: .top, endPoint: .bottom
        )
    }
}

enum MusicCharacters {
    /// Plucked koto-like: bright sine + 3rd harmonic, soft attack,
    /// gentle random walk at a relaxed tempo.
    static let koto = MusicCharacter(
        bpm: 64, notesPerBar: 4, pattern: .randomWalk,
        bassMode: .longHeld,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.18, fifthHarmonic: 0.0,
            sawMix: 0, squareMix: 0, detune: 0),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.05, fifthHarmonic: 0.10,
            sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.28, bassVelocity: 0.16,
        melodyAttack: 0.012, melodyRelease: 0.22,
        noteDurationRatio: 0.85, masterVolume: 0.55,
        restProbability: 0.18
    )
    /// Shakuhachi/zen: breathy, slow, sparse with long releases.
    static let shakuhachi = MusicCharacter(
        bpm: 56, notesPerBar: 3, pattern: .randomWalk,
        bassMode: .longHeld,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.10, fifthHarmonic: 0.0,
            sawMix: 0, squareMix: 0, detune: 0.003),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.06,
            sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.24, bassVelocity: 0.12,
        melodyAttack: 0.10, melodyRelease: 0.55,
        noteDurationRatio: 0.95, masterVolume: 0.50,
        restProbability: 0.40
    )
    /// Midnight: low, very slow, sparse with leaping intervals for unease.
    static let midnight = MusicCharacter(
        bpm: 48, notesPerBar: 3, pattern: .leapingMinor,
        bassMode: .longHeld,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.20,
            sawMix: 0.05, squareMix: 0, detune: 0.002),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.15,
            sawMix: 0.08, squareMix: 0, detune: 0),
        melodyVelocity: 0.30, bassVelocity: 0.20,
        melodyAttack: 0.04, melodyRelease: 0.45,
        noteDurationRatio: 0.92, masterVolume: 0.55,
        restProbability: 0.50
    )
    /// Cherry: lighter, brighter, mid-tempo with sweet bell character.
    static let cherry = MusicCharacter(
        bpm: 78, notesPerBar: 6, pattern: .ostinato,
        bassMode: .longHeld,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 0.9, thirdHarmonic: 0.25, fifthHarmonic: 0.18,
            sawMix: 0, squareMix: 0, detune: 0),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.10, fifthHarmonic: 0.08,
            sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.24, bassVelocity: 0.14,
        melodyAttack: 0.006, melodyRelease: 0.18,
        noteDurationRatio: 0.65, masterVolume: 0.55,
        restProbability: 0.15
    )
    /// Lantern: warm folk, slightly faster than ivory.
    static let lantern = MusicCharacter(
        bpm: 70, notesPerBar: 4, pattern: .ostinato,
        bassMode: .halfBeat,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 0.95, thirdHarmonic: 0.20, fifthHarmonic: 0.10,
            sawMix: 0, squareMix: 0, detune: 0.005),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 1.0, thirdHarmonic: 0.0, fifthHarmonic: 0.12,
            sawMix: 0, squareMix: 0, detune: 0),
        melodyVelocity: 0.26, bassVelocity: 0.18,
        melodyAttack: 0.02, melodyRelease: 0.30,
        noteDurationRatio: 0.85, masterVolume: 0.55,
        restProbability: 0.20
    )
    /// Cyber: faster arpeggios with saw + square mix for a synth feel.
    static let cyber = MusicCharacter(
        bpm: 102, notesPerBar: 8, pattern: .ascendingArpeggio,
        bassMode: .pulse,
        melodyTimbre: MusicCharacter.Timbre(
            sineMix: 0.40, thirdHarmonic: 0.0, fifthHarmonic: 0.0,
            sawMix: 0.45, squareMix: 0.20, detune: 0.006),
        bassTimbre: MusicCharacter.Timbre(
            sineMix: 0.30, thirdHarmonic: 0.0, fifthHarmonic: 0.0,
            sawMix: 0.55, squareMix: 0.15, detune: 0),
        melodyVelocity: 0.22, bassVelocity: 0.20,
        melodyAttack: 0.004, melodyRelease: 0.10,
        noteDurationRatio: 0.55, masterVolume: 0.45,
        restProbability: 0.05
    )
}

enum ThemeCatalog {
    static let ivory = Theme(
        id: .ivory, displayName: String(localized: "Ivory"),
        tileFace: UIColor(red: 0.98, green: 0.96, blue: 0.91, alpha: 1.0),
        tileBevel: UIColor(red: 0.79, green: 0.75, blue: 0.66, alpha: 1.0),
        tileStroke: UIColor(white: 0.45, alpha: 0.7),
        tileHighlight: UIColor(white: 1.0, alpha: 0.55),
        backgroundTop: UIColor(red: 0.13, green: 0.10, blue: 0.08, alpha: 1.0),
        backgroundMid: UIColor(red: 0.20, green: 0.13, blue: 0.08, alpha: 1.0),
        backgroundBottom: UIColor(red: 0.08, green: 0.05, blue: 0.03, alpha: 1.0),
        accent: UIColor(red: 0.96, green: 0.78, blue: 0.30, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .majorPentatonic, musicRoot: 60,
        musicCharacter: MusicCharacters.koto
    )

    static let jade = Theme(
        id: .jade, displayName: String(localized: "Jade"),
        tileFace: UIColor(red: 0.85, green: 0.92, blue: 0.82, alpha: 1.0),
        tileBevel: UIColor(red: 0.50, green: 0.66, blue: 0.50, alpha: 1.0),
        tileStroke: UIColor(red: 0.20, green: 0.30, blue: 0.22, alpha: 0.85),
        tileHighlight: UIColor(white: 1.0, alpha: 0.5),
        backgroundTop: UIColor(red: 0.05, green: 0.13, blue: 0.10, alpha: 1.0),
        backgroundMid: UIColor(red: 0.07, green: 0.18, blue: 0.15, alpha: 1.0),
        backgroundBottom: UIColor(red: 0.04, green: 0.08, blue: 0.06, alpha: 1.0),
        accent: UIColor(red: 0.45, green: 0.85, blue: 0.55, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .kumoiPentatonic, musicRoot: 62,
        musicCharacter: MusicCharacters.shakuhachi
    )

    static let midnight = Theme(
        id: .midnight, displayName: String(localized: "Midnight"),
        tileFace: UIColor(red: 0.12, green: 0.14, blue: 0.20, alpha: 1.0),
        tileBevel: UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1.0),
        tileStroke: UIColor(red: 0.45, green: 0.55, blue: 0.85, alpha: 0.9),
        tileHighlight: UIColor(red: 0.50, green: 0.65, blue: 0.95, alpha: 0.35),
        backgroundTop: UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1.0),
        backgroundMid: UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 1.0),
        backgroundBottom: UIColor.black,
        accent: UIColor(red: 0.55, green: 0.70, blue: 1.00, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .minorPentatonic, musicRoot: 57,
        musicCharacter: MusicCharacters.midnight
    )

    static let cherry = Theme(
        id: .cherry, displayName: String(localized: "Cherry"),
        tileFace: UIColor(red: 0.99, green: 0.93, blue: 0.94, alpha: 1.0),
        tileBevel: UIColor(red: 0.85, green: 0.66, blue: 0.70, alpha: 1.0),
        tileStroke: UIColor(red: 0.55, green: 0.30, blue: 0.38, alpha: 0.85),
        tileHighlight: UIColor(white: 1.0, alpha: 0.55),
        backgroundTop: UIColor(red: 0.18, green: 0.06, blue: 0.10, alpha: 1.0),
        backgroundMid: UIColor(red: 0.28, green: 0.10, blue: 0.18, alpha: 1.0),
        backgroundBottom: UIColor(red: 0.10, green: 0.03, blue: 0.06, alpha: 1.0),
        accent: UIColor(red: 1.00, green: 0.55, blue: 0.72, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .insenPentatonic, musicRoot: 64,
        musicCharacter: MusicCharacters.cherry
    )

    static let lantern = Theme(
        id: .lantern, displayName: String(localized: "Lantern"),
        tileFace: UIColor(red: 0.97, green: 0.91, blue: 0.80, alpha: 1.0),
        tileBevel: UIColor(red: 0.70, green: 0.50, blue: 0.30, alpha: 1.0),
        tileStroke: UIColor(red: 0.45, green: 0.20, blue: 0.10, alpha: 0.90),
        tileHighlight: UIColor(red: 1.0, green: 0.95, blue: 0.80, alpha: 0.60),
        backgroundTop: UIColor(red: 0.18, green: 0.05, blue: 0.04, alpha: 1.0),
        backgroundMid: UIColor(red: 0.30, green: 0.10, blue: 0.05, alpha: 1.0),
        backgroundBottom: UIColor(red: 0.08, green: 0.03, blue: 0.02, alpha: 1.0),
        accent: UIColor(red: 1.00, green: 0.65, blue: 0.20, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .majorPentatonic, musicRoot: 65,
        musicCharacter: MusicCharacters.lantern
    )

    static let cyber = Theme(
        id: .cyber, displayName: String(localized: "Cyber"),
        tileFace: UIColor(red: 0.10, green: 0.08, blue: 0.18, alpha: 1.0),
        tileBevel: UIColor(red: 0.05, green: 0.04, blue: 0.10, alpha: 1.0),
        tileStroke: UIColor(red: 1.00, green: 0.20, blue: 0.85, alpha: 1.0),
        tileHighlight: UIColor(red: 0.40, green: 1.00, blue: 0.95, alpha: 0.35),
        backgroundTop: UIColor(red: 0.04, green: 0.02, blue: 0.10, alpha: 1.0),
        backgroundMid: UIColor(red: 0.08, green: 0.04, blue: 0.22, alpha: 1.0),
        backgroundBottom: UIColor.black,
        accent: UIColor(red: 0.20, green: 1.00, blue: 0.95, alpha: 1.0),
        textOnAccent: .black,
        musicMode: .minorPentatonic, musicRoot: 55,
        musicCharacter: MusicCharacters.cyber
    )

    static let all: [Theme] = [ivory, jade, midnight, cherry, lantern, cyber]
    static func theme(for id: Theme.ID) -> Theme {
        all.first { $0.id == id } ?? PackThemes.theme(for: id) ?? ivory
    }

    /// Theme ids offered in pickers: built-ins plus unlocked pack themes.
    static func pickerIDs(unlocked: Set<String> = PackCatalog.unlockedSlugs) -> [Theme.ID] {
        Theme.ID.allCases + PackThemes.ids(unlocked: unlocked)
    }
}
