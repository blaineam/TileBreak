import SwiftUI
import MillerKit

@main
struct TilebreakApp: App {
    // .game gates are looser than .utility (5 launches / 2 days / 5 wins):
    // a board cleared is a "job done" moment a player reaches far sooner than
    // a file manager's first successful sync.
    @StateObject private var rating = RatingManager(gates: .game)

    init() {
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
        }
    }
}
