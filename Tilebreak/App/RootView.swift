import SwiftUI

struct RootView: View {
    @State private var path = NavigationPath()
    @State private var savedGame: SavedGame? = PersistenceStore.loadSavedGame()
    @Bindable private var settings = GameSettings.shared

    var body: some View {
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

    /// Honors a `-TilebreakLaunchRoute <name>` argument so the
    /// screenshot capture script can land on a specific screen.
    /// Values: home (default), game, settings, scores, tutorial.
    private func applyLaunchRouteIfPresent() {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-TilebreakLaunchRoute"),
              idx + 1 < args.count
        else { return }
        let route = args[idx + 1]
        switch route {
        case "game":
            path = NavigationPath([HomeDestination.game(resume: false)])
        case "settings":
            path = NavigationPath([HomeDestination.settings])
        case "scores":
            path = NavigationPath([HomeDestination.highScores])
        case "tutorial":
            path = NavigationPath([HomeDestination.tutorial(thenStartGame: false)])
        default:
            break
        }
    }
}

enum HomeDestination: Hashable {
    case game(resume: Bool)
    case settings
    case tutorial(thenStartGame: Bool)
    case highScores
}
