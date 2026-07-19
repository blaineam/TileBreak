import XCTest
@testable import Tilebreak

/// Guards the one failure mode Game Center gives you no feedback on.
///
/// `GKAchievement.report` and `GKLeaderboard.submitScore` do not fail
/// loudly when handed an identifier App Store Connect has never heard of
/// — the call succeeds and nothing happens. A typo therefore ships as a
/// feature that appears to work and silently does nothing for every
/// player.
///
/// So the identifiers in `GameCenterID` and the identifiers in
/// `AppStore/gamecenter.json` (the spec `rocket gc Tilebreak` pushes to
/// ASC) are diffed here, in both directions. If either side gains,
/// loses, or renames an entry without the other following, the suite
/// goes red before anyone ships it.
final class GameCenterIDTests: XCTestCase {

    // MARK: - Loading the ASC spec

    private struct Spec: Decodable {
        struct Leaderboard: Decodable {
            let id: String
            let referenceName: String
            let name: String
            let formatter: String
            let sort: String
        }
        struct Achievement: Decodable {
            let id: String
            let referenceName: String
            let name: String
            let points: Int
            let description: String
        }
        let leaderboards: [Leaderboard]
        let achievements: [Achievement]
    }

    /// Reads `AppStore/gamecenter.json` from the source tree.
    ///
    /// Located relative to `#filePath` rather than a test-bundle
    /// resource on purpose: the point is to check the *file rocket
    /// actually uploads*, so copying it into the bundle would let the
    /// copy drift from the original and defeat the test.
    private func loadSpec(file: StaticString = #filePath,
                          line: UInt = #line) throws -> Spec {
        let specURL = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent()      // TilebreakTests/
            .deletingLastPathComponent()      // repo root
            .appendingPathComponent("AppStore/gamecenter.json")
        let data = try Data(contentsOf: specURL)
        return try JSONDecoder().decode(Spec.self, from: data)
    }

    // MARK: - Achievements

    func test_everyAchievementHasAUniqueIdentifier() {
        let ids = Achievement.ID.allCases.map { GameCenterID.achievement($0) }
        XCTAssertEqual(Set(ids).count, ids.count,
                       "Two achievements share a Game Center identifier — "
                       + "one would overwrite the other's unlock.")
    }

    func test_achievementIdentifiersMatchAppStoreConnectSpec() throws {
        let spec = try loadSpec()
        let inCode = Set(Achievement.ID.allCases.map { GameCenterID.achievement($0) })
        let inSpec = Set(spec.achievements.map(\.id))

        XCTAssertEqual(
            inCode, inSpec,
            """
            Achievement identifiers drifted between code and ASC spec.
            Only in code: \(inCode.subtracting(inSpec).sorted())
            Only in spec: \(inSpec.subtracting(inCode).sorted())
            """
        )
    }

    /// The catalog is the app's list of achievements; the spec is ASC's.
    /// Same count means neither side has a stray extra.
    func test_achievementCountMatchesCatalog() throws {
        let spec = try loadSpec()
        XCTAssertEqual(spec.achievements.count, AchievementCatalog.all.count)
        XCTAssertEqual(spec.achievements.count, Achievement.ID.allCases.count)
    }

    /// Apple caps the total achievement points an app may award at 1000.
    /// Exceeding it is rejected at ASC submission, long after the code
    /// looks fine.
    func test_achievementPointsStayWithinApplesBudget() throws {
        let spec = try loadSpec()
        let total = spec.achievements.reduce(0) { $0 + $1.points }
        XCTAssertLessThanOrEqual(total, 1000,
                                 "Game Center allows at most 1000 achievement "
                                 + "points per app; spec totals \(total).")
        XCTAssertTrue(spec.achievements.allSatisfy { $0.points > 0 })
    }

    /// The player-facing description in ASC should say the same thing as
    /// the in-app one, or the two surfaces disagree about how to unlock.
    func test_specDescriptionsMatchCatalogDetail() throws {
        let spec = try loadSpec()
        let byID = Dictionary(uniqueKeysWithValues: spec.achievements.map { ($0.id, $0) })
        for achievement in AchievementCatalog.all {
            let id = GameCenterID.achievement(achievement.id)
            guard let entry = byID[id] else {
                XCTFail("no ASC spec entry for \(id)")
                continue
            }
            XCTAssertEqual(entry.description, achievement.detail,
                           "ASC description for \(id) differs from in-app detail")
            XCTAssertEqual(entry.name, achievement.title,
                           "ASC name for \(id) differs from in-app title")
        }
    }

    // MARK: - Leaderboards

    func test_leaderboardIdentifiersMatchAppStoreConnectSpec() throws {
        let spec = try loadSpec()
        let inCode = Set(GameCenterID.allLeaderboards)
        let inSpec = Set(spec.leaderboards.map(\.id))

        XCTAssertEqual(
            inCode, inSpec,
            """
            Leaderboard identifiers drifted between code and ASC spec.
            Only in code: \(inCode.subtracting(inSpec).sorted())
            Only in spec: \(inSpec.subtracting(inCode).sorted())
            """
        )
    }

    /// A time board must sort ascending and use the centisecond
    /// formatter the app submits in; a score board must sort descending.
    /// Getting this backwards ranks the *worst* player first, which no
    /// unit of the app itself can detect.
    func test_leaderboardSortAndFormatterSuitTheirMetric() throws {
        let spec = try loadSpec()
        for board in spec.leaderboards {
            if board.id.hasSuffix(GameCenterID.Metric.time.rawValue) {
                XCTAssertEqual(board.sort, "ASC",
                               "\(board.id): fastest time must rank ascending")
                XCTAssertEqual(board.formatter, "ELAPSED_TIME_CENTISECOND",
                               "\(board.id): app submits centiseconds")
            } else {
                XCTAssertEqual(board.sort, "DESC",
                               "\(board.id): higher is better")
                XCTAssertEqual(board.formatter, "INTEGER")
            }
        }
    }

    /// Classic layouts are all 144 tiles, so they share one board set.
    func test_everyClassicLayoutSharesTheClassicBoards() {
        for layout in LayoutCatalog.classicLayouts {
            XCTAssertEqual(
                GameCenterID.leaderboard(mode: .classic, layoutId: layout.id, metric: .score),
                "tilebreak.best_score"
            )
            XCTAssertEqual(
                GameCenterID.leaderboard(mode: .classic, layoutId: layout.id, metric: .time),
                "tilebreak.best_time"
            )
            XCTAssertEqual(
                GameCenterID.leaderboard(mode: .classic, layoutId: layout.id, metric: .combo),
                "tilebreak.best_combo"
            )
        }
    }

    /// Arcade layouts range 48–72 tiles, so each needs its own boards —
    /// otherwise the smallest layout wins the mode permanently.
    func test_everyArcadeLayoutHasItsOwnScoreAndTimeBoards() {
        var seen = Set<String>()
        for layout in LayoutCatalog.arcadeLayouts {
            let score = GameCenterID.leaderboard(mode: .arcade, layoutId: layout.id, metric: .score)
            let time  = GameCenterID.leaderboard(mode: .arcade, layoutId: layout.id, metric: .time)
            XCTAssertNotNil(score, "\(layout.id) has no Arcade score board")
            XCTAssertNotNil(time, "\(layout.id) has no Arcade time board")
            // Distinct from every other layout's, and from Classic's.
            XCTAssertTrue(seen.insert(score!).inserted, "\(score!) is shared between layouts")
            XCTAssertTrue(seen.insert(time!).inserted, "\(time!) is shared between layouts")
            XCTAssertFalse(score!.hasPrefix("tilebreak.best_"))
        }
    }

    /// Combo is deliberately Classic-only — see GameCenterID's doc.
    func test_arcadeHasNoComboBoards() {
        for layout in LayoutCatalog.arcadeLayouts {
            XCTAssertNil(
                GameCenterID.leaderboard(mode: .arcade, layoutId: layout.id, metric: .combo)
            )
        }
    }

    /// Arcade and Classic identifiers must be disjoint, or a 60-tile
    /// clear could outrank a 144-tile one on the same board — the exact
    /// mixing the per-mode score separation exists to prevent.
    func test_arcadeAndClassicBoardsNeverOverlap() {
        let classic = Set(GameCenterID.Metric.allCases.compactMap {
            GameCenterID.leaderboard(mode: .classic, layoutId: .garden, metric: $0)
        })
        let arcade = Set(LayoutCatalog.arcadeLayouts.flatMap { layout in
            GameCenterID.Metric.allCases.compactMap {
                GameCenterID.leaderboard(mode: .arcade, layoutId: layout.id, metric: $0)
            }
        })
        XCTAssertTrue(classic.isDisjoint(with: arcade))
    }

    // MARK: - What a finished game reports

    private func result(mode: GameMode,
                        layout: Layout.ID,
                        won: Bool,
                        score: Int = 5_000,
                        seconds: TimeInterval = 120,
                        combo: Int = 4) -> GameResult {
        GameResult(mode: mode, layoutId: layout, won: won, score: score,
                   elapsedSeconds: seconds, bestCombo: combo, matches: 30,
                   undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                   startingTileCount: LayoutCatalog.layout(for: layout).tileCount)
    }

    func test_classicWinReportsScoreComboAndTime() {
        let subs = GameCenterID.submissions(for: result(mode: .classic, layout: .garden, won: true))
        let byID = Dictionary(uniqueKeysWithValues: subs.map { ($0.id, $0.value) })
        XCTAssertEqual(byID["tilebreak.best_score"], 5_000)
        XCTAssertEqual(byID["tilebreak.best_combo"], 4)
        XCTAssertEqual(byID["tilebreak.best_time"], 12_000)   // 120s → centiseconds
    }

    /// A board that deadlocked at 40 seconds is not a 40-second clear.
    /// Posting it would park an unbeatable bogus entry atop the
    /// fastest-clear board, and no later legitimate run could displace it.
    func test_aLossNeverReportsATime() {
        let subs = GameCenterID.submissions(
            for: result(mode: .classic, layout: .garden, won: false, seconds: 40)
        )
        XCTAssertFalse(subs.contains { $0.id.hasSuffix("best_time") })
        // Score and combo still stand on their own.
        XCTAssertTrue(subs.contains { $0.id == "tilebreak.best_score" })
    }

    func test_arcadeWinReportsOnlyThatLayoutsBoards() {
        let subs = GameCenterID.submissions(for: result(mode: .arcade, layout: .bridge, won: true))
        let ids = subs.map(\.id)
        XCTAssertEqual(Set(ids), [
            "tilebreak.arcade.bridge.best_score",
            "tilebreak.arcade.bridge.best_time"
        ])
        // Never touches Classic's boards, and never another Arcade layout's.
        XCTAssertFalse(ids.contains { $0.hasPrefix("tilebreak.best_") })
        XCTAssertFalse(ids.contains { $0.contains("blossom") })
    }

    /// Every submission must address a board that exists in ASC.
    func test_everySubmittableBoardExistsInTheSpec() throws {
        let spec = try loadSpec()
        let known = Set(spec.leaderboards.map(\.id))
        for mode in GameMode.allCases {
            for layout in mode.layouts {
                for won in [true, false] {
                    for sub in GameCenterID.submissions(
                        for: result(mode: mode, layout: layout.id, won: won)
                    ) {
                        XCTAssertTrue(known.contains(sub.id),
                                      "\(sub.id) is submitted by the app but absent from ASC spec")
                    }
                }
            }
        }
    }

    /// Regression: an Arcade result must never produce a Classic board
    /// id by any route. The "Challenge a friend" flow used to submit
    /// through a Classic-only convenience regardless of mode, so an
    /// Arcade win posted a 48-72 tile score to the 144-tile Classic
    /// leaderboard — permanently, and invisibly.
    func test_noArcadeResultCanEverAddressAClassicBoard() {
        let classicBoards: Set<String> = [
            "tilebreak.best_score", "tilebreak.best_time", "tilebreak.best_combo"
        ]
        for layout in LayoutCatalog.arcadeLayouts {
            for won in [true, false] {
                let ids = GameCenterID.submissions(
                    for: result(mode: .arcade, layout: layout.id, won: won)
                ).map(\.id)
                XCTAssertTrue(
                    Set(ids).isDisjoint(with: classicBoards),
                    "Arcade layout \(layout.id) reached a Classic board: \(ids)"
                )
            }
        }
    }

    /// The random selectors are resolved to a concrete layout before play
    /// starts, so a result should never carry one — but if one ever leaks
    /// through, the mapping must decline rather than invent an identifier
    /// like `tilebreak.arcade.<nil>.best_score`.
    func test_randomSelectorsYieldNoArcadeBoard() {
        for selector in [Layout.ID.random, .arcadeRandom] {
            for metric in GameCenterID.Metric.allCases {
                XCTAssertNil(
                    GameCenterID.leaderboard(mode: .arcade, layoutId: selector, metric: metric)
                )
            }
        }
    }

    // MARK: - Declining Game Center

    /// The whole point of keeping Game Center a mirror: a player who
    /// never signs in still gets the full local achievement experience.
    /// This exercises the achievement pipeline with no Game Center in the
    /// picture at all — `GameCenterService` is never consulted by
    /// `AchievementProgress`, which is what makes the decline path safe.
    func test_achievementsUnlockWithoutGameCenter() {
        var progress = AchievementProgress()
        let unlocked = progress.record(
            result(mode: .classic, layout: .garden, won: true, score: 30_000, combo: 12)
        )
        XCTAssertFalse(unlocked.isEmpty, "local unlocks must not depend on Game Center")
        XCTAssertTrue(progress.isUnlocked(.firstClear))
        XCTAssertTrue(progress.isUnlocked(.score25k))
        XCTAssertTrue(progress.isUnlocked(.combo12))
    }
}
