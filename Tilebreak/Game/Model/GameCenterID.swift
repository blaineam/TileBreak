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

    /// The board size Arcade results are normalised to. See
    /// ``adjust(_:tiles:)``.
    ///
    /// 72 is the middle of the Arcade range and the size of `blossom`,
    /// so an adjusted number stays in the same ballpark as a raw one and
    /// doesn't read as a made-up unit to the player.
    static let arcadeReferenceTiles = 72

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
    /// **Arcade** shares one board set too, which it did not always do.
    ///
    /// The original scheme gave every Arcade layout its own score and
    /// time boards. The reasoning was sound as far as it went: score and
    /// time both grow with tile count, so posting a 24-tile Pebble clear
    /// and an 84-tile Mosaic clear to the same raw board ranks Pebble
    /// first permanently, and that is a structural bug rather than a
    /// close-run competition. But the fix doesn't scale — it cost two
    /// boards per layout, and at sixteen Arcade layouts that is
    /// thirty-two boards nobody wants to scroll, each with a handful of
    /// entries.
    ///
    /// The observation that makes one shared board work: a game is a
    /// sequence of pair removals, and *both* metrics are very nearly
    /// linear in the number of pairs. Score accrues per match; time
    /// accrues per match. So dividing out the board size — see
    /// ``adjust(_:tiles:)`` — makes a 24-tile clear and an 84-tile clear
    /// directly comparable, and the layout stops being the thing the
    /// board measures. Two boards for all of Arcade, however many
    /// layouts it grows to.
    ///
    /// Combo is Classic-only. The combo ceiling is a function of how many
    /// tiles are free at once, which a small board structurally caps far
    /// below a 144-tile one, and unlike score and time that relationship
    /// isn't linear in anything we can divide out honestly. Combo
    /// milestones are covered by the `combo8` / `combo12` achievements
    /// instead.
    static func leaderboard(mode: GameMode,
                            layoutId: Layout.ID,
                            metric: Metric) -> String? {
        switch mode {
        case .classic:
            // Every Classic layout shares one comparable board set.
            return "tilebreak.\(metric.rawValue)"

        case .arcade:
            // Guard against a random *selector* leaking through: a
            // finished game always carries the concrete layout it was
            // resolved to, and declining is better than posting a game
            // that never really happened on a named board.
            guard LayoutCatalog.mode(for: layoutId) == .arcade,
                  layoutId != .arcadeRandom else { return nil }
            switch metric {
            case .score, .time:
                // One board per metric for all of Arcade — the value is
                // size-adjusted, not raw.
                return "tilebreak.arcade.\(metric.rawValue)"
            case .combo:
                // Not ranked in Arcade — see doc comment.
                return nil
            }
        }
    }

    /// Arcade's third board: how many distinct Arcade layouts a player
    /// has cleared. Not derived from a single game, so it isn't part of
    /// ``Metric``.
    ///
    /// This is what makes a large layout catalog a feature rather than a
    /// menu. It's also the only Arcade board that is *inherently* fair
    /// across tile counts, because tile count doesn't enter into it.
    static let arcadeLayoutsClearedBoard = "tilebreak.arcade.layouts_cleared"

    /// Normalises a size-dependent value to ``arcadeReferenceTiles``.
    ///
    /// Both directions matter. A 24-tile Pebble clear is scaled *up*
    /// (its score and its time are each multiplied by 72/24), and an
    /// 84-tile Mosaic clear is scaled *down*. After the adjustment the
    /// question a board answers is "how well did you play per tile",
    /// which is the same question for every layout.
    ///
    /// Returns nil for a non-positive tile count rather than dividing by
    /// zero — a result that claims a zero-tile board is corrupt, and
    /// silently posting a garbage value is worse than posting nothing.
    static func adjust(_ value: Int, tiles: Int) -> Int? {
        guard tiles > 0, value >= 0 else { return nil }
        return Int((Double(value) * Double(arcadeReferenceTiles) / Double(tiles)).rounded())
    }

    /// Every leaderboard identifier the app can submit to.
    static var allLeaderboards: [String] {
        var ids: [String] = []
        for metric in Metric.allCases {
            if let id = leaderboard(mode: .classic, layoutId: .garden, metric: metric) {
                ids.append(id)
            }
        }
        // Arcade's boards are shared, so one representative layout
        // enumerates them all. Iterating every layout would just append
        // the same two identifiers sixteen times.
        if let first = LayoutCatalog.arcadeLayouts.first {
            for metric in Metric.allCases {
                if let id = leaderboard(mode: .arcade, layoutId: first.id, metric: metric) {
                    ids.append(id)
                }
            }
        }
        ids.append(arcadeLayoutsClearedBoard)
        return ids
    }

    /// The leaderboards a single finished game should report to, paired
    /// with the value to post.
    ///
    /// Time is only ever reported for a *win*: a board that deadlocked at
    /// 40 seconds is not a 40-second clear, and posting it would put an
    /// unbeatable bogus entry at the top of the fastest-clear board.
    /// Score and combo stand on their own either way.
    ///
    /// `arcadeLayoutsCleared` is the count of distinct Arcade layouts the
    /// player has ever cleared, which only ``AchievementProgress`` knows.
    /// Passing nil simply omits that board.
    static func submissions(for result: GameResult,
                            arcadeLayoutsCleared: Int? = nil) -> [(id: String, value: Int)] {
        var out: [(String, Int)] = []
        let isArcade = result.mode == .arcade

        // Arcade posts size-adjusted values; Classic posts raw ones (all
        // Classic boards are 144 tiles, so there is nothing to adjust).
        func value(_ raw: Int) -> Int? {
            isArcade ? adjust(raw, tiles: result.startingTileCount) : raw
        }

        if let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .score),
           let v = value(result.score) {
            out.append((id, v))
        }
        if let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .combo) {
            out.append((id, max(1, result.bestCombo)))
        }
        if result.won,
           let id = leaderboard(mode: result.mode, layoutId: result.layoutId, metric: .time),
           // Centiseconds — the unit an ELAPSED_TIME_CENTISECOND
           // leaderboard is configured to format in ASC.
           let v = value(max(0, Int(result.elapsedSeconds * 100))) {
            out.append((id, v))
        }
        if isArcade, let cleared = arcadeLayoutsCleared, cleared > 0 {
            out.append((arcadeLayoutsClearedBoard, cleared))
        }
        return out
    }
}
