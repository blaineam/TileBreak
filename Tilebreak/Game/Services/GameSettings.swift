import Foundation
import Observation

/// User preferences. Persisted in UserDefaults. Observable so Settings
/// view updates live.
@Observable
@MainActor
final class GameSettings {
    #if DEBUG
    /// UI-test mode swaps in throwaway defaults (see UITestMode.swift).
    static let shared = GameSettings(defaults: UITestMode.settingsDefaults ?? .standard)
    #else
    static let shared = GameSettings()
    #endif

    private let defaults: UserDefaults
    /// What the player may use; the app reads the store.
    @ObservationIgnored let access: @MainActor () -> GameAccess

    private enum Key {
        static let rules = "tilebreak.rules"
        static let haptics = "tilebreak.haptics"
        static let music = "tilebreak.music"
        static let sfx = "tilebreak.sfx"
        static let theme = "tilebreak.theme"
        static let layout = "tilebreak.layout"
        static let arcadeLayout = "tilebreak.arcadeLayout"
        static let mode = "tilebreak.mode"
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
            let newTheme = theme
            MusicEngine.shared.updateTheme(newTheme)
        }
    }
    /// The active theme; a pack theme whose pack is locked falls back to
    /// Ivory (the saved choice is kept, so it returns once unlocked).
    var theme: Theme {
        PackThemes.isLocked(themeId) || !access().allows(themeId)
            ? ThemeCatalog.ivory : ThemeCatalog.theme(for: themeId)
    }

    /// Which mode the player is currently in. Each mode remembers its own
    /// layout choice, so switching to Arcade and back doesn't clobber the
    /// Classic board the player had selected.
    var mode: GameMode {
        didSet { defaults.set(mode.rawValue, forKey: Key.mode) }
    }

    /// Classic's selected layout.
    var layoutId: Layout.ID {
        didSet { defaults.set(layoutId.rawValue, forKey: Key.layout) }
    }

    /// Arcade's selected layout.
    var arcadeLayoutId: Layout.ID {
        didSet { defaults.set(arcadeLayoutId.rawValue, forKey: Key.arcadeLayout) }
    }

    /// The layout ID for the active mode.
    var activeLayoutId: Layout.ID {
        get { mode == .arcade ? arcadeLayoutId : layoutId }
        set {
            if mode == .arcade { arcadeLayoutId = newValue } else { layoutId = newValue }
        }
    }

    /// The resolved layout for the active mode — this is what starts a game.
    /// "Random" picks only from boards the player has, and so does a saved
    /// choice that is not (or no longer) unlocked; the saved choice is kept,
    /// so it returns once unlocked.
    var layout: Layout {
        let id = activeLayoutId
        let access = access()
        if id == mode.randomLayoutId || !access.allows(id) {
            return access.randomPool(mode).randomElement() ?? LayoutCatalog.layout(for: mode.randomLayoutId)
        }
        return LayoutCatalog.layout(for: id)
    }

    var faceSetId: TileFaceSet.ID {
        didSet { defaults.set(faceSetId.rawValue, forKey: Key.faceSet) }
    }
    var faceSet: TileFaceSet { TileFaceCatalog.set(for: access().allows(faceSetId) ? faceSetId : .classic) }

    /// True if the user has completed (or skipped) the tutorial at least once.
    var hasSeenTutorial: Bool {
        didSet { defaults.set(hasSeenTutorial, forKey: "tilebreak.tutorialSeen") }
    }

    /// `defaults` is a test seam; the app always uses `.standard` via
    /// ``shared``.
    init(defaults: UserDefaults = .standard,
         access: @escaping @MainActor () -> GameAccess = { CollectionStore.shared.access }) {
        self.access = access
        self.defaults = defaults
        let raw = defaults.string(forKey: Key.rules) ?? MatchRules.american.rawValue
        self.rules = MatchRules(rawValue: raw) ?? .american
        self.hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        self.musicEnabled = defaults.object(forKey: Key.music) as? Bool ?? true
        self.sfxEnabled = defaults.object(forKey: Key.sfx) as? Bool ?? true
        let themeRaw = defaults.string(forKey: Key.theme) ?? Theme.ID.ivory.rawValue
        self.themeId = Theme.ID(rawValue: themeRaw) ?? .ivory
        let modeRaw = defaults.string(forKey: Key.mode) ?? GameMode.classic.rawValue
        self.mode = GameMode(rawValue: modeRaw) ?? .classic
        let layoutRaw = defaults.string(forKey: Key.layout) ?? Layout.ID.garden.rawValue
        // Guard against an arcade ID landing in the classic slot (and vice
        // versa) if defaults were ever written by a different build.
        let storedLayout = Layout.ID(rawValue: layoutRaw) ?? .garden
        self.layoutId = LayoutCatalog.mode(for: storedLayout) == .classic ? storedLayout : .garden
        let arcadeRaw = defaults.string(forKey: Key.arcadeLayout) ?? Layout.ID.arcadeRandom.rawValue
        let storedArcade = Layout.ID(rawValue: arcadeRaw) ?? .arcadeRandom
        self.arcadeLayoutId = LayoutCatalog.mode(for: storedArcade) == .arcade
            ? storedArcade : .arcadeRandom
        let faceRaw = defaults.string(forKey: Key.faceSet) ?? TileFaceSet.ID.classic.rawValue
        self.faceSetId = TileFaceSet.ID(rawValue: faceRaw) ?? .classic
        self.hasSeenTutorial = defaults.bool(forKey: "tilebreak.tutorialSeen")
    }
}
