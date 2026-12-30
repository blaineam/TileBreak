import SwiftUI
import MillerKit

@main
struct TilebreakApp: App {
    // .game gates are looser than .utility (5 launches / 2 days / 5 wins):
    // a board cleared is a "job done" moment a player reaches far sooner than
    // a file manager's first successful sync.
    #if DEBUG
    @StateObject private var rating = UITestMode.isActive
        ? UITestMode.makeRatingManager()
        : RatingManager(gates: .game)
    #else
    @StateObject private var rating = RatingManager(gates: .game)
    #endif

    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        // `-UITestMode` (XCUITest only): temp store + fixture, throwaway
        // settings, no Game Center. See UITestMode.swift.
        UITestMode.prepareIfActive()
        if UITestMode.isActive { return }
        #endif
        // Kick off Game Center auth as early as possible per Apple's
        // GameKit guidance. The handler runs asynchronously; if the
        // player declines or isn't signed in, the rest of the app just
        // skips remote leaderboard calls.
        GameCenterService.shared.authenticate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(.yellow)
                .environmentObject(rating)
                .task { rating.recordLaunch() }
                .task {
                    CollectionStore.shared.attachPlayerWon(.make())
                    CollectionStore.shared.start()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { Task { await CollectionStore.shared.refresh() } }
                }
        }
    }
}
