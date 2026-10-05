import Foundation

/// The end-of-game bookkeeping for a cleared board, kept free of SwiftUI
/// and disk access so it can be tested directly. `GameView` loads the
/// stored records, hands them here, then saves and mirrors the outcome.
enum GameEndRecorder {

    struct HighScoreRecord: Equatable {
        /// The standing bests this game was measured against — captured
        /// *before* the game is inserted, so the end screen never compares
        /// a new score with itself.
        let previousBests: EndOverlay.PreviousBests
        /// 1-based rank in the layout's top-10, or nil if it missed the cut.
        let rank: Int?
        /// Distinct Arcade layouts cleared, *including* this game. Feeds
        /// Game Center's Arcade layouts-cleared leaderboard; computed here
        /// because the achievement record that also tracks it is updated
        /// after this runs.
        let arcadeLayoutsCleared: Int
    }

    /// Inserts `result` into `list` and reports what the end screen and
    /// Game Center need. `achievements` is the stored progress *before*
    /// this game is folded in.
    static func recordHighScore(_ result: GameResult,
                                into list: inout HighScoreList,
                                achievements: AchievementProgress) -> HighScoreRecord {
        let entry = HighScoreEntry(
            layoutId: result.layoutId,
            score: result.score,
            elapsedSeconds: result.elapsedSeconds,
            bestCombo: result.bestCombo,
            matches: result.matches
        )
        let previousBests = EndOverlay.PreviousBests(
            score: list.bestEntry(for: result.layoutId),
            time: list.bestTimeEntry(for: result.layoutId),
            combo: list.bestComboEntry(for: result.layoutId)
        )
        let rank = list.insert(entry)
        var cleared = achievements.layoutsCleared
        if result.won { cleared.insert(result.layoutId) }
        return HighScoreRecord(
            previousBests: previousBests,
            rank: rank,
            arcadeLayoutsCleared: cleared.count { LayoutCatalog.mode(for: $0) == .arcade }
        )
    }
}
