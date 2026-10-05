import XCTest
import SpriteKit
@testable import Tilebreak

/// What the player sees and touches: node placement after a shuffle,
/// node removal after a match, and which tile a touch lands on.
@MainActor
final class BoardSceneInteractionTests: XCTestCase {

    private func makeScene(for game: GameState) -> BoardScene {
        let scene = BoardScene()
        scene.size = CGSize(width: 390, height: 844)
        scene.scaleMode = .resizeFill
        scene.liveState = {
            BoardScene.LiveState(board: game.board,
                                 selectedTileId: game.selectedTileId,
                                 hintedPair: game.hintedPair)
        }
        scene.populate(with: game.board, theme: ThemeCatalog.ivory,
                       faceSet: TileFaceCatalog.classic)
        return scene
    }

    /// SpriteKit stores positions as Float, so compare to a hair.
    private func assertAt(_ node: TileNode?, _ expected: CGPoint, _ message: String = "",
                          file: StaticString = #filePath, line: UInt = #line) {
        guard let node else { return XCTFail("missing node. \(message)", file: file, line: line) }
        XCTAssertEqual(node.position.x, expected.x, accuracy: 0.01, message, file: file, line: line)
        XCTAssertEqual(node.position.y, expected.y, accuracy: 0.01, message, file: file, line: line)
    }

    private func nodes(in scene: BoardScene) -> [Int: TileNode] {
        var out: [Int: TileNode] = [:]
        for case let node as TileNode in scene.children { out[node.tileId] = node }
        return out
    }

    func test_populate_placesOneNodePerTile_atItsBoardPosition() {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        let byId = nodes(in: scene)
        XCTAssertEqual(byId.count, 144)
        for placed in game.board.placedTiles {
            assertAt(byId[placed.tile.id], scene.point(for: placed.position))
        }
    }

    func test_refreshAfterShuffle_movesEveryNodeToItsNewPosition() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        let free = try XCTUnwrap(game.board.freeTiles().first)
        game.tap(tileId: free.tile.id)
        scene.setSelection(free.tile.id)
        let before = Dictionary(uniqueKeysWithValues: game.board.placedTiles.map { ($0.tile.id, $0.position) })
        XCTAssertTrue(game.useShuffle())
        let after = Dictionary(uniqueKeysWithValues: game.board.placedTiles.map { ($0.tile.id, $0.position) })
        XCTAssertNotEqual(before, after, "the shuffle should have moved something")

        scene.refreshAfterShuffle(game.board)

        let byId = nodes(in: scene)
        XCTAssertEqual(byId.count, game.board.remainingCount, "old nodes are gone, one per tile")
        for (id, position) in after {
            assertAt(byId[id], scene.point(for: position),
                     "tile \(id) is drawn where the board no longer has it")
        }
        XCTAssertNil(scene.selectedId, "the shuffle drops the selection highlight")
    }

    func test_afterAMatch_theRemovedTilesCanNoLongerBeHit() throws {
        let game = GameState(layout: LayoutCatalog.blossom)
        let scene = makeScene(for: game)
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        guard case let .matched(x, y) = game.tap(tileId: b.tile.id) else { return XCTFail() }

        scene.removeMatched(firstId: x, secondId: y, comboLevel: 1, award: 100)

        for removed in [a, b] {
            let hit = scene.topTile(at: scene.point(for: removed.position))
            XCTAssertNotEqual(hit?.tileId, removed.tile.id, "a matched tile still catches touches")
        }
    }

    /// A touch on a stack lands on the tile the player sees: the top one.
    func test_hitTestingAStack_returnsTheTopTile() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let scene = makeScene(for: game)
        // Garden's two top layers sit exactly on top of each other.
        let top = try XCTUnwrap(game.board.placedTiles.first {
            $0.position.z == 4
        })
        let below = Position(x: top.position.x, y: top.position.y, z: 3)
        let under = try XCTUnwrap(game.board.placedTiles.first { $0.position == below })

        XCTAssertEqual(scene.topTile(at: scene.point(for: top.position))?.tileId, top.tile.id)
        // Even aiming at the centre of the tile underneath hits the top
        // one, because it is drawn over it.
        XCTAssertEqual(scene.topTile(at: scene.point(for: under.position))?.tileId, top.tile.id)
        XCTAssertNil(scene.topTile(at: CGPoint(x: -500, y: -500)), "a miss hits nothing")
    }
}
