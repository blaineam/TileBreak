import XCTest
@testable import Tilebreak

/// Free-tile geometry and Solver queries on small hand-built boards,
/// where the right answer can be worked out by eye.
final class SolverAndBoardRulesTests: XCTestCase {

    private func p(_ x: Int, _ y: Int, _ z: Int = 0) -> Position { Position(x: x, y: y, z: z) }

    /// A board holding exactly `tiles`, on a layout made of their positions.
    private func board(_ tiles: [(Position, Tile)]) -> Board {
        let layout = Layout(id: .pebble, displayName: "test", mode: .arcade,
                            positions: tiles.map(\.0) + (tiles.count.isMultiple(of: 2) ? [] : [p(-100, -100)]))
        return Board(layout: layout, tiles: Dictionary(uniqueKeysWithValues: tiles))
    }

    private var nextId = 0
    private func t(_ suit: Tile.Suit, _ rank: Int) -> Tile {
        nextId += 1
        return Tile(id: nextId, suit: suit, rank: rank)
    }

    // MARK: - Free rules

    func test_aTileFlankedOnBothSides_isNotFree_untilASideOpens() throws {
        let left = t(.dots, 1), mid = t(.dots, 2), right = t(.dots, 3)
        var b = board([(p(0, 0), left), (p(2, 0), mid), (p(4, 0), right)])
        XCTAssertTrue(b.isFree(at: p(0, 0)))
        XCTAssertFalse(b.isFree(at: p(2, 0)), "blocked left and right")
        XCTAssertTrue(b.isFree(at: p(4, 0)))

        let removed = try XCTUnwrap(b.remove(tileId: left.id))
        XCTAssertEqual(removed.position, p(0, 0))
        XCTAssertTrue(b.isFree(at: p(2, 0)), "one open side is enough")
        XCTAssertFalse(b.isFree(at: p(0, 0)), "an empty slot is never free")

        b.restore(removed)
        XCTAssertFalse(b.isFree(at: p(2, 0)))
        XCTAssertEqual(Set(b.freeTiles().map(\.tile.id)), [left.id, right.id])
        XCTAssertNil(b.remove(tileId: 12_345), "removing an unknown id is a no-op")
        XCTAssertEqual(b.remainingCount, 3)
    }

    func test_halfRowOffsetNeighbours_block_butAFullRowAwayDoesNot() {
        // Neighbours sit half a tile up/down — their blocks still overlap.
        let b1 = board([(p(2, 0), t(.dots, 1)), (p(0, 1), t(.dots, 2)), (p(4, -1), t(.dots, 3))])
        XCTAssertFalse(b1.isFree(at: p(2, 0)))
        // A full tile-height away on one side: that side is open.
        let b2 = board([(p(2, 0), t(.dots, 1)), (p(0, 2), t(.dots, 2)), (p(4, 0), t(.dots, 3))])
        XCTAssertTrue(b2.isFree(at: p(2, 0)))
    }

    func test_coverBlocks_includingAHalfOffsetCover() {
        let direct = board([(p(0, 0), t(.dots, 1)), (p(0, 0, 1), t(.dots, 2))])
        XCTAssertFalse(direct.isFree(at: p(0, 0)))
        XCTAssertTrue(direct.isFree(at: p(0, 0, 1)))

        let halfOffset = board([(p(0, 0), t(.dots, 1)), (p(1, 1, 1), t(.dots, 2))])
        XCTAssertFalse(halfOffset.isFree(at: p(0, 0)), "a bridging tile above still covers")

        let besideAbove = board([(p(0, 0), t(.dots, 1)), (p(2, 0, 1), t(.dots, 2))])
        XCTAssertTrue(besideAbove.isFree(at: p(0, 0)), "a tile above but a full tile across doesn't cover")
    }

    func test_removeThenRestore_roundTripsTheBoard() throws {
        var b = SolvableGenerator.makeBoard(layout: LayoutCatalog.garden, rules: .american)
        let before = Set(b.placedTiles)
        let freeBefore = Set(b.freeTiles())
        let (x, y) = try XCTUnwrap(Solver.suggestPair(in: b, rules: .american))
        let rx = try XCTUnwrap(b.remove(tileId: x.tile.id))
        let ry = try XCTUnwrap(b.remove(tileId: y.tile.id))
        XCTAssertEqual(b.remainingCount, 142)
        b.restore(ry); b.restore(rx)
        XCTAssertEqual(Set(b.placedTiles), before)
        XCTAssertEqual(Set(b.freeTiles()), freeBefore)
    }

    // MARK: - Solver

    func test_isDeadlocked_onHandBuiltBoards() {
        // Matching pair, one stacked on the other: never playable.
        let stacked = board([(p(0, 0), t(.dots, 5)), (p(0, 0, 1), t(.dots, 5))])
        XCTAssertTrue(Solver.isDeadlocked(stacked, rules: .american))
        // Two free tiles that don't match.
        let mismatched = board([(p(0, 0), t(.dots, 5)), (p(6, 0), t(.bamboo, 5))])
        XCTAssertTrue(Solver.isDeadlocked(mismatched, rules: .american))
        // Two free flowers: a pair in American, a dead end in Strict.
        let flowers = board([(p(0, 0), t(.flowers, 1)), (p(6, 0), t(.flowers, 3))])
        XCTAssertFalse(Solver.isDeadlocked(flowers, rules: .american))
        XCTAssertTrue(Solver.isDeadlocked(flowers, rules: .strict))
        // An empty board has no pairs either.
        XCTAssertTrue(Solver.isDeadlocked(board([]), rules: .american))
    }

    func test_suggestPair_offersOnlyFreeMatchingPairs_andPrefersTheHigherStack() throws {
        // Two two-high stacks with a matching pair on top, and a matching
        // pair loose on the floor. The bottoms of the stacks match each
        // other but are covered.
        let topA = t(.dots, 1), topB = t(.dots, 1)
        let bottomA = t(.bamboo, 3), bottomB = t(.bamboo, 3)
        let looseA = t(.characters, 2), looseB = t(.characters, 2)
        let b = board([
            (p(0, 0), bottomA), (p(0, 0, 1), topA),
            (p(10, 0), bottomB), (p(10, 0, 1), topB),
            (p(20, 0), looseA), (p(30, 0), looseB),
        ])

        let pairs = Solver.availablePairs(in: b, rules: .strict)
        let pairIds = Set(pairs.map { Set([$0.0.tile.id, $0.1.tile.id]) })
        XCTAssertEqual(pairIds, [[topA.id, topB.id], [looseA.id, looseB.id]],
                       "covered tiles never appear in a pair")
        for (x, y) in pairs {
            XCTAssertTrue(b.isFree(at: x.position) && b.isFree(at: y.position))
            XCTAssertTrue(MatchRules.strict.matches(x.tile, y.tile))
        }

        let (s1, s2) = try XCTUnwrap(Solver.suggestPair(in: b, rules: .strict))
        XCTAssertEqual(Set([s1.tile.id, s2.tile.id]), [topA.id, topB.id],
                       "the pair that uncovers more tiles, higher up, comes first")
    }

    func test_suggestPair_isNilWhenThereIsNothingToSuggest() {
        let b = board([(p(0, 0), t(.dots, 5)), (p(6, 0), t(.bamboo, 5))])
        XCTAssertNil(Solver.suggestPair(in: b, rules: .american))
    }

    // MARK: - Tile pools per rule set

    func test_strictDeals_neverContainFlowersOrSeasons() {
        for layout in LayoutCatalog.allLayouts {
            let b = SolvableGenerator.makeBoard(layout: layout, rules: .strict)
            let grouped = b.placedTiles.filter { $0.tile.isGrouped }
            XCTAssertTrue(grouped.isEmpty, "\(layout.id): strict deal has \(grouped.count) flower/season tiles")
        }
        XCTAssertFalse(TileSet.strict().contains { $0.isGrouped })
    }

    func test_americanClassicDeals_useTheWholeSet_includingFlowersAndSeasons() {
        for layout in LayoutCatalog.classicLayouts {
            let b = SolvableGenerator.makeBoard(layout: layout, rules: .american)
            let ids = Set(b.placedTiles.map(\.tile.identityKey))
            XCTAssertEqual(ids, Set(TileSet.standard().map(\.identityKey)), "\(layout.id)")
        }
    }

    /// Every layout under both rule sets deals a board that can actually
    /// be cleared — proved by search and replayed through the real game,
    /// not merely checked for being complete.
    ///
    /// ProofSolver is a bounded search, not a complete one: about 1 in
    /// 100 Cross/strict deals exhausts its budget (and still did at 5x
    /// the budget after ~7 minutes), which made this test fail about once
    /// in a hundred runs. A deal the search can't settle is therefore
    /// re-dealt, up to three deals per layout and rule set. A systematic
    /// generator fault (a free-tile rule that drifted, or the random
    /// fallback deal becoming common) still fails every deal; Strict's
    /// fallback is also caught outright by
    /// `test_strictDeals_neverContainFlowersOrSeasons`.
    @MainActor
    func test_everyGeneratedBoard_isProvablyClearable() {
        for layout in LayoutCatalog.allLayouts {
            for rules in MatchRules.allCases {
                var proved: (Board, [(Int, Int)])?
                for _ in 0..<3 where proved == nil {
                    let b = SolvableGenerator.makeBoard(layout: layout, rules: rules)
                    XCTAssertEqual(b.remainingCount, layout.tileCount)
                    if let solution = ProofSolver.solve(b, rules: rules) { proved = (b, solution) }
                }
                guard let (b, solution) = proved else {
                    XCTFail("\(layout.id)/\(rules): three generated boards in a row couldn't be proved clearable")
                    continue
                }
                // Replay the proof through the real game, so a free-tile
                // rule that drifted between ProofSolver and Board shows
                // up as a refused tap instead of a false green.
                let saved = SavedGame(
                    layoutId: layout.id, rulesRaw: rules.rawValue,
                    elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0, matches: 0,
                    undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                    tiles: b.placedTiles.map { $0.tile.snapshot(at: $0.position) })
                guard let game = GameState.restored(from: saved) else {
                    XCTFail("\(layout.id)/\(rules): generated board doesn't restore")
                    continue
                }
                for (x, y) in solution {
                    guard case .selected = game.tap(tileId: x),
                          case .matched = game.tap(tileId: y) else {
                        XCTFail("\(layout.id)/\(rules): proof move (\(x), \(y)) refused by the game")
                        break
                    }
                }
                XCTAssertTrue(game.didWin, "\(layout.id)/\(rules): replayed proof didn't clear the board")
            }
        }
    }
}
