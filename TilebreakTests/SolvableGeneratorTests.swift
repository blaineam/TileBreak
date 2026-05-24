import XCTest
@testable import Tilebreak

final class SolvableGeneratorTests: XCTestCase {

    /// Every layout's generated board fills all positions with valid
    /// matching pairs. The generator's reverse-removal construction is
    /// solvable by definition; this test just confirms it ran cleanly.
    func test_every_layout_generates_complete_board() {
        for layout in LayoutCatalog.concrete {
            for _ in 0..<3 {
                let board = SolvableGenerator.makeBoard(layout: layout,
                                                        rules: .american)
                XCTAssertEqual(
                    board.placedTiles.count, layout.positions.count,
                    "\(layout.displayName) missing tiles"
                )
                // Every layout position has a tile.
                for pos in layout.positions {
                    XCTAssertNotNil(board.tiles[pos],
                                    "\(layout.displayName) missing tile at \(pos)")
                }
            }
        }
    }

    /// The initial deal must offer at least one playable pair so the
    /// user can make a move on turn one. This is the user-visible
    /// "1-2 moves and game over" regression check.
    func test_generated_board_has_at_least_one_starting_move() {
        for layout in LayoutCatalog.concrete {
            for _ in 0..<5 {
                let board = SolvableGenerator.makeBoard(layout: layout,
                                                        rules: .american)
                let pairs = Solver.availablePairs(in: board, rules: .american)
                XCTAssertFalse(
                    pairs.isEmpty,
                    "\(layout.displayName) generated with no opening move"
                )
            }
        }
    }

    /// In-game shuffle preserves the playable property — it produces a
    /// solvable arrangement of the remaining tiles.
    func test_shuffle_leaves_at_least_one_pair() {
        var board = SolvableGenerator.makeBoard(layout: LayoutCatalog.garden,
                                                rules: .american)
        // Remove a handful of pairs to simulate mid-game.
        for _ in 0..<5 {
            let pairs = Solver.availablePairs(in: board, rules: .american)
            guard let pair = pairs.first else { break }
            board.remove(tileId: pair.0.tile.id)
            board.remove(tileId: pair.1.tile.id)
        }
        XCTAssertTrue(SolvableGenerator.reshuffleSolvable(&board, rules: .american))
        let pairs = Solver.availablePairs(in: board, rules: .american)
        XCTAssertFalse(pairs.isEmpty,
                       "Shuffled board should still have a playable pair")
    }
}
