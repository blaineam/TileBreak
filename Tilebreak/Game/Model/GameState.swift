import Foundation
import Observation

/// Top-level observable state for an active game.
@Observable
@MainActor
final class GameState {
    private(set) var board: Board
    let layoutName: String
    let layoutId: Layout.ID
    /// Which mode this game belongs to. Drives which score table and
    /// achievement counters the result lands in.
    let mode: GameMode
    /// Tiles this board started with — not assumed to be 144.
    let startingTileCount: Int

    /// Currently selected tile id, if any.
    private(set) var selectedTileId: Int?

    /// Pair of tile ids currently flagged by a Hint, for visual highlight.
    private(set) var hintedPair: (Int, Int)?

    // MARK: - Clock
    //
    // Elapsed time uses an explicit accumulated model rather than being
    // derived from a single start date:
    //
    //   elapsed = accrued + (now - runningSince)
    //
    // `accrued` banks every completed running interval; `runningSince`
    // marks the start of the current one and is nil whenever the clock
    // is stopped. Nothing is derived from the moment the game began, so
    // a wall-clock gap the app didn't observe — backgrounding, an
    // in-app navigation, termination and relaunch — cannot leak into
    // the total. Both transitions are idempotent, so a lifecycle event
    // delivered twice (iOS sends `.inactive` on the way *into* the
    // foreground as well as out of it) is harmless.

    /// Wall clock, injectable so tests can drive transitions deterministically.
    @ObservationIgnored private let clock: @Sendable () -> Date

    /// Time banked from previously-completed running intervals.
    private var accrued: TimeInterval = 0
    /// Start of the currently-running interval; nil while stopped.
    private var runningSince: Date?

    /// Ticked by a timer on the view layer. `elapsed` reads this while
    /// running so SwiftUI observation redraws the HUD each tick.
    var now: Date

    /// True while a pause overlay is showing. Gates input and stops the
    /// clock. The `oldValue` guard matters: without it a repeated
    /// `isPaused = true` would restart the pause interval and silently
    /// bank the time already spent paused as *played* time.
    var isPaused: Bool = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused { stopClock() } else { startClock() }
        }
    }

    /// True while the clock is accumulating.
    var isClockRunning: Bool { runningSince != nil }

    /// Stops the clock and banks the interval. Idempotent.
    func stopClock() {
        guard let since = runningSince else { return }
        now = clock()
        accrued += max(0, now.timeIntervalSince(since))
        runningSince = nil
    }

    /// Starts the clock. Idempotent, and a no-op once the game is over
    /// or while a pause overlay is up, so a stray lifecycle event can't
    /// resume a game the player hasn't resumed.
    func startClock() {
        guard runningSince == nil, !didWin, !didDeadlock, !isPaused else { return }
        now = clock()
        runningSince = now
    }

    /// Running score, never negative.
    private(set) var score: Int = 0
    /// Current consecutive-match streak. Resets on invalid pair or undo.
    private(set) var combo: Int = 0
    private(set) var bestCombo: Int = 0

    /// Total successful matches so far.
    private(set) var matches: Int = 0
    /// `elapsed` at the last successful match. Stored as elapsed rather
    /// than a wall-clock date so time the player spent backgrounded or
    /// paused doesn't silently burn down their speed bonus.
    private var lastMatchElapsed: TimeInterval = 0

    /// Counts of action usage; surfaced on the end screen.
    private(set) var undosUsed: Int = 0
    private(set) var hintsUsed: Int = 0
    private(set) var shufflesUsed: Int = 0
    /// Score awarded by the most recent match. Used for popup magnitude.
    private(set) var lastAward: Int = 0
    /// Monotonic counter that bumps every time the board is re-laid by a
    /// shuffle. The view observes this to trigger a scene refresh.
    private(set) var shuffleGeneration: Int = 0
    /// Bumps every time Undo puts a matched pair back on the board. The
    /// view observes this to redraw the restored tiles — without it they
    /// came back in the model only: invisible, untappable, and still
    /// counted in "Left", so the board could never be cleared.
    private(set) var undoGeneration: Int = 0

    private(set) var didWin: Bool = false
    private(set) var didDeadlock: Bool = false

    /// Move history used by Undo. Each entry records the pair removed
    /// and the score award so undo can restore both.
    private var history: [Move] = []

    let rules: MatchRules

    init(layout: Layout = LayoutCatalog.garden,
         rules: MatchRules = .american,
         clock: @escaping @Sendable () -> Date = Date.init) {
        self.board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
        self.layoutName = layout.displayName
        self.layoutId = layout.id
        self.mode = layout.mode
        self.startingTileCount = layout.tileCount
        self.rules = rules
        self.clock = clock
        let start = clock()
        self.now = start
        self.runningSince = start
    }

    var elapsed: TimeInterval {
        guard let since = runningSince else { return accrued }
        return accrued + max(0, now.timeIntervalSince(since))
    }
    var remainingTiles: Int { board.remainingCount }
    var canUndo: Bool { !history.isEmpty && !didWin }

    // MARK: - Tap handling

    @discardableResult
    func tap(tileId: Int) -> TapOutcome {
        guard !didWin, !didDeadlock, !isPaused else { return .ignored }
        // Tapping anywhere clears an active hint.
        if hintedPair != nil { hintedPair = nil }
        guard let placed = board.placedTiles.first(where: { $0.tile.id == tileId })
        else { return .ignored }

        // A tap on a tile that isn't currently free still counts as a
        // "wrong move" and breaks any active combo. Without this the
        // combo could drift through any number of misaimed taps with
        // no penalty, which felt inconsistent because the user could
        // never quite tell when their streak actually broke.
        if !board.isFree(at: placed.position) {
            if selectedTileId != nil { combo = 0 }
            return .ignored
        }

        if let firstId = selectedTileId {
            if firstId == tileId {
                selectedTileId = nil
                return .deselected
            }
            guard let first = board.placedTiles.first(where: { $0.tile.id == firstId })
            else {
                selectedTileId = tileId
                return .selected
            }
            if rules.matches(first.tile, placed.tile) {
                applyMatch(first: first, second: placed)
                return .matched(firstId: first.tile.id, secondId: placed.tile.id)
            } else {
                combo = 0
                selectedTileId = tileId
                return .invalid
            }
        } else {
            selectedTileId = tileId
            return .selected
        }
    }

    private func applyMatch(first: PlacedTile, second: PlacedTile) {
        board.remove(tileId: first.tile.id)
        board.remove(tileId: second.tile.id)
        selectedTileId = nil
        combo += 1
        bestCombo = max(bestCombo, combo)
        matches += 1
        let currentElapsed = elapsed
        let award = ScoreEngine.award(
            combo: combo,
            secondsSinceLastMatch: max(0, currentElapsed - lastMatchElapsed)
        )
        score += award
        lastAward = award
        lastMatchElapsed = currentElapsed
        history.append(.match(first: first, second: second, award: award, comboBefore: combo - 1))

        if board.isClear {
            didWin = true
            stopClock()
        } else {
            evaluateDeadlock()
        }
    }

    private func evaluateDeadlock() {
        didDeadlock = Solver.isDeadlocked(board, rules: rules)
        // Freeze the clock so the end overlay shows a settled time.
        if didDeadlock { stopClock() }
    }

    // MARK: - Tools

    /// Highlights one valid pair. Costs ``ScoreEngine.hintPenalty``.
    @discardableResult
    func useHint() -> (Int, Int)? {
        guard !didWin, !didDeadlock, !isPaused else { return nil }
        guard let (a, b) = Solver.suggestPair(in: board, rules: rules) else { return nil }
        score = max(0, score - ScoreEngine.hintPenalty)
        hintsUsed += 1
        hintedPair = (a.tile.id, b.tile.id)
        history.append(.hint)
        return hintedPair
    }

    /// Reshuffles all remaining tiles. Costs ``ScoreEngine.shufflePenalty``.
    @discardableResult
    func useShuffle() -> Bool {
        guard !didWin, !didDeadlock, !isPaused else { return false }
        Solver.shuffleRemaining(&board, rules: rules)
        score = max(0, score - ScoreEngine.shufflePenalty)
        shufflesUsed += 1
        shuffleGeneration += 1
        selectedTileId = nil
        hintedPair = nil
        history.append(.shuffle)
        // After a shuffle, deadlock state is recomputed in case the
        // shuffler couldn't avoid one (extremely rare).
        evaluateDeadlock()
        return true
    }

    /// Pulls the game out of a deadlock state by reshuffling. Same cost
    /// as the regular shuffle action, but allowed even when didDeadlock
    /// is set so the UI can offer a rescue. Returns true on success
    /// (clears didDeadlock); false if the shuffle still left no moves.
    @discardableResult
    func rescueFromDeadlock() -> Bool {
        guard didDeadlock, !didWin else { return false }
        // Shuffle a copy until one comes back playable, and only commit
        // then. Committing a shuffle that is still deadlocked would move
        // the tiles under the player for no gain — and, because the
        // caller bails out on a false return without bumping
        // shuffleGeneration, would leave the scene drawing the old
        // arrangement of a board that had already changed.
        var rescued: Board?
        for _ in 0..<3 {
            var probe = board
            Solver.shuffleRemaining(&probe, rules: rules)
            if !Solver.isDeadlocked(probe, rules: rules) {
                rescued = probe
                break
            }
        }
        // No penalty for a shuffle that couldn't be performed: nothing
        // about the board changed, so the player owes nothing for it.
        guard let rescued else { return false }
        board = rescued
        score = max(0, score - ScoreEngine.shufflePenalty)
        shufflesUsed += 1
        shuffleGeneration += 1
        selectedTileId = nil
        hintedPair = nil
        history.append(.shuffle)
        // The committed board was verified playable above.
        didDeadlock = false
        // Rescued: the game is live again, so restart the clock.
        startClock()
        return true
    }

    /// Undoes the most recent action.
    /// - Matches: restores both tiles, refunds their award, resets combo.
    /// - Hint / Shuffle: pops the marker only (shuffle cannot be rewound).
    /// Always costs ``ScoreEngine.undoPenalty`` *additional* score and
    /// always resets combo.
    @discardableResult
    func useUndo() -> Bool {
        guard !history.isEmpty, !didWin, !isPaused else { return false }
        let last = history.removeLast()
        switch last {
        case .match(let first, let second, let award, _):
            board.restore(first)
            board.restore(second)
            matches = max(0, matches - 1)
            score = max(0, score - award)
            undoGeneration += 1
        case .hint, .shuffle:
            break
        }
        score = max(0, score - ScoreEngine.undoPenalty)
        undosUsed += 1
        combo = 0
        selectedTileId = nil
        hintedPair = nil
        // Undoing out of a deadlock puts the game back in play, so the
        // clock (stopped by `evaluateDeadlock`) has to start again.
        didDeadlock = false
        startClock()
        return true
    }

    /// True when this game is worth writing to disk for a later Resume:
    /// it is still live (not cleared, not dead-ended) and the player has
    /// made at least one match. An untouched deal isn't worth resuming,
    /// and a finished game must never come back as a Resume prompt.
    var shouldPersistSnapshot: Bool {
        !didWin && !didDeadlock && matches > 0
    }

    /// Builds a snapshot suitable for persistence.
    func snapshot() -> SavedGame {
        SavedGame(
            layoutId: layoutId,
            rulesRaw: rules.rawValue,
            elapsedSeconds: elapsed,
            score: score,
            combo: combo,
            bestCombo: bestCombo,
            matches: matches,
            undosUsed: undosUsed,
            hintsUsed: hintsUsed,
            shufflesUsed: shufflesUsed,
            tiles: board.placedTiles.map { $0.tile.snapshot(at: $0.position) }
        )
    }

    /// Reconstructs a game from a snapshot. Returns nil if the snapshot
    /// references an unknown layout/rules, any tile fails to parse, or a
    /// tile sits on a position the layout doesn't have.
    static func restored(from saved: SavedGame,
                         clock: @escaping @Sendable () -> Date = Date.init) -> GameState? {
        let layout = LayoutCatalog.layout(for: saved.layoutId)
        guard let rules = MatchRules(rawValue: saved.rulesRaw) else { return nil }
        // Positions are checked against the layout here, because `Board`
        // treats an off-layout position as a programmer error and traps —
        // a damaged file (or a layout reshaped by an update) must reject
        // the save, not crash the app on Resume.
        let slots = Set(layout.positions)
        var tiles: [Position: Tile] = [:]
        for snap in saved.tiles {
            guard let tile = Tile(from: snap) else { return nil }
            let position = Position(x: snap.x, y: snap.y, z: snap.z)
            guard slots.contains(position) else { return nil }
            tiles[position] = tile
        }
        let state = GameState(layout: layout, rules: rules, clock: clock)
        state.board = Board(layout: layout, tiles: tiles)
        // Counters are clamped so a damaged file can't make `+= 1` / `+= award` overflow and trap.
        func sane(_ v: Int) -> Int { min(max(0, v), 1_000_000_000_000) }
        state.score = sane(saved.score)
        state.combo = sane(saved.combo)
        state.bestCombo = sane(saved.bestCombo)
        state.matches = sane(saved.matches)
        state.undosUsed = sane(saved.undosUsed)
        state.hintsUsed = sane(saved.hintsUsed)
        state.shufflesUsed = sane(saved.shufflesUsed)
        // Restore elapsed as banked time. Because elapsed is accumulated
        // rather than derived from a start date, the wall-clock gap while
        // the app was closed is simply never counted — no rewinding of a
        // start date, and no way for the gap to leak in.
        // A damaged file can carry inf/negative/huge seconds; the HUD and Game Center
        // paths widen this to Int, so keep it in a sane range (100 hours).
        let banked = saved.elapsedSeconds.isFinite ? min(max(0, saved.elapsedSeconds), 360_000) : 0
        state.accrued = banked
        state.lastMatchElapsed = banked
        // A snapshot is only written for a live game, but restoring one
        // that has no moves left must still land in the deadlock state —
        // that's what puts the shuffle rescue in front of the player
        // instead of a board they can only stare at.
        state.didDeadlock = Solver.isDeadlocked(state.board, rules: rules)
        let resumeAt = state.clock()
        state.now = resumeAt
        state.runningSince = state.didDeadlock ? nil : resumeAt
        return state
    }

    /// Starts over with a fresh deal on the same layout/rules.
    func restart() {
        let layout = board.layout
        board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
        selectedTileId = nil
        hintedPair = nil
        let start = clock()
        now = start
        accrued = 0
        runningSince = start
        lastMatchElapsed = 0
        isPaused = false
        score = 0
        combo = 0
        bestCombo = 0
        matches = 0
        undosUsed = 0
        hintsUsed = 0
        shufflesUsed = 0
        didWin = false
        didDeadlock = false
        history.removeAll()
    }
}

/// Recorded action used by Undo.
private enum Move {
    case match(first: PlacedTile, second: PlacedTile, award: Int, comboBefore: Int)
    case hint
    case shuffle
}

enum TapOutcome: Sendable, Equatable {
    case ignored
    case selected
    case deselected
    case invalid
    case matched(firstId: Int, secondId: Int)
}

#if DEBUG
extension GameState {
    /// Builds a game that is already *finished*, for visually inspecting
    /// ``EndOverlay``.
    ///
    /// Why this exists: reaching the real end screen means making every
    /// match on the board — 24 pairs on the smallest Arcade layout, 72 on
    /// Classic — and `simctl` has no tap primitive to drive that. The
    /// overlay is nonetheless one of the highest-traffic screens in the
    /// app (it reports the run, shows previous-best dates, and announces
    /// achievement unlocks), so shipping it unseen is the wrong trade.
    ///
    /// This lives inside `GameState.swift` because the fields it sets are
    /// `private(set)` — file-scoped setters. It is wrapped in `#if DEBUG`,
    /// so it does not exist in a Release build at all: no dead code
    /// ships, and no production path can reach it.
    ///
    /// Driven by the `-TilebreakEndOverlayPreview` launch argument; see
    /// `RootView`.
    static func debugFinished(layout: Layout.ID = .garden,
                              won: Bool = true,
                              score: Int = 18_640,
                              elapsed: TimeInterval = 372,
                              bestCombo: Int = 9,
                              matches: Int = 71,
                              undos: Int = 1,
                              hints: Int = 2,
                              shuffles: Int = 1) -> GameState {
        let resolved = LayoutCatalog.layout(for: layout)
        let state = GameState(layout: resolved, rules: .american)
        // A cleared board has no tiles left. Without this the overlay's
        // "matches" row reads "71 of 143" — it derives the denominator
        // from tiles still standing — which looks like a bug in the
        // overlay when it's really just an unfaithful fixture.
        if won { state.board = Board(layout: resolved, tiles: [:]) }
        state.score = score
        state.bestCombo = bestCombo
        state.matches = matches
        state.undosUsed = undos
        state.hintsUsed = hints
        state.shufflesUsed = shuffles
        // Bank the elapsed time and stop the clock, so the overlay shows
        // a stable figure instead of one ticking upward behind it.
        state.accrued = elapsed
        state.runningSince = nil
        if won { state.didWin = true } else { state.didDeadlock = true }
        return state
    }
}
#endif
