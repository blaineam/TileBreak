import Foundation

/// A single unlockable goal.
///
/// Every achievement's trigger is expressed as a closure over
/// ``AchievementContext``, which carries only values the game actually
/// produces: the result just finished, plus the running totals kept by
/// ``AchievementStore``. That constraint is deliberate — it makes it
/// structurally impossible to define a goal that nothing can ever
/// satisfy, and `AchievementCatalogTests` drives a synthetic run that
/// unlocks every one of them to prove it.
struct Achievement: Identifiable, Sendable {
    enum ID: String, CaseIterable, Codable, Sendable {
        // Getting started
        case firstClear
        case tenClears
        case fiftyClears
        // Speed
        case arcadeSprint
        case arcadeBlitz
        case classicSpeedrun
        // Precision
        case flawless
        case noUndoClassic
        case toolFreeStreak
        // Combos
        case combo8
        case combo12
        // Exploration
        case everyArcadeLayout
        case everyClassicLayout
        case bothModes
        // Score
        case score25k
        case arcadeScore15k
        // Persistence
        case threeDayStreak
        case sevenDayStreak
        case comebackClear
    }

    let id: ID
    let title: String
    /// One-line description of what unlocks it. Shown locked and unlocked.
    let detail: String
    let systemImage: String
    /// Mode this belongs to, or nil when it spans modes.
    let mode: GameMode?
    /// True when this context unlocks the achievement.
    let isSatisfied: @Sendable (AchievementContext) -> Bool
}

/// Everything an achievement rule may inspect: the game that just ended
/// plus the cumulative record.
struct AchievementContext: Sendable {
    let result: GameResult
    /// Completed games (won or not) per mode, including `result`.
    let gamesFinished: [GameMode: Int]
    /// Cleared games per mode, including `result` when it was a win.
    let clears: [GameMode: Int]
    /// Layout IDs cleared at least once, including `result`.
    let layoutsCleared: Set<Layout.ID>
    /// Consecutive calendar days with at least one finished game.
    let dayStreak: Int
    /// Consecutive clears with no tools used, including `result`.
    let toolFreeStreak: Int

    func clears(in mode: GameMode) -> Int { clears[mode] ?? 0 }
    var totalClears: Int { clears.values.reduce(0, +) }
}

enum AchievementCatalog {

    /// Every achievement, in display order.
    static let all: [Achievement] = [

        // MARK: Getting started

        Achievement(
            id: .firstClear,
            title: String(localized: "First Light"),
            detail: String(localized: "Clear your first board."),
            systemImage: "sparkles",
            mode: nil,
            isSatisfied: { $0.result.won && $0.totalClears >= 1 }
        ),
        Achievement(
            id: .tenClears,
            title: String(localized: "Regular"),
            detail: String(localized: "Clear 10 boards."),
            systemImage: "square.stack.3d.up.fill",
            mode: nil,
            isSatisfied: { $0.totalClears >= 10 }
        ),
        Achievement(
            id: .fiftyClears,
            title: String(localized: "Devoted"),
            detail: String(localized: "Clear 50 boards."),
            systemImage: "crown.fill",
            mode: nil,
            isSatisfied: { $0.totalClears >= 50 }
        ),

        // MARK: Speed
        //
        // Arcade boards are 48–72 tiles, so its thresholds are far
        // tighter than Classic's 144.

        Achievement(
            id: .arcadeSprint,
            title: String(localized: "Sprint"),
            detail: String(localized: "Clear any Arcade board in under 3 minutes."),
            systemImage: "hare.fill",
            mode: .arcade,
            isSatisfied: {
                $0.result.won && $0.result.mode == .arcade && $0.result.elapsedSeconds < 180
            }
        ),
        Achievement(
            id: .arcadeBlitz,
            title: String(localized: "Blitz"),
            detail: String(localized: "Clear any Arcade board in under 90 seconds."),
            systemImage: "bolt.fill",
            mode: .arcade,
            isSatisfied: {
                $0.result.won && $0.result.mode == .arcade && $0.result.elapsedSeconds < 90
            }
        ),
        Achievement(
            id: .classicSpeedrun,
            title: String(localized: "Clockwork"),
            detail: String(localized: "Clear a Classic board in under 8 minutes."),
            systemImage: "stopwatch.fill",
            mode: .classic,
            isSatisfied: {
                $0.result.won && $0.result.mode == .classic && $0.result.elapsedSeconds < 480
            }
        ),

        // MARK: Precision

        Achievement(
            id: .flawless,
            title: String(localized: "Flawless"),
            detail: String(localized: "Clear a board without a hint, undo or shuffle."),
            systemImage: "diamond.fill",
            mode: nil,
            isSatisfied: { $0.result.won && $0.result.usedNoTools }
        ),
        Achievement(
            id: .noUndoClassic,
            title: String(localized: "No Second Guesses"),
            detail: String(localized: "Clear a Classic board without a single undo."),
            systemImage: "arrow.uturn.backward.circle",
            mode: .classic,
            isSatisfied: {
                $0.result.won && $0.result.mode == .classic && $0.result.undosUsed == 0
            }
        ),
        Achievement(
            id: .toolFreeStreak,
            title: String(localized: "Purist"),
            detail: String(localized: "Clear 3 boards in a row without using any tools."),
            systemImage: "leaf.fill",
            mode: nil,
            isSatisfied: { $0.toolFreeStreak >= 3 }
        ),

        // MARK: Combos

        Achievement(
            id: .combo8,
            title: String(localized: "On a Roll"),
            detail: String(localized: "Reach an 8x combo."),
            systemImage: "flame.fill",
            mode: nil,
            isSatisfied: { $0.result.bestCombo >= 8 }
        ),
        Achievement(
            id: .combo12,
            title: String(localized: "Unbroken"),
            detail: String(localized: "Reach a 12x combo."),
            systemImage: "flame.circle.fill",
            mode: nil,
            isSatisfied: { $0.result.bestCombo >= 12 }
        ),

        // MARK: Exploration

        Achievement(
            id: .everyArcadeLayout,
            title: String(localized: "Arcade Tour"),
            detail: String(localized: "Clear every Arcade layout at least once."),
            systemImage: "map.fill",
            mode: .arcade,
            isSatisfied: { ctx in
                LayoutCatalog.arcadeLayouts.allSatisfy { ctx.layoutsCleared.contains($0.id) }
            }
        ),
        Achievement(
            id: .everyClassicLayout,
            title: String(localized: "Grand Tour"),
            detail: String(localized: "Clear every Classic layout at least once."),
            systemImage: "globe.asia.australia.fill",
            mode: .classic,
            isSatisfied: { ctx in
                LayoutCatalog.classicLayouts.allSatisfy { ctx.layoutsCleared.contains($0.id) }
            }
        ),
        Achievement(
            id: .bothModes,
            title: String(localized: "Well Rounded"),
            detail: String(localized: "Clear a board in both Classic and Arcade."),
            systemImage: "arrow.triangle.2.circlepath",
            mode: nil,
            isSatisfied: { $0.clears(in: .classic) >= 1 && $0.clears(in: .arcade) >= 1 }
        ),

        // MARK: Score

        Achievement(
            id: .score25k,
            title: String(localized: "High Roller"),
            detail: String(localized: "Score 25,000 in a single Classic game."),
            systemImage: "chart.line.uptrend.xyaxis",
            mode: .classic,
            isSatisfied: { $0.result.mode == .classic && $0.result.score >= 25_000 }
        ),
        Achievement(
            id: .arcadeScore15k,
            title: String(localized: "Arcade Ace"),
            detail: String(localized: "Score 15,000 in a single Arcade game."),
            systemImage: "star.circle.fill",
            mode: .arcade,
            isSatisfied: { $0.result.mode == .arcade && $0.result.score >= 15_000 }
        ),

        // MARK: Persistence

        Achievement(
            id: .threeDayStreak,
            title: String(localized: "Habit"),
            detail: String(localized: "Play on 3 days in a row."),
            systemImage: "calendar",
            mode: nil,
            isSatisfied: { $0.dayStreak >= 3 }
        ),
        Achievement(
            id: .sevenDayStreak,
            title: String(localized: "Ritual"),
            detail: String(localized: "Play on 7 days in a row."),
            systemImage: "calendar.badge.checkmark",
            mode: nil,
            isSatisfied: { $0.dayStreak >= 7 }
        ),
        Achievement(
            id: .comebackClear,
            title: String(localized: "Rescued"),
            detail: String(localized: "Clear a board after shuffling out of a dead end."),
            systemImage: "shuffle",
            mode: nil,
            isSatisfied: { $0.result.won && $0.result.shufflesUsed >= 1 }
        )
    ]

    static func achievement(for id: Achievement.ID) -> Achievement? {
        all.first { $0.id == id }
    }

    /// Achievements belonging to a mode, plus the mode-agnostic ones.
    static func visible(for mode: GameMode) -> [Achievement] {
        all.filter { $0.mode == nil || $0.mode == mode }
    }
}
