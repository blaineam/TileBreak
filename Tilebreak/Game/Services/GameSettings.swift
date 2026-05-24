import Foundation
import Observation

/// User preferences. Persisted in UserDefaults. Observable so Settings
/// view updates live.
@Observable
@MainActor
final class GameSettings {
    static let shared = GameSettings()

    private let defaults = UserDefaults.standard

    private enum Key {
        static let rules = "tilebreak.rules"
        static let haptics = "tilebreak.haptics"
        static let music = "tilebreak.music"
        static let sfx = "tilebreak.sfx"
        static let theme = "tilebreak.theme"
        static let layout = "tilebreak.layout"
        static let faceSet = "tilebreak.faceSet"
    }

    var rules: MatchRules {
        didSet { defaults.set(rules.rawValue, forKey: Key.rules) }
    }
    var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) }
    }
    var musicEnabled: Bool {
        didSet {
            defaults.set(musicEnabled, forKey: Key.music)
            if musicEnabled {
                MusicEngine.shared.startIfEnabled(theme: theme)
            } else {
                MusicEngine.shared.stop()
            }
        }
    }
    var sfxEnabled: Bool {
        didSet { defaults.set(sfxEnabled, forKey: Key.sfx) }
    }
    var themeId: Theme.ID {
        didSet {
            defaults.set(themeId.rawValue, forKey: Key.theme)
            // Push the new theme into the music engine immediately so
            // playback re-characters even when the change came from a
            // view that isn't currently observing it (e.g. Settings).
            let newTheme = ThemeCatalog.theme(for: themeId)
            MusicEngine.shared.updateTheme(newTheme)
        }
    }
    var theme: Theme { ThemeCatalog.theme(for: themeId) }

    var layoutId: Layout.ID {
        didSet { defaults.set(layoutId.rawValue, forKey: Key.layout) }
    }
    var layout: Layout { LayoutCatalog.layout(for: layoutId) }

    var faceSetId: TileFaceSet.ID {
        didSet { defaults.set(faceSetId.rawValue, forKey: Key.faceSet) }
    }
    var faceSet: TileFaceSet { TileFaceCatalog.set(for: faceSetId) }

    /// True if the user has completed (or skipped) the tutorial at least once.
    var hasSeenTutorial: Bool {
        didSet { defaults.set(hasSeenTutorial, forKey: "tilebreak.tutorialSeen") }
    }

    init() {
        let raw = defaults.string(forKey: Key.rules) ?? MatchRules.american.rawValue
        self.rules = MatchRules(rawValue: raw) ?? .american
        self.hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        self.musicEnabled = defaults.object(forKey: Key.music) as? Bool ?? true
        self.sfxEnabled = defaults.object(forKey: Key.sfx) as? Bool ?? true
        let themeRaw = defaults.string(forKey: Key.theme) ?? Theme.ID.ivory.rawValue
        self.themeId = Theme.ID(rawValue: themeRaw) ?? .ivory
        let layoutRaw = defaults.string(forKey: Key.layout) ?? Layout.ID.garden.rawValue
        self.layoutId = Layout.ID(rawValue: layoutRaw) ?? .garden
        let faceRaw = defaults.string(forKey: Key.faceSet) ?? TileFaceSet.ID.classic.rawValue
        self.faceSetId = TileFaceSet.ID(rawValue: faceRaw) ?? .classic
        self.hasSeenTutorial = defaults.bool(forKey: "tilebreak.tutorialSeen")
    }
}
