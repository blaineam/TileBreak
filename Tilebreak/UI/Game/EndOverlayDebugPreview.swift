#if DEBUG
import SwiftUI

/// Debug-only harness for looking at ``EndOverlay`` without playing a
/// board to completion.
///
/// The end screen is one of the app's highest-traffic surfaces — it
/// reports the finished run, shows when each previous best was set, and
/// announces achievement unlocks — but reaching it legitimately takes
/// every match on the board (24 pairs on the smallest Arcade layout, 72
/// on Classic). `simctl` has no tap primitive, so it can't be driven
/// there automatically, and it had therefore never actually been looked
/// at.
///
/// This whole file is inside `#if DEBUG`: it does not exist in a Release
/// build, so nothing here can ship or be reached by a player. It is
/// opt-in even in Debug, gated on a launch argument.
///
/// Usage:
/// ```
/// xcrun simctl launch booted com.blainemiller.Tilebreak -TilebreakEndOverlayPreview
/// xcrun simctl io booted screenshot /tmp/end-overlay.png
/// ```
/// Append `loss` to the argument's value to inspect the dead-end variant.
struct EndOverlayDebugPreview: View {
    static let launchFlag = "-TilebreakEndOverlayPreview"

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(launchFlag)
    }

    /// True when the harness was asked for the deadlock variant.
    private static var wantsLoss: Bool {
        ProcessInfo.processInfo.arguments.contains("loss")
    }

    @State private var game: GameState = .debugFinished(won: !EndOverlayDebugPreview.wantsLoss)
    @Bindable private var settings = GameSettings.shared

    /// Previous bests dated far enough apart to prove the relative-date
    /// formatting renders something sensible for each ("yesterday", a
    /// weekday, an absolute date), rather than three identical strings.
    private var previousBests: EndOverlay.PreviousBests {
        EndOverlay.PreviousBests(
            score: entry(score: 17_920, seconds: 402, combo: 7, daysAgo: 1),
            time: entry(score: 15_310, seconds: 344, combo: 6, daysAgo: 4),
            combo: entry(score: 16_500, seconds: 500, combo: 11, daysAgo: 40)
        )
    }

    private func entry(score: Int, seconds: Double, combo: Int, daysAgo: Int) -> HighScoreEntry {
        HighScoreEntry(
            layoutId: .garden, score: score, elapsedSeconds: seconds,
            bestCombo: combo, matches: 72, mode: .classic,
            date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())
        )
    }

    /// Two unlocks, so the banner's plural/stacking case is exercised
    /// rather than only the single-achievement one.
    private var newAchievements: [Achievement] {
        [.firstClear, .combo8].compactMap { AchievementCatalog.achievement(for: $0) }
    }

    var body: some View {
        ZStack {
            // Stand-in for the board that would normally be behind the
            // overlay, so the material blur has something to blur.
            LinearGradient(
                colors: [settings.theme.accentColor.opacity(0.35), .black],
                startPoint: .top, endPoint: .bottom
            )
            .ignoresSafeArea()

            EndOverlay(
                game: game,
                newHighScoreRank: game.didWin ? 2 : nil,
                previousBests: previousBests,
                newAchievements: game.didWin ? newAchievements : [],
                onPlayAgain: {},
                onHome: {}
            )
        }
    }
}
#endif
