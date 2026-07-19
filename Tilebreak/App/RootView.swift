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
            }
        }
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

enum HomeDestination: Hashable {
    case game(resume: Bool)
    case settings
    case tutorial(thenStartGame: Bool)
    case highScores
    case achievements
}
