import XCTest
@testable import Tilebreak

/// Disk round-trips for the three JSON records the app keeps
/// (saved_game.json, high_scores.json, achievements.json).
///
/// Every test points `PersistenceStore` at a fresh temp directory, so the
/// test host app's real Documents data is never read or written.
@MainActor
final class PersistenceStoreTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PersistenceStoreTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        PersistenceStore.directoryOverride = dir
    }

    override func tearDownWithError() throws {
        PersistenceStore.directoryOverride = nil
        try? FileManager.default.removeItem(at: dir)
        dir = nil
        try super.tearDownWithError()
    }

    private func file(_ name: String) -> URL { dir.appendingPathComponent(name) }

    // MARK: - Saved game

    func test_savedGame_roundTripsThroughDisk_fieldByField() throws {
        let game = GameState(layout: LayoutCatalog.turtle, rules: .strict)
        // Make some progress so the counters are non-trivial.
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        game.tap(tileId: b.tile.id)
        game.useHint()
        let snapshot = game.snapshot()

        PersistenceStore.saveGame(snapshot)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file("saved_game.json").path))
        let loaded = try XCTUnwrap(PersistenceStore.loadSavedGame())

        XCTAssertEqual(loaded.layoutId, .turtle)
        XCTAssertEqual(loaded.rulesRaw, "strict")
        XCTAssertEqual(loaded.score, snapshot.score)
        XCTAssertEqual(loaded.combo, snapshot.combo)
        XCTAssertEqual(loaded.bestCombo, snapshot.bestCombo)
        XCTAssertEqual(loaded.matches, 1)
        XCTAssertEqual(loaded.hintsUsed, 1)
        XCTAssertEqual(loaded.undosUsed, snapshot.undosUsed)
        XCTAssertEqual(loaded.shufflesUsed, snapshot.shufflesUsed)
        XCTAssertEqual(loaded.elapsedSeconds, snapshot.elapsedSeconds, accuracy: 0.000_001)

        func key(_ t: SavedGame.PlacedSnapshot) -> String {
            "\(t.id)|\(t.suit)|\(t.rank)|\(t.x),\(t.y),\(t.z)"
        }
        XCTAssertEqual(loaded.tiles.count, game.remainingTiles)
        XCTAssertEqual(Set(loaded.tiles.map(key)), Set(snapshot.tiles.map(key)))

        // And it restores into the same live board.
        let restored = try XCTUnwrap(GameState.restored(from: loaded))
        XCTAssertEqual(Set(restored.board.placedTiles), Set(game.board.placedTiles))
        XCTAssertEqual(restored.score, game.score)
    }

    func test_clearSavedGame_removesTheFile() {
        PersistenceStore.saveGame(GameState(layout: LayoutCatalog.pebble).snapshot())
        XCTAssertNotNil(PersistenceStore.loadSavedGame())

        PersistenceStore.clearSavedGame()

        XCTAssertNil(PersistenceStore.loadSavedGame())
        XCTAssertFalse(FileManager.default.fileExists(atPath: file("saved_game.json").path))
        // Clearing when nothing is saved is harmless.
        PersistenceStore.clearSavedGame()
        XCTAssertNil(PersistenceStore.loadSavedGame())
    }

    func test_missingFiles_yieldEmptyDefaults() {
        XCTAssertNil(PersistenceStore.loadSavedGame())
        let scores = PersistenceStore.loadHighScores()
        for layout in LayoutCatalog.allLayouts {
            XCTAssertTrue(scores.entries(for: layout.id).isEmpty)
        }
        let progress = PersistenceStore.loadAchievements()
        XCTAssertEqual(progress.unlockedCount, 0)
        XCTAssertEqual(progress.dayStreak, 0)
        XCTAssertTrue(progress.layoutsCleared.isEmpty)
    }

    func test_corruptSavedGame_returnsNilInsteadOfCrashing() throws {
        PersistenceStore.saveGame(GameState(layout: LayoutCatalog.garden).snapshot())
        let data = try Data(contentsOf: file("saved_game.json"))
        XCTAssertGreaterThan(data.count, 40)

        // Truncated mid-write (e.g. the device lost power).
        try data.prefix(data.count / 2).write(to: file("saved_game.json"))
        XCTAssertNil(PersistenceStore.loadSavedGame())

        // Not JSON at all.
        try Data("not json".utf8).write(to: file("saved_game.json"))
        XCTAssertNil(PersistenceStore.loadSavedGame())

        // Valid JSON, wrong shape.
        try Data(#"{"layoutId":"garden"}"#.utf8).write(to: file("saved_game.json"))
        XCTAssertNil(PersistenceStore.loadSavedGame())

        // Valid shape, unknown layout ID from some other build.
        let unknownLayout = String(decoding: data, as: UTF8.self)
            .replacingOccurrences(of: #""layoutId":"garden""#, with: #""layoutId":"nebula""#)
        XCTAssertNotEqual(unknownLayout, String(decoding: data, as: UTF8.self))
        try Data(unknownLayout.utf8).write(to: file("saved_game.json"))
        XCTAssertNil(PersistenceStore.loadSavedGame())
    }

    // MARK: - High scores

    func test_highScores_roundTripPerLayout() throws {
        var list = HighScoreList()
        let garden = HighScoreEntry(layoutId: .garden, score: 9_000, elapsedSeconds: 300,
                                    bestCombo: 6, matches: 72,
                                    date: Date(timeIntervalSince1970: 1_750_000_000))
        let gardenLow = HighScoreEntry(layoutId: .garden, score: 4_000, elapsedSeconds: 500,
                                       bestCombo: 2, matches: 72)
        let blossom = HighScoreEntry(layoutId: .blossom, score: 2_500, elapsedSeconds: 90,
                                     bestCombo: 4, matches: 24)
        _ = list.insert(gardenLow)
        _ = list.insert(garden)
        _ = list.insert(blossom)

        PersistenceStore.saveHighScores(list)
        let loaded = PersistenceStore.loadHighScores()

        XCTAssertEqual(loaded.entries(for: .garden), [garden, gardenLow])
        XCTAssertEqual(loaded.entries(for: .blossom), [blossom])
        XCTAssertEqual(loaded.entries(for: .blossom).first?.mode, .arcade)
        XCTAssertTrue(loaded.entries(for: .turtle).isEmpty)
        XCTAssertEqual(loaded.bestEntry(for: .garden)?.date, Date(timeIntervalSince1970: 1_750_000_000))
        XCTAssertEqual(loaded.bestTimeEntry(for: .garden)?.id, garden.id)
    }

    /// Documents the current fallback: an unreadable high_scores.json
    /// loads as an empty table rather than crashing. NOTE: GameView then
    /// saves that (nearly empty) table after the next win, which
    /// overwrites — i.e. permanently discards — whatever was in the
    /// damaged file. Writes are atomic, so this needs external damage to
    /// trigger; reported as a finding, behaviour unchanged.
    func test_corruptHighScores_loadAsEmptyTable() throws {
        var list = HighScoreList()
        _ = list.insert(HighScoreEntry(layoutId: .garden, score: 1, elapsedSeconds: 1,
                                       bestCombo: 1, matches: 1))
        PersistenceStore.saveHighScores(list)
        XCTAssertEqual(PersistenceStore.loadHighScores().entries(for: .garden).count, 1)

        try Data("{\"byLayout\": [".utf8).write(to: file("high_scores.json"))
        XCTAssertTrue(PersistenceStore.loadHighScores().entries(for: .garden).isEmpty)
    }

    // MARK: - Achievements

    func test_achievements_roundTripUnlocksStreaksAndCounters() throws {
        var progress = AchievementProgress()
        let cal = Calendar(identifier: .gregorian)
        let day0 = Date(timeIntervalSince1970: 1_700_000_000)
        func result(_ layout: Layout.ID, at date: Date) -> GameResult {
            let l = LayoutCatalog.layout(for: layout)
            return GameResult(mode: l.mode, layoutId: layout, won: true, score: 5_000,
                              elapsedSeconds: 200, bestCombo: 4, matches: l.tileCount / 2,
                              undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                              startingTileCount: l.tileCount, finishedAt: date)
        }
        let unlocked = progress.record(result(.garden, at: day0), calendar: cal)
            + progress.record(result(.blossom, at: day0.addingTimeInterval(86_400)), calendar: cal)
        XCTAssertFalse(unlocked.isEmpty)

        PersistenceStore.saveAchievements(progress)
        let loaded = PersistenceStore.loadAchievements()

        XCTAssertEqual(loaded.unlockedCount, progress.unlockedCount)
        for a in unlocked {
            XCTAssertTrue(loaded.isUnlocked(a.id), "\(a.id) lost on disk round-trip")
            XCTAssertEqual(loaded.unlockDate(a.id), progress.unlockDate(a.id))
        }
        XCTAssertEqual(loaded.dayStreak, 2)
        XCTAssertEqual(loaded.toolFreeStreak, 2)
        XCTAssertEqual(loaded.layoutsCleared, [.garden, .blossom])
        XCTAssertEqual(loaded.gamesFinished, [.classic: 1, .arcade: 1])
        XCTAssertEqual(loaded.clears, [.classic: 1, .arcade: 1])
        XCTAssertEqual(loaded.lastPlayedDay, progress.lastPlayedDay)

        // The loaded record keeps counting from where it left off.
        var resumed = loaded
        _ = resumed.record(result(.turtle, at: day0.addingTimeInterval(2 * 86_400)), calendar: cal)
        XCTAssertEqual(resumed.dayStreak, 3)
        XCTAssertEqual(resumed.toolFreeStreak, 3)
    }

    /// Same fallback as high scores: unreadable progress resets to empty.
    func test_corruptAchievements_loadAsFreshProgress() throws {
        try Data("garbage".utf8).write(to: file("achievements.json"))
        let loaded = PersistenceStore.loadAchievements()
        XCTAssertEqual(loaded.unlockedCount, 0)
        XCTAssertEqual(loaded.dayStreak, 0)
    }

    // MARK: - Seam

    /// The override really is a redirect: nothing lands in the app's
    /// own Documents directory while it is set.
    func test_directoryOverride_redirectsEveryFile() {
        PersistenceStore.saveGame(GameState(layout: LayoutCatalog.pebble).snapshot())
        PersistenceStore.saveHighScores(HighScoreList())
        PersistenceStore.saveAchievements(AchievementProgress())
        let names = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        XCTAssertEqual(names, ["saved_game.json", "high_scores.json", "achievements.json"])
    }
}
