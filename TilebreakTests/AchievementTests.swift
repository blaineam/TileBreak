import XCTest
@testable import Tilebreak

@MainActor
final class AchievementTests: XCTestCase {

    private func result(mode: GameMode = .classic,
                        layout: Layout.ID = .garden,
                        won: Bool = true,
                        score: Int = 1_000,
                        seconds: TimeInterval = 600,
                        combo: Int = 3,
                        undos: Int = 1,
                        hints: Int = 1,
                        shuffles: Int = 0,
                        at date: Date = Date()) -> GameResult {
        GameResult(mode: mode, layoutId: layout, won: won, score: score,
                   elapsedSeconds: seconds, bestCombo: combo,
                   matches: 72, undosUsed: undos, hintsUsed: hints,
                   shufflesUsed: shuffles,
                   startingTileCount: LayoutCatalog.layout(for: layout).tileCount,
                   finishedAt: date)
    }

    // MARK: - Catalog integrity

    func test_catalogHasNoDuplicateIDs() {
        let ids = AchievementCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func test_everyIDCaseIsInTheCatalog() {
        for id in Achievement.ID.allCases {
            XCTAssertNotNil(AchievementCatalog.achievement(for: id),
                            "\(id.rawValue) has no catalog entry")
        }
    }

    func test_everyAchievementHasTitleAndDetail() {
        for a in AchievementCatalog.all {
            XCTAssertFalse(a.title.isEmpty)
            XCTAssertFalse(a.detail.isEmpty)
            XCTAssertFalse(a.systemImage.isEmpty)
        }
    }

    /// The load-bearing test: drive a synthetic career that plausibly
    /// exercises every rule, and assert nothing is left locked. An
    /// achievement whose trigger can never fire fails here.
    func test_everyAchievementIsAttainable() {
        var progress = AchievementProgress()
        let cal = Calendar(identifier: .gregorian)
        var day = Date(timeIntervalSince1970: 1_700_000_000)
        func advanceDay() { day = day.addingTimeInterval(86_400) }

        // Seven consecutive days of play -> both streak achievements.
        for _ in 0..<7 {
            _ = progress.record(result(at: day), calendar: cal)
            advanceDay()
        }

        // Clear every Classic layout, tool-free and fast, with big
        // combos and a big score.
        for layout in LayoutCatalog.classicLayouts {
            _ = progress.record(
                result(mode: .classic, layout: layout.id, score: 30_000,
                       seconds: 400, combo: 14, undos: 0, hints: 0, at: day),
                calendar: cal
            )
        }

        // Clear every Arcade layout, fast and tool-free.
        for layout in LayoutCatalog.arcadeLayouts {
            _ = progress.record(
                result(mode: .arcade, layout: layout.id, score: 16_000,
                       seconds: 80, combo: 9, undos: 0, hints: 0, at: day),
                calendar: cal
            )
        }

        // A clear that needed a rescue shuffle.
        _ = progress.record(result(shuffles: 2, at: day), calendar: cal)

        // Enough clears to pass the 50-game milestone.
        for _ in 0..<50 {
            _ = progress.record(result(at: day), calendar: cal)
        }

        let locked = Achievement.ID.allCases.filter { !progress.isUnlocked($0) }
        XCTAssertTrue(locked.isEmpty,
                      "Unreachable achievements: \(locked.map(\.rawValue).joined(separator: ", "))")
    }

    // MARK: - Individual rules

    func test_firstClearUnlocksOnlyOnAWin() {
        var progress = AchievementProgress()
        _ = progress.record(result(won: false))
        XCTAssertFalse(progress.isUnlocked(.firstClear))

        _ = progress.record(result(won: true))
        XCTAssertTrue(progress.isUnlocked(.firstClear))
    }

    func test_achievementsAreReportedOnceOnly() {
        var progress = AchievementProgress()
        let first = progress.record(result(won: true))
        XCTAssertTrue(first.contains { $0.id == .firstClear })

        let second = progress.record(result(won: true))
        XCTAssertFalse(second.contains { $0.id == .firstClear },
                       "An already-unlocked achievement must not be announced again")
    }

    func test_flawlessRequiresNoTools() {
        var progress = AchievementProgress()
        _ = progress.record(result(undos: 0, hints: 1, shuffles: 0))
        XCTAssertFalse(progress.isUnlocked(.flawless), "A hint disqualifies a flawless run")

        _ = progress.record(result(undos: 0, hints: 0, shuffles: 0))
        XCTAssertTrue(progress.isUnlocked(.flawless))
    }

    func test_toolFreeStreakResetsOnToolUse() {
        var progress = AchievementProgress()
        _ = progress.record(result(undos: 0, hints: 0))
        _ = progress.record(result(undos: 0, hints: 0))
        _ = progress.record(result(undos: 1, hints: 0))   // breaks the run
        XCTAssertFalse(progress.isUnlocked(.toolFreeStreak))

        for _ in 0..<3 { _ = progress.record(result(undos: 0, hints: 0)) }
        XCTAssertTrue(progress.isUnlocked(.toolFreeStreak))
    }

    func test_toolFreeStreakBreaksOnALoss() {
        var progress = AchievementProgress()
        _ = progress.record(result(undos: 0, hints: 0))
        _ = progress.record(result(won: false, undos: 0, hints: 0))
        _ = progress.record(result(undos: 0, hints: 0))
        _ = progress.record(result(undos: 0, hints: 0))
        XCTAssertFalse(progress.isUnlocked(.toolFreeStreak),
                       "A dead end should break a tool-free run")
    }

    func test_modeSpecificSpeedRulesDoNotCrossOver() {
        var progress = AchievementProgress()
        // A 100-second Classic clear is fast, but Arcade's rules must
        // not fire for a Classic game.
        _ = progress.record(result(mode: .classic, seconds: 80))
        XCTAssertFalse(progress.isUnlocked(.arcadeSprint))
        XCTAssertFalse(progress.isUnlocked(.arcadeBlitz))
        XCTAssertTrue(progress.isUnlocked(.classicSpeedrun))
    }

    func test_arcadeScoreRuleDoesNotFireForClassic() {
        var progress = AchievementProgress()
        _ = progress.record(result(mode: .classic, score: 20_000))
        XCTAssertFalse(progress.isUnlocked(.arcadeScore15k))
        XCTAssertFalse(progress.isUnlocked(.score25k), "25k Classic threshold not yet met")

        _ = progress.record(result(mode: .classic, score: 26_000))
        XCTAssertTrue(progress.isUnlocked(.score25k))
    }

    func test_bothModesRequiresAClearInEach() {
        var progress = AchievementProgress()
        _ = progress.record(result(mode: .classic))
        XCTAssertFalse(progress.isUnlocked(.bothModes))

        _ = progress.record(result(mode: .arcade, layout: .blossom))
        XCTAssertTrue(progress.isUnlocked(.bothModes))
    }

    func test_everyArcadeLayoutNeedsAllOfThem() {
        var progress = AchievementProgress()
        for layout in LayoutCatalog.arcadeLayouts.dropLast() {
            _ = progress.record(result(mode: .arcade, layout: layout.id))
        }
        XCTAssertFalse(progress.isUnlocked(.everyArcadeLayout))

        _ = progress.record(
            result(mode: .arcade, layout: LayoutCatalog.arcadeLayouts.last!.id)
        )
        XCTAssertTrue(progress.isUnlocked(.everyArcadeLayout))
    }

    // MARK: - Day streak

    func test_dayStreakCountsConsecutiveDaysOnly() {
        var progress = AchievementProgress()
        let cal = Calendar(identifier: .gregorian)
        var day = Date(timeIntervalSince1970: 1_700_000_000)

        for _ in 0..<3 {
            _ = progress.record(result(at: day), calendar: cal)
            day = day.addingTimeInterval(86_400)
        }
        XCTAssertTrue(progress.isUnlocked(.threeDayStreak))
        XCTAssertEqual(progress.dayStreak, 3)

        // Skip two days — streak restarts.
        day = day.addingTimeInterval(86_400 * 3)
        _ = progress.record(result(at: day), calendar: cal)
        XCTAssertEqual(progress.dayStreak, 1)
    }

    func test_multipleGamesSameDayDoNotInflateStreak() {
        var progress = AchievementProgress()
        let cal = Calendar(identifier: .gregorian)
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        for _ in 0..<5 {
            _ = progress.record(result(at: day.addingTimeInterval(600)), calendar: cal)
        }
        XCTAssertEqual(progress.dayStreak, 1)
        XCTAssertFalse(progress.isUnlocked(.threeDayStreak))
    }

    // MARK: - Persistence

    func test_progressRoundTripsThroughJSON() throws {
        var progress = AchievementProgress()
        _ = progress.record(result(undos: 0, hints: 0, shuffles: 0))

        let data = try JSONEncoder().encode(progress)
        let decoded = try JSONDecoder().decode(AchievementProgress.self, from: data)

        XCTAssertEqual(decoded.unlockedCount, progress.unlockedCount)
        XCTAssertTrue(decoded.isUnlocked(.firstClear))
        XCTAssertTrue(decoded.isUnlocked(.flawless))
        XCTAssertEqual(decoded.layoutsCleared, progress.layoutsCleared)
    }

    func test_gameStateProducesAUsableResult() {
        let game = GameState(layout: LayoutCatalog.bridge, rules: .american)
        let r = game.result()
        XCTAssertEqual(r.mode, .arcade)
        XCTAssertEqual(r.startingTileCount, LayoutCatalog.bridge.tileCount)
        XCTAssertFalse(r.won)
        XCTAssertTrue(r.usedNoTools)
    }
}
