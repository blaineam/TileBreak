import Foundation

/// What a finished game reports. Everything here is read straight off
/// `GameState` at the moment the board clears (or deadlocks), so any
/// achievement built on these fields is genuinely trackable — no
/// counter can be defined that the game never produces.
struct GameResult: Sendable, Hashable {
    let mode: GameMode
    let layoutId: Layout.ID
    /// True when the board was cleared. Deadlocked games still record a
    /// result so "games played" style counters stay honest.
    let won: Bool
    let score: Int
    let elapsedSeconds: TimeInterval
    let bestCombo: Int
    let matches: Int
    let undosUsed: Int
    let hintsUsed: Int
    let shufflesUsed: Int
    let startingTileCount: Int
    let finishedAt: Date

    /// No undo, no hint, no shuffle.
    var usedNoTools: Bool {
        undosUsed == 0 && hintsUsed == 0 && shufflesUsed == 0
    }

    init(mode: GameMode,
         layoutId: Layout.ID,
         won: Bool,
         score: Int,
         elapsedSeconds: TimeInterval,
         bestCombo: Int,
         matches: Int,
         undosUsed: Int,
         hintsUsed: Int,
         shufflesUsed: Int,
         startingTileCount: Int,
         finishedAt: Date = Date()) {
        self.mode = mode
        self.layoutId = layoutId
        self.won = won
        self.score = score
        self.elapsedSeconds = elapsedSeconds
        self.bestCombo = bestCombo
        self.matches = matches
        self.undosUsed = undosUsed
        self.hintsUsed = hintsUsed
        self.shufflesUsed = shufflesUsed
        self.startingTileCount = startingTileCount
        self.finishedAt = finishedAt
    }
}

@MainActor
extension GameState {
    /// Snapshots this game as a result for scoring and achievements.
    func result(finishedAt: Date = Date()) -> GameResult {
        GameResult(
            mode: mode,
            layoutId: layoutId,
            won: didWin,
            score: score,
            elapsedSeconds: elapsed,
            bestCombo: max(1, bestCombo),
            matches: matches,
            undosUsed: undosUsed,
            hintsUsed: hintsUsed,
            shufflesUsed: shufflesUsed,
            startingTileCount: startingTileCount,
            finishedAt: finishedAt
        )
    }
}
