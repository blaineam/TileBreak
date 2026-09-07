import XCTest
import SpriteKit
import UIKit
@testable import Tilebreak

/// A resized window must not freeze the board.
///
/// `BoardScene` rebuilds every tile node when its size changes, because
/// tile nodes are built at a fixed pixel size and repositioning alone
/// would leave iPhone-sized tiles on an iPad-sized grid. On iPadOS that
/// rebuild happens whenever the player drags a window edge, moves the
/// app between Split View and Stage Manager, or rotates the device.
///
/// It used to rebuild from the board as it stood at the *last populate*
/// — effectively the deal at the start of the game. Every tile the
/// player had already matched came back as a node, and those nodes are
/// unknown to `GameState`, so `tap(tileId:)` answered `.ignored` for all
/// of them. The board looked alive and responded to nothing. Only a
/// shuffle, which pushes the live board into the scene, brought it back.
@MainActor
final class BoardSceneResizeTests: XCTestCase {

    private let phone = CGSize(width: 390, height: 844)
    private let pad = CGSize(width: 1032, height: 1376)

    /// Builds a scene wired to a game the way `GameView` wires it.
    private func makeScene(for game: GameState) -> BoardScene {
        let scene = BoardScene()
        scene.size = phone
        scene.scaleMode = .resizeFill
        scene.liveState = {
            BoardScene.LiveState(
                board: game.board,
                selectedTileId: game.selectedTileId,
                hintedPair: game.hintedPair
            )
        }
        scene.populate(with: game.board,
                       theme: ThemeCatalog.ivory,
                       faceSet: TileFaceCatalog.classic)
        return scene
    }

    private func tileIds(in scene: BoardScene) -> Set<Int> {
        Set(scene.children.compactMap { ($0 as? TileNode)?.tileId })
    }

    /// Plays one real match through the game and the scene, the way the
    /// tap handler does. Returns the removed pair.
    private func playOneMatch(game: GameState, scene: BoardScene) throws -> (Int, Int) {
        let pair = try XCTUnwrap(game.useHint(), "board should offer a hint")
        guard case .selected = game.tap(tileId: pair.0) else {
            XCTFail("first tap on a hinted tile should select it"); return (0, 0)
        }
        guard case let .matched(first, second) = game.tap(tileId: pair.1) else {
            XCTFail("hinted pair should match"); return (0, 0)
        }
        scene.removeMatched(firstId: first, secondId: second, comboLevel: 1, award: 0)
        return (first, second)
    }

    /// Waits out `BoardScene`'s resize debounce.
    private func settleResize() async {
        try? await Task.sleep(for: .milliseconds(300))
    }

    func test_resizeRebuildsFromLiveBoard_notFromTheBoardAtPopulateTime() async throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        let removed = try playOneMatch(game: game, scene: scene)

        scene.size = pad
        await settleResize()

        let onScreen = tileIds(in: scene)
        XCTAssertEqual(onScreen.count, game.board.remainingCount,
                       "resize must not resurrect matched tiles")
        XCTAssertFalse(onScreen.contains(removed.0))
        XCTAssertFalse(onScreen.contains(removed.1))
        XCTAssertEqual(onScreen, Set(game.board.placedTiles.map(\.tile.id)))
    }

    /// The symptom the player actually reported: after a resize every
    /// tap is a no-op. A tap only does something when the node it hits
    /// is a tile the game still knows about.
    func test_everyTileOnScreenAfterAResizeIsStillTappable() async throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        _ = try playOneMatch(game: game, scene: scene)

        scene.size = pad
        await settleResize()

        let live = Set(game.board.placedTiles.map(\.tile.id))
        for id in tileIds(in: scene) {
            XCTAssertTrue(live.contains(id),
                          "tile \(id) is on screen but unknown to the game, so tapping it does nothing")
        }
    }

    func test_resizeKeepsTheSelectionHighlight() async throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        let pair = try XCTUnwrap(game.useHint())
        guard case .selected = game.tap(tileId: pair.0) else {
            return XCTFail("first tap on a hinted tile should select it")
        }
        scene.setSelection(pair.0)

        scene.size = pad
        await settleResize()

        XCTAssertEqual(scene.selectedId, pair.0,
                       "a resize must not silently drop the player's selection")
    }

    /// A burst of size changes — a live window drag delivers one per
    /// frame — must settle into a single rebuild at the final size, not
    /// one rebuild per frame.
    func test_rapidResizesSettleAtTheFinalSize() async throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)

        for width in stride(from: 400.0, through: 1032.0, by: 40.0) {
            scene.size = CGSize(width: width, height: pad.height)
        }
        await settleResize()

        XCTAssertEqual(tileIds(in: scene).count, game.board.remainingCount)
        let node = try XCTUnwrap(scene.children.compactMap { $0 as? TileNode }.first)
        // Read the idiom the way the scene does rather than assuming a
        // pad: the reserves differ per idiom, and this suite runs on
        // whatever simulator the coverage gate picked — an iPhone.
        let expected = BoardMetrics(
            layout: game.board.layout,
            size: scene.size,
            isPad: UIDevice.current.userInterfaceIdiom == .pad
        )
        // Tiles are built for the size that won, not an intermediate one.
        XCTAssertEqual(node.tileSize.width, expected.tileSize.width, accuracy: 0.5)
    }

    /// A scene caught mid-transition can report a size of zero. Building
    /// tiles for it produces zero-sized nodes that draw nothing and
    /// catch no touches, so the rebuild is skipped instead.
    func test_degenerateSizeIsIgnoredRatherThanBuilt() async throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)

        scene.size = .zero
        await settleResize()

        let nodes = scene.children.compactMap { $0 as? TileNode }
        XCTAssertEqual(nodes.count, game.board.remainingCount)
        for node in nodes {
            XCTAssertGreaterThan(node.tileSize.width, 0)
        }
    }
}
