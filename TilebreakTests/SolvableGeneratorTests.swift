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

    /// The dead end shuffle could not rescue: the last two tiles are a
    /// matching pair, but one sits directly on top of the other, so the
    /// lower one is never free. Re-dealing which face goes where cannot
    /// fix that — the geometry is the problem — so the shuffler has to
    /// relocate the tiles onto positions that can actually be cleared.
    /// Before the fix this returned false and the game ended with two
    /// tiles still on the board.
    func test_shuffle_rescues_pair_stacked_on_itself() {
        for layout in LayoutCatalog.concrete {
            guard let (low, high) = stackedPair(in: layout) else { continue }
            var board = Board(layout: layout, tiles: [
                low: Tile(id: 1, suit: .dots, rank: 5),
                high: Tile(id: 2, suit: .dots, rank: 5),
            ])
            XCTAssertTrue(
                Solver.isDeadlocked(board, rules: .american),
                "\(layout.displayName): stacked pair should read as deadlocked"
            )
            XCTAssertTrue(
                SolvableGenerator.reshuffleSolvable(&board, rules: .american),
                "\(layout.displayName): shuffle must rescue a stacked last pair"
            )
            XCTAssertEqual(board.remainingCount, 2,
                           "\(layout.displayName): shuffle changed the tile count")
            XCTAssertFalse(
                Solver.availablePairs(in: board, rules: .american).isEmpty,
                "\(layout.displayName): rescued board still has no move"
            )
            XCTAssertTrue(
                board.tiles.keys.allSatisfy { layout.positions.contains($0) },
                "\(layout.displayName): shuffle placed a tile off-layout"
            )
        }
    }

    /// Same rescue with four tiles rather than two: two buried pairs
    /// whose tops don't match each other. A stack nothing can free is
    /// unplayable at any size, not just at the very end of a game.
    func test_shuffle_rescues_two_buried_pairs() {
        let layout = LayoutCatalog.garden
        let stacks = stackedPairs(in: layout, limit: 2)
        guard stacks.count == 2 else {
            return XCTFail("Garden should have two disjoint stacked positions")
        }
        var board = Board(layout: layout, tiles: [
            stacks[0].0: Tile(id: 1, suit: .dots, rank: 5),
            stacks[0].1: Tile(id: 2, suit: .dots, rank: 5),
            stacks[1].0: Tile(id: 3, suit: .bamboo, rank: 3),
            stacks[1].1: Tile(id: 4, suit: .bamboo, rank: 3),
        ])
        XCTAssertTrue(Solver.isDeadlocked(board, rules: .american))
        XCTAssertTrue(SolvableGenerator.reshuffleSolvable(&board, rules: .american))
        XCTAssertEqual(board.remainingCount, 4)
        XCTAssertFalse(Solver.availablePairs(in: board, rules: .american).isEmpty)
    }

    /// Positions paired with a position on the layer above that covers
    /// them, so the lower one can never be free. Pairs are disjoint and
    /// never adjacent, so two of them can't accidentally free each other.
    private func stackedPairs(in layout: Layout, limit: Int) -> [(Position, Position)] {
        let occupied = Set(layout.positions)
        var used: Set<Position> = []
        var found: [(Position, Position)] = []
        for p in layout.positions where !used.contains(p) {
            let covers = (-1...1).flatMap { dx in
                (-1...1).map { dy in Position(x: p.x + dx, y: p.y + dy, z: p.z + 1) }
            }
            guard let above = covers.first(where: {
                occupied.contains($0) && !used.contains($0)
            }) else { continue }
            found.append((p, above))
            // Reserve a generous neighborhood so a later pair can't sit
            // beside this one and change either tile's free-ness.
            for dx in -3...3 {
                for dy in -3...3 {
                    for dz in -1...1 {
                        used.insert(Position(x: p.x + dx, y: p.y + dy, z: p.z + dz))
                        used.insert(Position(x: above.x + dx, y: above.y + dy, z: above.z + dz))
                    }
                }
            }
            if found.count == limit { break }
        }
        return found
    }

    /// First position in the layout with another position covering it.
    private func stackedPair(in layout: Layout) -> (Position, Position)? {
        stackedPairs(in: layout, limit: 1).first
    }
}
