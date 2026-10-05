import XCTest
@testable import Tilebreak

/// End-to-end game flows through `GameState`'s public surface: full
/// clears, tool refusals, penalties, deadlock entry/exit, and the
/// invariant that a shuffle never strands the player.
@MainActor
final class GameFlowTests: XCTestCase {

    // MARK: - Helpers

    /// Plays `pairs` through the real tap path, asserting each one matches.
    private func play(_ pairs: [(Int, Int)], on game: GameState,
                      file: StaticString = #filePath, line: UInt = #line) {
        for (a, b) in pairs {
            guard case .selected = game.tap(tileId: a) else {
                return XCTFail("tile \(a) should be selectable", file: file, line: line)
            }
            guard case .matched(a, b) = game.tap(tileId: b) else {
                return XCTFail("pair (\(a), \(b)) should match", file: file, line: line)
            }
        }
    }

    /// Proves the game's current board solvable and plays it to the end.
    private func solveAndPlay(_ game: GameState,
                              file: StaticString = #filePath, line: UInt = #line) {
        guard let solution = ProofSolver.solve(game.board, rules: game.rules) else {
            return XCTFail("\(game.layoutId) / \(game.rules) board is not solvable",
                           file: file, line: line)
        }
        play(solution, on: game, file: file, line: line)
    }

    /// Four isolated tiles on Garden's bottom layer: one matching pair
    /// plus two singles that match nothing. Clearing the pair leaves a
    /// dead end that no shuffle can fix.
    private func pairPlusTwoSinglesSave() -> SavedGame {
        let p = { (x: Int) in Position(x: x, y: 0, z: 0) }
        return SavedGame(
            layoutId: .garden, rulesRaw: MatchRules.american.rawValue,
            elapsedSeconds: 30, score: 2_000, combo: 1, bestCombo: 2, matches: 3,
            undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
            tiles: [
                Tile(id: 1, suit: .dots, rank: 5).snapshot(at: p(0)),
                Tile(id: 2, suit: .dots, rank: 5).snapshot(at: p(4)),
                Tile(id: 3, suit: .bamboo, rank: 1).snapshot(at: p(8)),
                Tile(id: 4, suit: .characters, rank: 9).snapshot(at: p(12)),
            ]
        )
    }

    // MARK: - Full games

    func test_freshBoards_playToAWin_classicAndArcade_bothRules() {
        for layout in [LayoutCatalog.garden, LayoutCatalog.blossom] {
            for rules in MatchRules.allCases {
                let clock = ManualClock()
                let game = GameState(layout: layout, rules: rules, clock: clock.read)
                clock.advance(42)
                game.now = clock.nowValue
                solveAndPlay(game)

                XCTAssertTrue(game.didWin, "\(layout.id)/\(rules)")
                XCTAssertFalse(game.didDeadlock)
                XCTAssertEqual(game.remainingTiles, 0)
                XCTAssertEqual(game.matches, layout.tileCount / 2)
                XCTAssertGreaterThan(game.score, 0)
                XCTAssertFalse(game.isClockRunning, "the clock stops on a win")
                clock.advance(1_000)
                game.now = clock.nowValue
                XCTAssertEqual(game.elapsed, 42, accuracy: 0.001)

                let result = game.result()
                XCTAssertTrue(result.won)
                XCTAssertEqual(result.mode, layout.mode)
                XCTAssertEqual(result.startingTileCount, layout.tileCount)
                XCTAssertTrue(result.usedNoTools)

                // A finished game accepts nothing.
                XCTAssertFalse(game.canUndo)
                XCTAssertFalse(game.useUndo())
                XCTAssertNil(game.useHint())
                XCTAssertFalse(game.useShuffle())
                XCTAssertFalse(game.rescueFromDeadlock())
                XCTAssertFalse(game.shouldPersistSnapshot,
                               "a cleared game must never be offered as Resume")
            }
        }
    }

    func test_restoredMidGame_canBePlayedToAFullClear() throws {
        let game = GameState(layout: LayoutCatalog.turtle, rules: .american)
        let solution = try XCTUnwrap(ProofSolver.solve(game.board, rules: .american))
        play(Array(solution.prefix(10)), on: game)
        XCTAssertTrue(game.shouldPersistSnapshot)

        let restored = try XCTUnwrap(GameState.restored(from: game.snapshot()))
        XCTAssertEqual(restored.remainingTiles, 144 - 20)
        play(Array(solution.dropFirst(10)), on: restored)

        XCTAssertTrue(restored.didWin)
        XCTAssertEqual(restored.remainingTiles, 0)
        XCTAssertEqual(restored.matches, 72)
        XCTAssertTrue(restored.result().won)
    }

    // MARK: - Taps

    func test_tapOnACoveredTile_isIgnored_andBreaksAnActiveCombo() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        game.tap(tileId: b.tile.id)
        XCTAssertEqual(game.combo, 1)

        let covered = try XCTUnwrap(game.board.placedTiles.first {
            !game.board.isFree(at: $0.position)
        })
        // No selection: a blocked tap is a no-op.
        guard case .ignored = game.tap(tileId: covered.tile.id) else {
            return XCTFail("a blocked tile must not be selectable")
        }
        XCTAssertNil(game.selectedTileId)
        XCTAssertEqual(game.combo, 1, "a stray tap with nothing selected doesn't cost the combo")

        // With a selection: the blocked tap is a wrong move.
        let free = try XCTUnwrap(game.board.freeTiles().first)
        game.tap(tileId: free.tile.id)
        guard case .ignored = game.tap(tileId: covered.tile.id) else {
            return XCTFail("a blocked tile must not be selectable")
        }
        XCTAssertEqual(game.combo, 0)
        XCTAssertEqual(game.selectedTileId, free.tile.id, "the selection stays put")
        XCTAssertEqual(game.remainingTiles, 142)
    }

    func test_tapOnAnUnknownTileId_isIgnored() {
        let game = GameState(layout: LayoutCatalog.pebble)
        guard case .ignored = game.tap(tileId: 9_999) else {
            return XCTFail("unknown ids are ignored")
        }
        XCTAssertNil(game.selectedTileId)
    }

    func test_tappingTheSameTileTwice_deselects() throws {
        let game = GameState(layout: LayoutCatalog.pebble)
        let tile = try XCTUnwrap(game.board.freeTiles().first)
        guard case .selected = game.tap(tileId: tile.tile.id) else { return XCTFail() }
        XCTAssertEqual(game.selectedTileId, tile.tile.id)
        guard case .deselected = game.tap(tileId: tile.tile.id) else { return XCTFail() }
        XCTAssertNil(game.selectedTileId)
        XCTAssertEqual(game.remainingTiles, LayoutCatalog.pebble.tileCount)
    }

    func test_whilePaused_everyInputIsRefused_andNothingChanges() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        game.tap(tileId: b.tile.id)
        let score = game.score
        let tiles = Set(game.board.placedTiles)

        game.isPaused = true
        let free = try XCTUnwrap(game.board.freeTiles().first)
        guard case .ignored = game.tap(tileId: free.tile.id) else {
            return XCTFail("taps are ignored while paused")
        }
        XCTAssertNil(game.useHint())
        XCTAssertFalse(game.useShuffle())
        XCTAssertFalse(game.useUndo())

        XCTAssertEqual(game.score, score)
        XCTAssertEqual(Set(game.board.placedTiles), tiles)
        XCTAssertEqual(game.hintsUsed + game.shufflesUsed + game.undosUsed, 0)
        XCTAssertNil(game.selectedTileId)
        XCTAssertTrue(game.canUndo, "the match is still undoable after resuming")
        XCTAssertTrue(game.shouldPersistSnapshot, "a paused live game is still worth saving")

        game.isPaused = false
        XCTAssertTrue(game.useUndo())
    }

    // MARK: - Tools

    func test_scoreNeverGoesNegative_underRepeatedPenalties() {
        let game = GameState(layout: LayoutCatalog.garden)
        XCTAssertEqual(game.score, 0)
        for _ in 0..<3 {
            XCTAssertNotNil(game.useHint())
            XCTAssertEqual(game.score, 0)
            XCTAssertTrue(game.useShuffle())
            XCTAssertEqual(game.score, 0)
        }
        while game.canUndo {
            XCTAssertTrue(game.useUndo())
            XCTAssertEqual(game.score, 0)
        }
        XCTAssertEqual(game.hintsUsed, 3)
        XCTAssertEqual(game.shufflesUsed, 3)
        XCTAssertEqual(game.undosUsed, 6)
    }

    func test_shuffle_keepsTheTiles_clearsSelectionAndHint_andTellsTheScene() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        // Bank score so the penalty is visible.
        for _ in 0..<3 {
            let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
            game.tap(tileId: a.tile.id)
            game.tap(tileId: b.tile.id)
        }
        let tilesBefore = Set(game.board.tiles.values)
        let positionsBefore = Set(game.board.tiles.keys)
        game.useHint()
        let scoreBefore = game.score
        let free = try XCTUnwrap(game.board.freeTiles().first)
        game.tap(tileId: free.tile.id)
        XCTAssertNotNil(game.selectedTileId)

        XCTAssertTrue(game.useShuffle())

        XCTAssertEqual(game.shuffleGeneration, 1)
        XCTAssertEqual(game.shufflesUsed, 1)
        XCTAssertNil(game.selectedTileId)
        XCTAssertNil(game.hintedPair)
        XCTAssertEqual(game.score, scoreBefore - ScoreEngine.shufflePenalty)
        XCTAssertEqual(Set(game.board.tiles.values), tilesBefore, "same tiles, re-dealt")
        XCTAssertEqual(game.board.tiles.count, positionsBefore.count)
        XCTAssertTrue(Set(game.board.tiles.keys).isSubset(of: Set(game.board.layout.positions)))
        XCTAssertFalse(game.didDeadlock)
        XCTAssertNotNil(ProofSolver.solve(game.board, rules: game.rules),
                        "a shuffled board must still be clearable")
    }

    func test_undoAfterAHint_chargesOnlyTheUndoPenalty_andResetsCombo() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        for _ in 0..<2 {
            let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
            game.tap(tileId: a.tile.id)
            game.tap(tileId: b.tile.id)
        }
        XCTAssertEqual(game.combo, 2)
        game.useHint()
        let afterHint = game.score
        let tiles = Set(game.board.placedTiles)

        XCTAssertTrue(game.useUndo(), "the hint is the last action")

        XCTAssertEqual(game.score, max(0, afterHint - ScoreEngine.undoPenalty),
                       "undoing a hint refunds nothing and charges the undo")
        XCTAssertEqual(game.combo, 0)
        XCTAssertEqual(game.matches, 2, "the matches before the hint stay")
        XCTAssertEqual(Set(game.board.placedTiles), tiles)
        XCTAssertNil(game.hintedPair)
        XCTAssertEqual(game.hintsUsed, 1, "the hint was still used")
    }

    func test_undoAfterAShuffle_doesNotRewindTheShuffle() throws {
        let game = GameState(layout: LayoutCatalog.garden)
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        game.tap(tileId: b.tile.id)
        game.useShuffle()
        let shuffled = Set(game.board.placedTiles)
        let score = game.score

        XCTAssertTrue(game.useUndo())

        XCTAssertEqual(Set(game.board.placedTiles), shuffled)
        XCTAssertEqual(game.score, max(0, score - ScoreEngine.undoPenalty))
        XCTAssertEqual(game.matches, 1)
        // The match before the shuffle is next in line.
        XCTAssertTrue(game.useUndo())
        XCTAssertEqual(game.matches, 0)
        XCTAssertEqual(game.remainingTiles, 144)
    }

    // MARK: - Deadlock

    func test_matchIntoADeadEnd_stopsTheClock_andUndoRestartsIt() throws {
        let clock = ManualClock()
        let game = try XCTUnwrap(GameState.restored(from: pairPlusTwoSinglesSave(),
                                                    clock: clock.read))
        XCTAssertFalse(game.didDeadlock)
        XCTAssertTrue(game.isClockRunning)
        clock.advance(5)
        game.now = clock.nowValue

        play([(1, 2)], on: game)
        XCTAssertTrue(game.didDeadlock)
        XCTAssertFalse(game.didWin)
        XCTAssertFalse(game.isClockRunning)
        XCTAssertFalse(game.shouldPersistSnapshot, "a dead end is not offered as Resume")
        guard case .ignored = game.tap(tileId: 3) else {
            return XCTFail("a deadlocked board accepts no taps")
        }
        XCTAssertNil(game.useHint())
        XCTAssertFalse(game.useShuffle(), "plain shuffle is refused; the rescue is the way out")

        clock.advance(100)            // time spent staring at the dead end
        game.now = clock.nowValue
        XCTAssertEqual(game.elapsed, 35, accuracy: 0.001)

        XCTAssertTrue(game.useUndo())
        XCTAssertFalse(game.didDeadlock)
        XCTAssertTrue(game.isClockRunning)
        XCTAssertEqual(game.remainingTiles, 4)
        clock.advance(2)
        game.now = clock.nowValue
        XCTAssertEqual(game.elapsed, 37, accuracy: 0.001,
                       "the dead-end time isn't counted; play time resumes")
    }

    func test_rescue_whenNoShuffleCanHelp_leavesEverythingUntouched() throws {
        let game = try XCTUnwrap(GameState.restored(from: pairPlusTwoSinglesSave()))
        play([(1, 2)], on: game)
        XCTAssertTrue(game.didDeadlock)
        let tiles = Set(game.board.placedTiles)
        let score = game.score

        XCTAssertFalse(game.rescueFromDeadlock(),
                       "two tiles that match nothing can never be rescued")

        XCTAssertTrue(game.didDeadlock)
        XCTAssertEqual(Set(game.board.placedTiles), tiles)
        XCTAssertEqual(game.score, score, "no penalty for a shuffle that couldn't happen")
        XCTAssertEqual(game.shufflesUsed, 0)
        XCTAssertEqual(game.shuffleGeneration, 0)
        XCTAssertFalse(game.isClockRunning)
    }

    func test_rescue_onALiveGame_isRefusedAndChangesNothing() {
        let game = GameState(layout: LayoutCatalog.garden)
        let tiles = Set(game.board.placedTiles)

        XCTAssertFalse(game.rescueFromDeadlock())

        XCTAssertEqual(Set(game.board.placedTiles), tiles)
        XCTAssertEqual(game.shufflesUsed, 0)
        XCTAssertEqual(game.shuffleGeneration, 0)
        XCTAssertEqual(game.score, 0)
    }

    // MARK: - Shuffle never strands the player (property-style)

    /// Twenty deals across Classic and Arcade, both rule sets: play part
    /// of each board with random legal moves (which can dig into a dead
    /// end, as a real player can), then use the tool the game offers —
    /// Shuffle while live, the rescue when deadlocked. Whatever results
    /// must be provably clearable.
    func test_shuffleOrRescue_alwaysLeavesAClearableBoard() {
        var rng = SystemRandomNumberGenerator()
        let layouts = [LayoutCatalog.garden, LayoutCatalog.turtle] + LayoutCatalog.arcadeLayouts
        for run in 0..<20 {
            let layout = layouts[run % layouts.count]
            let rules: MatchRules = run.isMultiple(of: 2) ? .american : .strict
            let game = GameState(layout: layout, rules: rules)
            let movesToPlay = Int.random(in: 1...(layout.tileCount / 4), using: &rng)
            for _ in 0..<movesToPlay {
                let pairs = Solver.availablePairs(in: game.board, rules: rules)
                guard let (a, b) = pairs.randomElement(using: &rng), !game.didDeadlock else { break }
                game.tap(tileId: a.tile.id)
                game.tap(tileId: b.tile.id)
            }
            if game.didWin { continue }
            if game.didDeadlock {
                XCTAssertTrue(game.rescueFromDeadlock(),
                              "run \(run) \(layout.id)/\(rules): rescue failed with \(game.remainingTiles) tiles")
            } else {
                XCTAssertTrue(game.useShuffle())
            }
            XCTAssertFalse(game.didDeadlock, "run \(run)")
            XCTAssertNotNil(ProofSolver.solve(game.board, rules: rules),
                            "run \(run) \(layout.id)/\(rules): shuffled board is not clearable")
        }
    }

    // MARK: - Restore edge cases

    func test_restore_rejectsUnknownRules() {
        let saved = GameState(layout: LayoutCatalog.pebble).snapshot()
        let bad = SavedGame(layoutId: saved.layoutId, rulesRaw: "hongkong",
                            elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0, matches: 0,
                            undosUsed: 0, hintsUsed: 0, shufflesUsed: 0, tiles: saved.tiles)
        XCTAssertNil(GameState.restored(from: bad))
    }

    func test_restore_rejectsAnUnknownSuit() {
        let saved = GameState(layout: LayoutCatalog.pebble).snapshot()
        var tiles = saved.tiles
        let t = tiles[0]
        tiles[0] = .init(id: t.id, suit: "jokers", rank: t.rank, x: t.x, y: t.y, z: t.z)
        let bad = SavedGame(layoutId: saved.layoutId, rulesRaw: saved.rulesRaw,
                            elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0, matches: 0,
                            undosUsed: 0, hintsUsed: 0, shufflesUsed: 0, tiles: tiles)
        XCTAssertNil(GameState.restored(from: bad))
    }

    /// A save whose tiles sit outside the layout (a layout reshaped by an
    /// update, or a damaged file) used to trip `Board`'s precondition and
    /// crash the app on Resume. It must be rejected instead.
    func test_restore_rejectsTilesOffTheLayout_insteadOfCrashing() {
        let saved = GameState(layout: LayoutCatalog.pebble).snapshot()
        var tiles = saved.tiles
        let t = tiles[0]
        tiles[0] = .init(id: t.id, suit: t.suit, rank: t.rank, x: 999, y: 999, z: 9)
        let bad = SavedGame(layoutId: saved.layoutId, rulesRaw: saved.rulesRaw,
                            elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0, matches: 0,
                            undosUsed: 0, hintsUsed: 0, shufflesUsed: 0, tiles: tiles)
        XCTAssertNil(GameState.restored(from: bad))

        // Same tiles saved against a different layout's geometry.
        let wrongLayout = SavedGame(layoutId: .ring, rulesRaw: saved.rulesRaw,
                                    elapsedSeconds: 0, score: 0, combo: 0, bestCombo: 0,
                                    matches: 0, undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                                    tiles: GameState(layout: LayoutCatalog.garden).snapshot().tiles)
        XCTAssertNil(GameState.restored(from: wrongLayout))
    }

    func test_shouldPersistSnapshot_onlyForALiveGameWithProgress() throws {
        let game = GameState(layout: LayoutCatalog.pebble)
        XCTAssertFalse(game.shouldPersistSnapshot, "an untouched deal isn't worth resuming")
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: game.board, rules: game.rules))
        game.tap(tileId: a.tile.id)
        game.tap(tileId: b.tile.id)
        XCTAssertEqual(game.shouldPersistSnapshot, !game.didDeadlock)
        game.restart()
        XCTAssertFalse(game.shouldPersistSnapshot, "restart drops the progress")
    }
}
