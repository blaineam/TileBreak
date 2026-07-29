import XCTest
@testable import Tilebreak

/// Hermetic tests for `GameState` (the full tap/match/score/undo state
/// machine — 0% covered before these) and the pure `ScoreEngine` math.
@MainActor
final class GameStateTests: XCTestCase {

    /// Taps a Solver-suggested valid pair and returns the awarded outcome.
    @discardableResult
    private func matchOnePair(_ state: GameState) -> TapOutcome {
        guard let (a, b) = Solver.suggestPair(in: state.board, rules: state.rules) else {
            XCTFail("Fresh SolvableGenerator board must have a playable pair")
            return .ignored
        }
        guard case .selected = state.tap(tileId: a.tile.id) else {
            XCTFail("First tap on a free tile must select it")
            return .ignored
        }
        return state.tap(tileId: b.tile.id)
    }

    func test_scoreEngine_multiplier_and_award_math() {
        XCTAssertEqual(ScoreEngine.multiplier(forCombo: 1), 1.0)
        XCTAssertEqual(ScoreEngine.multiplier(forCombo: 2), 1.25)
        XCTAssertEqual(ScoreEngine.multiplier(forCombo: 100), 5.0, "multiplier caps at 5x")

        // Instant match: full time bonus. (100 + 200*5) * 1.0
        XCTAssertEqual(ScoreEngine.award(combo: 1, secondsSinceLastMatch: 0), 1100)
        // Slow match: bonus floor at zero. 100 * 1.0
        XCTAssertEqual(ScoreEngine.award(combo: 1, secondsSinceLastMatch: 9999), 100)
        // Combo applies multiplicatively. (100 + 1000) * 1.25
        XCTAssertEqual(ScoreEngine.award(combo: 2, secondsSinceLastMatch: 0), 1375)
    }

    func test_tap_select_match_scores_and_advances_combo() {
        let state = GameState()
        let before = state.remainingTiles

        let outcome = matchOnePair(state)
        guard case .matched = outcome else {
            return XCTFail("Suggested pair must produce .matched, got \(outcome)")
        }

        XCTAssertEqual(state.remainingTiles, before - 2)
        XCTAssertEqual(state.matches, 1)
        XCTAssertEqual(state.combo, 1)
        XCTAssertEqual(state.bestCombo, 1)
        XCTAssertGreaterThan(state.score, 0)
        XCTAssertEqual(state.lastAward, state.score, "First match: award == total score")
        XCTAssertNil(state.selectedTileId)
        XCTAssertTrue(state.canUndo)
    }

    func test_invalid_pair_breaks_combo_and_moves_selection() {
        let state = GameState()
        matchOnePair(state)
        XCTAssertEqual(state.combo, 1)

        // Find two free tiles that do NOT match — tap them in sequence.
        let free = state.board.placedTiles.filter { state.board.isFree(at: $0.position) }
        guard let first = free.first,
              let second = free.first(where: {
                  $0.tile.id != first.tile.id && !state.rules.matches(first.tile, $0.tile)
              })
        else { return XCTFail("Board should expose a non-matching free pair") }

        guard case .selected = state.tap(tileId: first.tile.id) else {
            return XCTFail("First tap must select")
        }
        guard case .invalid = state.tap(tileId: second.tile.id) else {
            return XCTFail("Non-matching free pair must report .invalid")
        }
        XCTAssertEqual(state.combo, 0, "Invalid pair must break the streak")
        XCTAssertEqual(state.selectedTileId, second.tile.id, "Selection moves to the new tile")
        // Tapping the selected tile again deselects it.
        guard case .deselected = state.tap(tileId: second.tile.id) else {
            return XCTFail("Tapping the selected tile must deselect")
        }
        XCTAssertNil(state.selectedTileId)
    }

    func test_undo_restores_tiles_and_charges_penalty() {
        let state = GameState()
        let before = state.remainingTiles
        matchOnePair(state)
        let scoreAfterMatch = state.score
        let award = state.lastAward

        XCTAssertTrue(state.useUndo())

        XCTAssertEqual(state.remainingTiles, before, "Both tiles restored")
        XCTAssertEqual(state.matches, 0)
        XCTAssertEqual(state.combo, 0)
        XCTAssertEqual(state.score, max(0, scoreAfterMatch - award - ScoreEngine.undoPenalty))
        XCTAssertEqual(state.undosUsed, 1)
        XCTAssertFalse(state.canUndo, "History is empty again")
        XCTAssertFalse(state.useUndo(), "Undo with no history must refuse")
    }

    func test_hint_highlights_valid_pair_and_charges_penalty() {
        let state = GameState()
        matchOnePair(state)              // bank some score so the penalty is visible
        let scoreBefore = state.score

        let pair = state.useHint()

        XCTAssertNotNil(pair)
        XCTAssertEqual(state.hintsUsed, 1)
        XCTAssertEqual(state.score, max(0, scoreBefore - ScoreEngine.hintPenalty))
        let tiles = state.board.placedTiles
        let a = tiles.first { $0.tile.id == pair!.0 }
        let b = tiles.first { $0.tile.id == pair!.1 }
        XCTAssertNotNil(a); XCTAssertNotNil(b)
        XCTAssertTrue(state.rules.matches(a!.tile, b!.tile), "Hinted pair must be a legal match")
        // The next tap clears the highlight.
        _ = state.tap(tileId: pair!.0)
        XCTAssertNil(state.hintedPair)
    }

    func test_snapshot_restore_roundtrip_preserves_progress() throws {
        let state = GameState()
        matchOnePair(state)
        matchOnePair(state)

        let saved = state.snapshot()
        let restored = try XCTUnwrap(GameState.restored(from: saved))

        XCTAssertEqual(restored.score, state.score)
        XCTAssertEqual(restored.combo, state.combo)
        XCTAssertEqual(restored.bestCombo, state.bestCombo)
        XCTAssertEqual(restored.matches, 2)
        XCTAssertEqual(restored.remainingTiles, state.remainingTiles)
        XCTAssertEqual(restored.layoutId, state.layoutId)
        XCTAssertEqual(restored.rules, state.rules)
        XCTAssertEqual(restored.elapsed, state.elapsed, accuracy: 1.0)
        // The restored game must still be playable.
        guard case .matched = matchOnePair(restored) else {
            return XCTFail("Restored board must accept a valid match")
        }
        XCTAssertEqual(restored.matches, 3)
    }

    /// The end-of-game dead end: the last two tiles match, but one is
    /// stacked on the other so neither can ever be played. The rescue
    /// shuffle has to get the player out of it — before the fix it
    /// failed here and the game ended itself with tiles still on the
    /// board, never offering a way to finish.
    func test_rescue_shuffle_frees_a_last_pair_stacked_on_itself() throws {
        let state = try XCTUnwrap(GameState.restored(from: stackedLastPairSave()))

        XCTAssertTrue(state.didDeadlock,
                      "A board whose last pair is buried has no moves")
        XCTAssertFalse(state.isClockRunning,
                       "The clock shouldn't run on a board that can't be played")

        let before = state.score
        XCTAssertTrue(state.rescueFromDeadlock(), "Rescue must free the pair")
        XCTAssertFalse(state.didDeadlock)
        XCTAssertEqual(state.remainingTiles, 2, "Rescue must not eat tiles")
        XCTAssertEqual(state.score, before - ScoreEngine.shufflePenalty)
        XCTAssertEqual(state.shufflesUsed, 1)
        XCTAssertEqual(state.shuffleGeneration, 1,
                       "The scene has to be told the tiles moved")
        XCTAssertTrue(state.isClockRunning, "A rescued game is live again")
        XCTAssertFalse(Solver.availablePairs(in: state.board, rules: state.rules).isEmpty)

        // And the freed pair is actually matchable through the normal
        // tap path, which is what "the player can finish" means.
        let (a, b) = try XCTUnwrap(Solver.suggestPair(in: state.board,
                                                      rules: state.rules))
        state.tap(tileId: a.tile.id)
        guard case .matched = state.tap(tileId: b.tile.id) else {
            return XCTFail("Rescued board must accept the match")
        }
        XCTAssertTrue(state.didWin)
    }

    /// A save holding exactly two matching tiles, one covering the other.
    private func stackedLastPairSave() -> SavedGame {
        let layout = LayoutCatalog.garden
        let occupied = Set(layout.positions)
        var stacked: (Position, Position)?
        for p in layout.positions {
            let covers = (-1...1).flatMap { dx in
                (-1...1).map { dy in Position(x: p.x + dx, y: p.y + dy, z: p.z + 1) }
            }
            if let above = covers.first(where: { occupied.contains($0) }) {
                stacked = (p, above)
                break
            }
        }
        let (low, high) = stacked!
        return SavedGame(
            layoutId: .garden,
            rulesRaw: MatchRules.american.rawValue,
            elapsedSeconds: 120,
            score: 5000,
            combo: 0,
            bestCombo: 3,
            matches: 70,
            undosUsed: 0,
            hintsUsed: 0,
            shufflesUsed: 0,
            tiles: [
                Tile(id: 1, suit: .dots, rank: 5).snapshot(at: low),
                Tile(id: 2, suit: .dots, rank: 5).snapshot(at: high),
            ]
        )
    }
}
