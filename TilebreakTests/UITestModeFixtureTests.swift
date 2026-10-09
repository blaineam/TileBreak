import XCTest
@testable import Tilebreak

/// The `-UITestMode` fixtures the XCUITest suite relies on. If one of
/// these stops decoding (a persisted shape changed) the UI suite would
/// fail far less legibly, so it's pinned here.
@MainActor
final class UITestModeFixtureTests: XCTestCase {

    private var dir: URL!

    override func setUp() async throws {
        try await super.setUp()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("UITestModeFixtureTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        PersistenceStore.directoryOverride = dir
    }

    override func tearDown() async throws {
        PersistenceStore.directoryOverride = nil
        try? FileManager.default.removeItem(at: dir)
        try await super.tearDown()
    }

    func test_inactiveInTheUnitTestHost() {
        XCTAssertFalse(UITestMode.isActive)
        XCTAssertNil(UITestMode.settingsDefaults)
        XCTAssertFalse(AppMotion.isParked)
        XCTAssertEqual(UITestMode.fixture, .empty)
    }

    func test_emptyFixtureWritesNothing() {
        UITestMode.write(.empty)
        XCTAssertNil(PersistenceStore.loadSavedGame())
        XCTAssertTrue(PersistenceStore.loadHighScores().entries(for: .pebble).isEmpty)
        XCTAssertEqual(PersistenceStore.loadAchievements().unlockedCount, 0)
    }

    func test_scoresFixture_rankedTablesAndFiveUnlocks() {
        UITestMode.write(.scores)
        let scores = PersistenceStore.loadHighScores()
        XCTAssertEqual(scores.entries(for: .pebble).map(\.score), [7_480, 6_300, 5_120])
        XCTAssertEqual(scores.entries(for: .garden).map(\.score), [26_480, 22_900])
        XCTAssertEqual(scores.entries(for: .blossom).map(\.score), [15_940])
        XCTAssertTrue(scores.entries(for: .pyramid).isEmpty)
        XCTAssertEqual(scores.entries(for: .pebble).first?.mode, .arcade)

        let progress = PersistenceStore.loadAchievements()
        XCTAssertEqual(progress.unlockedCount, 5)
        for id in UITestMode.Fixtures.unlockedIDs {
            XCTAssertNotNil(progress.unlockDate(id), "\(id)")
        }
        XCTAssertFalse(progress.isUnlocked(.fiftyClears))
    }

    func test_savedGameFixture_restoresAPlayablePebbleGame() throws {
        UITestMode.write(.savedGame)
        let save = try XCTUnwrap(PersistenceStore.loadSavedGame())
        let game = try XCTUnwrap(GameState.restored(from: save))
        XCTAssertEqual(game.layoutId, .pebble)
        XCTAssertEqual(game.remainingTiles, 22)
        XCTAssertEqual(game.score, 1_150)
        XCTAssertFalse(game.didDeadlock)
        XCTAssertNotNil(game.useHint(), "there is always a move")
    }

    func test_nearlyClearFixture_clearsInTwoMatches() throws {
        UITestMode.write(.nearlyClear)
        let save = try XCTUnwrap(PersistenceStore.loadSavedGame())
        let game = try XCTUnwrap(GameState.restored(from: save))
        XCTAssertEqual(game.remainingTiles, 4)
        for placed in game.board.placedTiles {
            XCTAssertTrue(game.board.isFree(at: placed.position), "tile \(placed.tile.id) must be free")
        }
        guard case .selected = game.tap(tileId: 1) else { return XCTFail("select 1") }
        guard case .invalid = game.tap(tileId: 3) else { return XCTFail("1 and 3 differ") }
        guard case .deselected = game.tap(tileId: 3) else { return XCTFail("deselect 3") }
        guard case .selected = game.tap(tileId: 1) else { return XCTFail("reselect 1") }
        guard case .matched(1, 2) = game.tap(tileId: 2) else { return XCTFail("match 1+2") }
        game.tap(tileId: 3)
        guard case .matched(3, 4) = game.tap(tileId: 4) else { return XCTFail("match 3+4") }
        XCTAssertTrue(game.didWin)
        XCTAssertEqual(game.matches, 12)
    }

    func test_deadEndFixture_restoresDeadlocked() throws {
        UITestMode.write(.deadEnd)
        let save = try XCTUnwrap(PersistenceStore.loadSavedGame())
        let game = try XCTUnwrap(GameState.restored(from: save))
        XCTAssertEqual(game.remainingTiles, 2)
        XCTAssertTrue(game.didDeadlock)
        XCTAssertTrue(game.rescueFromDeadlock())
        XCTAssertFalse(game.didDeadlock)
    }

    func test_pebbleCornersAreTheBottomLayerCorners() {
        let corners = UITestMode.Fixtures.pebbleCorners
        XCTAssertEqual(corners.count, 4)
        XCTAssertEqual(Set(corners).count, 4)
        XCTAssertTrue(corners.allSatisfy { $0.z == 0 })
        XCTAssertTrue(corners.allSatisfy { LayoutCatalog.pebble.positions.contains($0) })
    }

    func test_ratingManagerForUITestsNeverAsks() {
        let rating = UITestMode.makeRatingManager()
        for _ in 0..<20 { rating.recordLaunch(); rating.recordSignificantAction() }
        XCTAssertFalse(rating.shouldRequestReview)
    }

    func test_achievementDebugInitHoldsExactlyTheGivenUnlocks() {
        let date = Date(timeIntervalSince1970: 1_000)
        let progress = AchievementProgress(debugUnlocked: [.combo8: date])
        XCTAssertEqual(progress.unlockedCount, 1)
        XCTAssertEqual(progress.unlockDate(.combo8), date)
    }
}
