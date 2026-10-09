import XCTest
@testable import Tilebreak

/// Undo must tell the view to redraw the pair it puts back. It used to
/// restore the tiles in the model only — the scene never drew them, so
/// they were invisible and untappable while still counted in "Left", and
/// the board could no longer be cleared.
@MainActor
final class UndoRedrawTests: XCTestCase {

    private func nearlyClearGame() throws -> GameState {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("UndoRedrawTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { PersistenceStore.directoryOverride = nil; try? FileManager.default.removeItem(at: dir) }
        PersistenceStore.directoryOverride = dir
        return try XCTUnwrap(GameState.restored(from: UITestMode.Fixtures.nearlyClear))
    }

    func test_undoingAMatchBumpsTheRedrawSignal() throws {
        let game = try nearlyClearGame()
        let before = game.undoGeneration
        game.tap(tileId: 1)
        game.tap(tileId: 2)
        XCTAssertEqual(game.remainingTiles, 2)
        XCTAssertTrue(game.useUndo())
        XCTAssertEqual(game.remainingTiles, 4)
        XCTAssertEqual(game.undoGeneration, before + 1)
    }

    func test_undoingAHintDoesNotRedraw() throws {
        let game = try nearlyClearGame()
        let before = game.undoGeneration
        XCTAssertNotNil(game.useHint())
        XCTAssertTrue(game.useUndo())
        XCTAssertEqual(game.undoGeneration, before)
    }

    /// The scene side of the fix: a forced re-sync from the live state
    /// puts the restored tiles back as nodes.
    func test_forcedResyncDrawsRestoredTiles() throws {
        let game = try nearlyClearGame()
        let scene = BoardScene(size: CGSize(width: 390, height: 844))
        scene.populate(with: game.board, theme: ThemeCatalog.ivory, faceSet: TileFaceCatalog.classic)
        scene.liveState = {
            BoardScene.LiveState(board: game.board, selectedTileId: game.selectedTileId,
                                 hintedPair: game.hintedPair)
        }
        game.tap(tileId: 1)
        game.tap(tileId: 2)
        scene.removeMatched(firstId: 1, secondId: 2, comboLevel: 1, award: 0)
        XCTAssertEqual(scene.tileFrames().count, 2)

        game.useUndo()
        scene.syncToLiveState(force: true)
        XCTAssertEqual(Set(scene.tileFrames().keys), [1, 2, 3, 4])
    }
}
