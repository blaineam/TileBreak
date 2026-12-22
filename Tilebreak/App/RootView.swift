import SwiftUI

struct RootView: View {
    @State private var path = NavigationPath()
    @State private var savedGame: SavedGame? = PersistenceStore.loadSavedGame()
    @Bindable private var settings = GameSettings.shared

    var body: some View {
        #if DEBUG
        // Debug-only: `-TilebreakEndOverlayPreview` renders the
        // end-of-game overlay directly, since it can't be reached by
        // automation. Compiled out of Release entirely.
        if EndOverlayDebugPreview.isRequested {
            EndOverlayDebugPreview()
        } else if DeadEndDebugPreview.isRequested {
            GameView(resume: DeadEndDebugPreview.buriedLastPair)
        } else {
            mainNavigation
        }
        #else
        mainNavigation
        #endif
    }

    private var mainNavigation: some View {
        NavigationStack(path: $path) {
            HomeView(
                hasSavedGame: savedGame != nil,
                onNavigate: { destination in
                    switch destination {
                    case .game(let shouldResume):
                        if !settings.hasSeenTutorial && !shouldResume {
                            path.append(HomeDestination.tutorial(thenStartGame: true))
                        } else {
                            path.append(HomeDestination.game(resume: shouldResume))
                        }
                    default:
                        path.append(destination)
                    }
                }
            )
            .navigationDestination(for: HomeDestination.self) { destination in
                switch destination {
                case .game(let resume):
                    GameView(
                        onQuit: { popToRoot() },
                        resume: resume ? PersistenceStore.loadSavedGame() : nil
                    )
                case .settings:
                    SettingsView(onShowTutorial: { showTutorial() })
                case .tutorial(let thenStartGame):
                    TutorialView {
                        if thenStartGame {
                            path.removeLast()
                            path.append(HomeDestination.game(resume: false))
                        } else {
                            path.removeLast()
                        }
                    }
                case .friends:
                    FriendsView()
                        .navigationBarBackButtonHidden(true)
                        .toolbar(.hidden, for: .navigationBar)
                case .highScores:
                    HighScoresView()
                case .achievements:
                    AchievementsView()
                }
            }
        }
        .tint(settings.theme.accentColor)
        .onAppear { applyLaunchRouteIfPresent() }
        .onChange(of: path.count) { _, _ in
            if path.isEmpty {
                savedGame = PersistenceStore.loadSavedGame()
                PlansOffer.center.calmMoment()
            } else {
                PlansOffer.center.startedSomething()
            }
        }
        .suiteOffer(PlansOffer.center) { CollectionSheet(isPresented: PlansOffer.center.presentation) }
    }

    private func popToRoot() {
        path = NavigationPath()
        savedGame = PersistenceStore.loadSavedGame()
    }

    private func showTutorial() {
        path.append(HomeDestination.tutorial(thenStartGame: false))
    }

    /// Honors `ScreenshotMode` so the screenshot capture pipeline can land on a
    /// specific screen. Values: home (default), game, settings, scores, tutorial.
    private func applyLaunchRouteIfPresent() {
        guard let route = ScreenshotMode.scene else { return }
        switch route {
        case "game":
            path = NavigationPath([HomeDestination.game(resume: false)])
        case "settings":
            path = NavigationPath([HomeDestination.settings])
        case "scores":
            path = NavigationPath([HomeDestination.highScores])
        case "achievements":
            path = NavigationPath([HomeDestination.achievements])
        case "tutorial":
            path = NavigationPath([HomeDestination.tutorial(thenStartGame: false)])
        default:
            break
        }
    }
}

/// Gated screenshot-capture flow. The capture pipeline launches the app with
/// `-TilebreakLaunchRoute <scene>` to land on a specific App Store screen.
/// Reading only a launch argument keeps this side-effect-free: it touches no
/// keychain, network, or real user state.
enum ScreenshotMode {
    static let launchFlag = "-TilebreakLaunchRoute"
    static var isActive: Bool { scene != nil }
    /// The requested ScreenshotScene (home/game/settings/scores/tutorial), if any.
    static var scene: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: launchFlag), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}

#if DEBUG
/// Debug-only harness for the dead-end rescue.
///
/// `-TilebreakDeadEndDebugPreview` opens straight into a game whose only
/// two remaining tiles are a matching pair with one stacked on the
/// other: the board can't be played, and re-dealing the faces can't
/// change that because the *positions* are the problem. Reaching it for
/// real means playing 70 pairs into one specific mistake, so the rescue
/// prompt and the relocating shuffle behind it were untestable by hand.
///
/// Usage:
/// ```
/// xcrun simctl launch booted com.blainemiller.Tilebreak -TilebreakDeadEndDebugPreview
/// ```
/// Compiled out of Release entirely.
enum DeadEndDebugPreview {
    static let launchFlag = "-TilebreakDeadEndDebugPreview"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchFlag)
    }

    /// A nearly-finished Garden game holding one buried pair.
    static var buriedLastPair: SavedGame {
        let layout = LayoutCatalog.garden
        let occupied = Set(layout.positions)
        // Any position with a tile on the layer above overlapping it is
        // covered, and a covered tile is never free.
        let stacked = layout.positions.lazy.compactMap { p -> (Position, Position)? in
            let covers = (-1...1).flatMap { dx in
                (-1...1).map { dy in Position(x: p.x + dx, y: p.y + dy, z: p.z + 1) }
            }
            guard let above = covers.first(where: { occupied.contains($0) }) else { return nil }
            return (p, above)
        }.first
        guard let (low, high) = stacked else { return emptySave }
        return SavedGame(
            layoutId: .garden,
            rulesRaw: MatchRules.american.rawValue,
            elapsedSeconds: 240,
            score: 12_500,
            combo: 0,
            bestCombo: 6,
            matches: 70,
            undosUsed: 0,
            hintsUsed: 0,
            shufflesUsed: 0,
            tiles: [
                Tile(id: 1, suit: .dots, rank: 5).snapshot(at: low),
                Tile(id: 2, suit: .dots, rank: 5).snapshot(at: high),
            ]
        )
    }

    private static var emptySave: SavedGame {
        SavedGame(
            layoutId: .garden, rulesRaw: MatchRules.american.rawValue,
            elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0, matches: 0,
            undosUsed: 0, hintsUsed: 0, shufflesUsed: 0, tiles: []
        )
    }
}
#endif

enum HomeDestination: Hashable {
    case game(resume: Bool)
    case settings
    case tutorial(thenStartGame: Bool)
    case highScores
    case achievements
    case friends
}
