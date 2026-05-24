import Foundation

/// Score per match. Phase 1 implements the base + combo + time bonus.
/// Penalties for undo/hint/shuffle land in Phase 2 alongside those actions.
enum ScoreEngine {
    static let basePerMatch = 100
    /// Combo multiplier grows by 0.25 per combo step, capped at 5x.
    static let comboStep = 0.25
    static let comboCap = 5.0
    /// Time bonus: faster successive matches award more.
    static let timeBonusBase = 200
    static let timeBonusPerSecond = 5

    /// Penalty values (used by Phase 2). Defined here so the values live
    /// in one place.
    static let undoPenalty = 250
    static let shufflePenalty = 120
    static let hintPenalty = 30

    static func multiplier(forCombo combo: Int) -> Double {
        min(comboCap, 1.0 + comboStep * Double(max(0, combo - 1)))
    }

    static func award(combo: Int, secondsSinceLastMatch: TimeInterval) -> Int {
        let bonusSeconds = max(0, timeBonusBase - Int(secondsSinceLastMatch.rounded()))
        let bonus = bonusSeconds * timeBonusPerSecond
        let raw = Double(basePerMatch + bonus) * multiplier(forCombo: combo)
        return Int(raw.rounded())
    }
}
