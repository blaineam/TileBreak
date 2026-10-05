import XCTest
@testable import Tilebreak

/// The bookkeeping `GameView` runs when a board is cleared: the bests
/// shown on the end screen, the high-score rank, and the Arcade
/// layouts-cleared count sent to Game Center.
@MainActor
final class GameEndRecorderTests: XCTestCase {

    private func result(_ layout: Layout.ID, won: Bool = true, score: Int,
                        seconds: TimeInterval = 300, combo: Int = 3) -> GameResult {
        let l = LayoutCatalog.layout(for: layout)
        return GameResult(mode: l.mode, layoutId: layout, won: won, score: score,
                          elapsedSeconds: seconds, bestCombo: combo,
                          matches: l.tileCount / 2, undosUsed: 0, hintsUsed: 0,
                          shufflesUsed: 0, startingTileCount: l.tileCount)
    }

    private func entry(_ layout: Layout.ID, score: Int, seconds: TimeInterval = 300,
                       combo: Int = 3) -> HighScoreEntry {
        HighScoreEntry(layoutId: layout, score: score, elapsedSeconds: seconds,
                       bestCombo: combo, matches: 10)
    }

    func test_firstClearOfALayout_hasNoPreviousBests_andRanksFirst() {
        var list = HighScoreList()
        let record = GameEndRecorder.recordHighScore(result(.garden, score: 4_000),
                                                     into: &list,
                                                     achievements: AchievementProgress())
        XCTAssertEqual(record.previousBests, EndOverlay.PreviousBests(score: nil, time: nil, combo: nil))
        XCTAssertEqual(record.rank, 1)
        XCTAssertEqual(list.entries(for: .garden).map(\.score), [4_000])
        XCTAssertEqual(list.entries(for: .garden).first?.mode, .classic)
    }

    /// The end screen compares this game with the record it was chasing,
    /// so the bests must be read *before* the new game is inserted —
    /// otherwise a new record would be compared with itself.
    func test_previousBests_areTheStandingRecords_notTheNewGame() {
        var list = HighScoreList()
        let oldScore = entry(.garden, score: 5_000, seconds: 400, combo: 2)
        let oldTime = entry(.garden, score: 3_000, seconds: 250, combo: 3)
        let oldCombo = entry(.garden, score: 2_000, seconds: 500, combo: 7)
        for e in [oldScore, oldTime, oldCombo] { _ = list.insert(e) }

        let record = GameEndRecorder.recordHighScore(
            result(.garden, score: 9_000, seconds: 200, combo: 9),
            into: &list, achievements: AchievementProgress())

        XCTAssertEqual(record.previousBests.score, oldScore)
        XCTAssertEqual(record.previousBests.time, oldTime)
        XCTAssertEqual(record.previousBests.combo, oldCombo)
        XCTAssertEqual(record.rank, 1)
        XCTAssertEqual(list.bestEntry(for: .garden)?.score, 9_000, "the new game is inserted")
        XCTAssertEqual(list.bestTimeEntry(for: .garden)?.elapsedSeconds, 200)
    }

    func test_bestsAreReadPerLayout() {
        var list = HighScoreList()
        _ = list.insert(entry(.turtle, score: 99_000))
        let record = GameEndRecorder.recordHighScore(result(.garden, score: 1_000),
                                                     into: &list,
                                                     achievements: AchievementProgress())
        XCTAssertNil(record.previousBests.score, "another layout's record is not this layout's best")
        XCTAssertEqual(record.rank, 1)
    }

    func test_aScoreBelowAFullTopTen_getsNoRank_andIsNotKept() {
        var list = HighScoreList()
        for i in 1...10 { _ = list.insert(entry(.blossom, score: i * 1_000)) }

        let record = GameEndRecorder.recordHighScore(result(.blossom, score: 500),
                                                     into: &list,
                                                     achievements: AchievementProgress())

        XCTAssertNil(record.rank)
        XCTAssertEqual(list.entries(for: .blossom).count, HighScoreList.maxPerLayout)
        XCTAssertEqual(list.entries(for: .blossom).last?.score, 1_000)
        XCTAssertEqual(record.previousBests.score?.score, 10_000)
    }

    func test_aMidTableScore_reportsItsRank_andPushesOutTheLowest() {
        var list = HighScoreList()
        for i in 1...10 { _ = list.insert(entry(.blossom, score: i * 1_000)) }

        let record = GameEndRecorder.recordHighScore(result(.blossom, score: 7_500),
                                                     into: &list,
                                                     achievements: AchievementProgress())

        XCTAssertEqual(record.rank, 4, "behind 10k, 9k and 8k")
        XCTAssertEqual(list.entries(for: .blossom).count, 10)
        XCTAssertEqual(list.entries(for: .blossom).last?.score, 2_000)
    }

    // MARK: - Game Center layouts-cleared count

    private func progress(clearing layouts: [Layout.ID]) -> AchievementProgress {
        var p = AchievementProgress()
        for id in layouts { _ = p.record(result(id, score: 1)) }
        return p
    }

    func test_arcadeLayoutsCleared_includesThisWin() {
        var list = HighScoreList()
        let record = GameEndRecorder.recordHighScore(
            result(.lantern, score: 1_000), into: &list,
            achievements: progress(clearing: [.blossom, .garden]))
        XCTAssertEqual(record.arcadeLayoutsCleared, 2, "blossom + this lantern; garden is Classic")
    }

    func test_arcadeLayoutsCleared_doesNotDoubleCountARepeatClear() {
        var list = HighScoreList()
        let record = GameEndRecorder.recordHighScore(
            result(.blossom, score: 1_000), into: &list,
            achievements: progress(clearing: [.blossom, .kite]))
        XCTAssertEqual(record.arcadeLayoutsCleared, 2)
    }

    func test_arcadeLayoutsCleared_ignoresClassicWins() {
        var list = HighScoreList()
        let record = GameEndRecorder.recordHighScore(
            result(.turtle, score: 1_000), into: &list,
            achievements: progress(clearing: [.garden, .pyramid, .blossom]))
        XCTAssertEqual(record.arcadeLayoutsCleared, 1)
    }

    func test_arcadeLayoutsCleared_doesNotCountALoss() {
        var list = HighScoreList()
        let record = GameEndRecorder.recordHighScore(
            result(.lantern, won: false, score: 1_000), into: &list,
            achievements: AchievementProgress())
        XCTAssertEqual(record.arcadeLayoutsCleared, 0)
    }
}
