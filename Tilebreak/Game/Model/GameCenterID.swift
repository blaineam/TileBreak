import Foundation

/// The bridge between Tilebreak's local model and Game Center's vendor
/// identifiers.
///
/// Every string here MUST exist verbatim in App Store Connect. GameKit
/// fails *silently* when asked to report an identifier the account
/// doesn't know — no throw, no error callback, just nothing happens — so
/// a single typo is indistinguishable from a working integration. Three
/// defences, in order of how early they catch a mistake:
///
///  1. Identifiers come out of exhaustive `switch`es over the model's own
///     enums. Adding an achievement or an Arcade layout without giving it
///     an identifier is a *compile* error, not a runtime no-op.
///  2. `GameCenterIDTests` asserts this file and
///     `AppStore/gamecenter.json` — the spec `rocket gc Tilebreak` pushes
///     to ASC — describe exactly the same set. Code and ASC cannot drift
///     apart without turning the suite red.
///  3. Identifiers are namespaced by mode, so an Arcade result is
///     structurally incapable of addressing a Classic board.
///
/// Game Center is a *mirror*, never the source of truth: `AchievementStore`
/// owns unlock state and `PersistenceStore` owns high scores. A player who
/// declines Game Center loses nothing but the online standings.
enum GameCenterID {

    /// What a leaderboard ranks.
    enum Metric: String, CaseIterable, Sendable {
        case score = "best_score"
        case time  = "best_time"
        case combo = "best_combo"
    }

    // MARK: - Achievements

    /// Vendor identifier for an achievement.
    ///
    /// Spelled out rather than derived from `rawValue` by string
    /// munging: a camelCase→snake_case transform would silently follow a
    /// Swift-side rename and desync from ASC, where the identifier is
    /// immutable once created.
    static func achievement(_ id: Achievement.ID) -> String {
        let suffix: String
        switch id {
        case .firstClear:         suffix = "first_clear"
        case .tenClears:          suffix = "ten_clears"
        case .fiftyClears:        suffix = "fifty_clears"
        case .arcadeSprint:       suffix = "arcade_sprint"
        case .arcadeBlitz:        suffix = "arcade_blitz"
        case .classicSpeedrun:    suffix = "classic_speedrun"
        case .flawless:           suffix = "flawless"
        case .noUndoClassic:      suffix = "no_undo_classic"
        case .toolFreeStreak:     suffix = "tool_free_streak"
        case .combo8:             suffix = "combo_8"
        case .combo12:            suffix = "combo_12"
        case .everyArcadeLayout:  suffix = "every_arcade_layout"
        case .everyClassicLayout: suffix = "every_classic_layout"
        case .bothModes:          suffix = "both_modes"
        case .score25k:           suffix = "score_25k"
        case .arcadeScore15k:     suffix = "arcade_score_15k"
        case .threeDayStreak:     suffix = "three_day_streak"
        case .sevenDayStreak:     suffix = "seven_day_streak"
        case .comebackClear:      suffix = "comeback_clear"
        }
        return "tilebreak.achievement.\(suffix)"
    }

    /// Every achievement identifier, in catalog order.
    static var allAchievements: [String] {
        AchievementCatalog.all.map { achievement($0.id) }
    }

    // MARK: - Leaderboards

    /// Vendor identifier for a leaderboard, or nil when this combination
    /// isn't ranked.
    ///
    /// **Classic** boards are all 144 tiles, so every Classic layout is
    /// directly comparable and they share one set of boards. Those are
    /// the three original `tilebreak.*` identifiers — Arcade didn't exist
    /// when they were created, so everything already on them is a Classic
    /// score. Reusing them keeps every existing player's history intact
    /// instead of orphaning it behind a new identifier.
    ///
    /// **Arcade** layouts run 48–72 tiles (Bridge 48, Kite 52, Lantern
    /// 60, Blossom 72). Time and score both scale with tile count, so one
    /// shared Arcade board would just rank Bridge above everything else
    /// forever. Each Arcade layout therefore gets its own boards.
    ///
    /// Combo is Classic-only: the combo ceiling is a function of how many
    /// tiles are free at once, which a 48-tile board structurally caps far
    /// below a 144-tile one. Per-layout Arcade combo boards would be four
    /// more boards measuring mostly the layout. Combo milestones are
    /// covered by the `combo8` / `combo12` achievements instead.
    static func leaderboard(mode: GameMode,
                            layoutId: Layout.ID,
                            metric: Metric) -> String? {
        switch mode {
        case .classic:
            // Every Classic layout shares one comparable board set.
            return "tilebreak.\(metric.rawValue)"

        case .arcade:
            guard let slug = arcadeSlug(layoutId) else { return nil }
            switch metric {
            case .score, .time:
                return "tilebreak.arcade.\(slug).\(metric.rawValue)"
            case .combo:
                // Not ranked per Arcade layout — see doc comment.
                return nil
            }
        }
    }

    /// Slug for a concrete Arcade layout.
    ///
    /// Returns nil for the `.arcadeRandom` selector and for every Classic
    /// layout. `GameState` resolves a random selector to a concrete
    /// layout before play begins, so a finished game never carries a
    /// selector — but a nil here degrades to "don't submit" rather than
    /// posting to a fabricated identifier.
    private static func arcadeSlug(_ layoutId: Layout.ID) -> String? {
        switch layoutId {
        case .blossom: return "blossom"
        case .lantern: return "lantern"
        case .bridge:  return "bridge"
        case .kite:    return "kite"
        case .random, .arcadeRandom,
             .garden, .pyramid, .turtle, .cross, .diamond, .tower, .bricks:
            return nil
        }
    }

    /// Every leaderboard identifier the app can submit to.
    static var allLeaderboards: [String] {
        var ids: [String] = []
        for metric in Metric.allCases {
            if let id = leaderboard(mode: .classic, layoutId: .garden, metric: metric) {
                ids.append(id)
            }
        }
        for layout in LayoutCatalog.arcadeLayouts {
            for metric in Metric.allCases {
                if let id = leaderboard(mode: .arcade, layoutId: layout.id, metric: metric) {
                    ids.append(id)
                }
            }
        }
        return ids
    }

    /// The leaderboards a single finished game should report to, paired
    /// with the value to post.
    ///
    /// Time is only ever reported for a *win*: a board that deadlocked at
    /// 40 seconds is not a 40-second clear, and posting it would put an
    /// unbeatable bogus entry at the top of the fastest-clear board.
    /// Score and combo stand on their own either way.
    static func submissions(for result: GameResult) -> [(id: String, value: Int)] {
        var out: [(String, Int)] = []

        if let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .score) {
            out.append((id, result.score))
        }
        if let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .combo) {
            out.append((id, max(1, result.bestCombo)))
        }
        if result.won,
           let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .time) {
            // Centiseconds — the unit an ELAPSED_TIME_CENTISECOND
            // leaderboard is configured to format in ASC.
            out.append((id, max(0, Int(result.elapsedSeconds * 100))))
        }
        return out
    }
}
