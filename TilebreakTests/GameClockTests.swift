import XCTest
@testable import Tilebreak

/// Regression tests for the elapsed-time clock.
///
/// The bug these pin down: elapsed time used to be derived from a single
/// `startedAt` date minus an accumulated pause total, and `isPaused`'s
/// `didSet` re-stamped the pause-start on *every* assignment. iOS
/// delivers `.inactive` on the way into the foreground as well as out of
/// it, so returning from the background re-stamped the pause start to
/// "now" and banked the whole background interval as play time. A game
/// backgrounded at 0:04 came back reading 1:04.
@MainActor
final class GameClockTests: XCTestCase {

    /// Manually-advanced clock so transitions are deterministic.
    private final class TestClock: @unchecked Sendable {
        private var current: Date
        init(_ start: Date = Date(timeIntervalSince1970: 1_000_000)) { current = start }
        var nowValue: Date { current }
        func advance(_ seconds: TimeInterval) { current += seconds }
        var read: @Sendable () -> Date { { [self] in current } }
    }

    /// Builds a game on the injected clock and syncs the view-layer tick.
    private func makeGame(_ clock: TestClock) -> GameState {
        GameState(layout: LayoutCatalog.garden, rules: .american, clock: clock.read)
    }

    /// Mimics the view's 0.25s tick, which is what drives `elapsed` while running.
    private func tick(_ game: GameState, _ clock: TestClock) {
        game.now = clock.nowValue
    }

    // MARK: - The reproduced bug

    func test_backgroundThenForeground_doesNotBankBackgroundTimeAsPlayTime() {
        let clock = TestClock()
        let game = makeGame(clock)

        clock.advance(4)
        tick(game, clock)
        XCTAssertEqual(game.elapsed, 4, accuracy: 0.001)

        // Going to background: iOS delivers .inactive then .background,
        // and GameView pauses on any non-active phase — so pause is set
        // twice. This double-set is what used to corrupt the baseline.
        game.isPaused = true
        game.isPaused = true

        clock.advance(60)          // 60s spent in the background
        tick(game, clock)

        // Returning to the foreground delivers .inactive *again* before
        // .active, so GameView pauses a third time.
        game.isPaused = true
        tick(game, clock)

        XCTAssertEqual(game.elapsed, 4, accuracy: 0.001,
                       "Background time must not count as play time")

        // Player taps Resume.
        game.isPaused = false
        clock.advance(10)
        tick(game, clock)
        XCTAssertEqual(game.elapsed, 14, accuracy: 0.001)
    }

    func test_repeatedPauseSetTrue_isIdempotent() {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(5); tick(game, clock)

        game.isPaused = true
        for _ in 0..<10 {
            clock.advance(3)
            tick(game, clock)
            game.isPaused = true       // must not re-stamp the baseline
        }
        XCTAssertEqual(game.elapsed, 5, accuracy: 0.001)
    }

    func test_repeatedResume_doesNotDoubleCount() {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(5); tick(game, clock)
        game.isPaused = true
        clock.advance(20)

        game.isPaused = false
        game.startClock()              // stray duplicate resume
        game.startClock()
        clock.advance(10); tick(game, clock)

        XCTAssertEqual(game.elapsed, 15, accuracy: 0.001)
    }

    // MARK: - Navigation / sheet presentation

    func test_navigatingAway_stopsClock_andReturningResumesIt() {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(8); tick(game, clock)

        // onDisappear
        game.stopClock()
        XCTAssertFalse(game.isClockRunning)

        clock.advance(120)             // two minutes elsewhere in the app
        tick(game, clock)
        XCTAssertEqual(game.elapsed, 8, accuracy: 0.001,
                       "Time off-screen must not accrue")

        // onAppear
        game.startClock()
        clock.advance(7); tick(game, clock)
        XCTAssertEqual(game.elapsed, 15, accuracy: 0.001)
    }

    func test_stopClock_isIdempotent() {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(6); tick(game, clock)

        game.stopClock()
        clock.advance(30)
        game.stopClock()               // second delivery must be a no-op
        game.stopClock()
        tick(game, clock)

        XCTAssertEqual(game.elapsed, 6, accuracy: 0.001)
    }

    // MARK: - Termination and relaunch

    func test_snapshotRestore_doesNotCountTimeTheAppWasClosed() throws {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(45); tick(game, clock)

        // App is backgrounded and snapshotted, then terminated.
        game.stopClock()
        let saved = game.snapshot()
        XCTAssertEqual(saved.elapsedSeconds, 45, accuracy: 0.001)

        // Hours pass with the app closed.
        clock.advance(6 * 3600)

        let restored = try XCTUnwrap(
            GameState.restored(from: saved, clock: clock.read)
        )
        tick(restored, clock)
        XCTAssertEqual(restored.elapsed, 45, accuracy: 0.001,
                       "Time the app was closed must not be counted")

        clock.advance(5); tick(restored, clock)
        XCTAssertEqual(restored.elapsed, 50, accuracy: 0.001)
    }

    // MARK: - End of game

    func test_clockFreezesOnWin() throws {
        let clock = TestClock()
        // A two-tile layout wins after a single match.
        let game = GameState(layout: LayoutCatalog.garden, rules: .american, clock: clock.read)
        clock.advance(10); tick(game, clock)

        // Drive to a win by matching every available pair. Greedy
        // pairing regularly strands a solvable board, which used to make
        // this test skip itself. It doesn't have to: a stranded board is
        // a deadlock, and the rescue shuffle exists precisely so that is
        // never the end of the game — so take the rescue and play on.
        // That makes the clock assertions below run every time, and
        // asserts the thing a player cares about most: any board can be
        // played to a clear.
        var guardCount = 0
        while !game.didWin && guardCount < 200 {
            guardCount += 1
            if let (a, b) = Solver.suggestPair(in: game.board, rules: game.rules) {
                _ = game.tap(tileId: a.tile.id)
                _ = game.tap(tileId: b.tile.id)
            } else {
                guard game.didDeadlock, game.rescueFromDeadlock() else {
                    return XCTFail("Stranded board must be rescuable, not a dead end")
                }
            }
        }
        XCTAssertTrue(game.didWin, "Every board must be playable to a clear")

        let atWin = game.elapsed
        XCTAssertFalse(game.isClockRunning, "Winning must stop the clock")
        clock.advance(300); tick(game, clock)
        XCTAssertEqual(game.elapsed, atWin, accuracy: 0.001,
                       "Elapsed must stay frozen on the end screen")
    }

    func test_restart_resetsClockToZero() {
        let clock = TestClock()
        let game = makeGame(clock)
        clock.advance(90)
        game.isPaused = true
        tick(game, clock)

        game.restart()
        tick(game, clock)
        XCTAssertEqual(game.elapsed, 0, accuracy: 0.001)
        XCTAssertTrue(game.isClockRunning)
        XCTAssertFalse(game.isPaused)

        clock.advance(12); tick(game, clock)
        XCTAssertEqual(game.elapsed, 12, accuracy: 0.001)
    }

    // MARK: - Speed bonus

    func test_speedBonus_ignoresPausedTime() {
        let clock = TestClock()
        let game = makeGame(clock)

        // Pause for a long while before the first match. Because match
        // timing is measured in elapsed (not wall clock), the pause must
        // not burn down the speed bonus.
        game.isPaused = true
        clock.advance(600)
        game.isPaused = false
        tick(game, clock)

        guard let (a, b) = Solver.suggestPair(in: game.board, rules: game.rules) else {
            return XCTFail("Fresh board must have a playable pair")
        }
        _ = game.tap(tileId: a.tile.id)
        _ = game.tap(tileId: b.tile.id)

        XCTAssertEqual(game.score, ScoreEngine.award(combo: 1, secondsSinceLastMatch: 0),
                       "A match made immediately after unpausing keeps the full speed bonus")
    }
}
