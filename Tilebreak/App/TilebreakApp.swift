import SwiftUI

@main
struct TilebreakApp: App {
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
        }
    }
}
