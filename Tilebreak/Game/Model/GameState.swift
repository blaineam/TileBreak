import Foundation
import Observation

/// Top-level observable state for an active game.
@Observable
@MainActor
final class GameState {
    private(set) var board: Board
    let layoutName: String
    let layoutId: Layout.ID

    /// Currently selected tile id, if any.
    private(set) var selectedTileId: Int?

    /// Pair of tile ids currently flagged by a Hint, for visual highlight.
    private(set) var hintedPair: (Int, Int)?

    /// Time the game started.
    private(set) var startedAt: Date
    /// Updated by a timer on the view layer.
    var now: Date
    /// True while a pause overlay is showing. The HUD timer stops advancing.
    var isPaused: Bool = false {
        didSet {
            if isPaused {
                pauseStartedAt = Date()
            } else if let started = pauseStartedAt {
                let delta = Date().timeIntervalSince(started)
                pauseAccumulated += delta
                pauseStartedAt = nil
            }
        }
    }
    private var pauseStartedAt: Date?
    private var pauseAccumulated: TimeInterval = 0
    /// Snapshot of `now` taken when the game ends (win or deadlock).
    /// `elapsed` reads from here instead of live `now` once set so the
    /// end-of-game overlay shows a frozen time.
    private var endedAt: Date?

    /// Running score, never negative.
    private(set) var score: Int = 0
    /// Current consecutive-match streak. Resets on invalid pair or undo.
    private(set) var combo: Int = 0
    private(set) var bestCombo: Int = 0

    /// Total successful matches so far.
    private(set) var matches: Int = 0
    private var lastMatchAt: Date

    /// Counts of action usage; surfaced on the end screen.
    private(set) var undosUsed: Int = 0
    private(set) var hintsUsed: Int = 0
    private(set) var shufflesUsed: Int = 0
    /// Score awarded by the most recent match. Used for popup magnitude.
    private(set) var lastAward: Int = 0
    /// Monotonic counter that bumps every time the board is re-laid by a
    /// shuffle. The view observes this to trigger a scene refresh.
    private(set) var shuffleGeneration: Int = 0

    private(set) var didWin: Bool = false
    private(set) var didDeadlock: Bool = false

    /// Move history used by Undo. Each entry records the pair removed
    /// and the score award so undo can restore both.
    private var history: [Move] = []

    let rules: MatchRules

    init(layout: Layout = LayoutCatalog.garden, rules: MatchRules = .american) {
        self.board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
        self.layoutName = layout.displayName
        self.layoutId = layout.id
        self.rules = rules
        let now = Date()
        self.startedAt = now
        self.now = now
        self.lastMatchAt = now
    }

    var elapsed: TimeInterval {
        let live: Date
        if let endedAt {
            live = endedAt
        } else if isPaused {
            live = pauseStartedAt ?? now
        } else {
            live = now
        }
        return live.timeIntervalSince(startedAt) - pauseAccumulated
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
        let award = ScoreEngine.award(
            combo: combo,
            secondsSinceLastMatch: now.timeIntervalSince(lastMatchAt)
        )
        score += award
        lastAward = award
        lastMatchAt = now
        history.append(.match(first: first, second: second, award: award, comboBefore: combo - 1))

        if board.isClear {
            didWin = true
            endedAt = now
        } else {
            evaluateDeadlock()
        }
    }

    private func evaluateDeadlock() {
        didDeadlock = Solver.isDeadlocked(board, rules: rules)
        if didDeadlock { endedAt = now }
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
        Solver.shuffleRemaining(&board, rules: rules)
        score = max(0, score - ScoreEngine.shufflePenalty)
        shufflesUsed += 1
        shuffleGeneration += 1
        selectedTileId = nil
        hintedPair = nil
        history.append(.shuffle)
        // SolvableGenerator guarantees a playable pair, but be safe.
        didDeadlock = Solver.isDeadlocked(board, rules: rules)
        if !didDeadlock { endedAt = nil }
        return !didDeadlock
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
        case .hint, .shuffle:
            break
        }
        score = max(0, score - ScoreEngine.undoPenalty)
        undosUsed += 1
        combo = 0
        selectedTileId = nil
        hintedPair = nil
        didDeadlock = false
        return true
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
    /// references an unknown layout/rules or any tile fails to parse.
    static func restored(from saved: SavedGame) -> GameState? {
        let layout = LayoutCatalog.layout(for: saved.layoutId)
        guard let rules = MatchRules(rawValue: saved.rulesRaw) else { return nil }
        var tiles: [Position: Tile] = [:]
        for snap in saved.tiles {
            guard let tile = Tile(from: snap) else { return nil }
            tiles[Position(x: snap.x, y: snap.y, z: snap.z)] = tile
        }
        let state = GameState(layout: layout, rules: rules)
        state.board = Board(layout: layout, tiles: tiles)
        state.score = saved.score
        state.combo = saved.combo
        state.bestCombo = saved.bestCombo
        state.matches = saved.matches
        state.undosUsed = saved.undosUsed
        state.hintsUsed = saved.hintsUsed
        state.shufflesUsed = saved.shufflesUsed
        // Rewind start time so elapsed reads correctly.
        let now = Date()
        state.startedAt = now.addingTimeInterval(-saved.elapsedSeconds)
        state.now = now
        return state
    }

    /// Starts over with a fresh deal on the same layout/rules.
    func restart() {
        let layout = board.layout
        board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
        selectedTileId = nil
        hintedPair = nil
        let now = Date()
        startedAt = now
        self.now = now
        lastMatchAt = now
        pauseAccumulated = 0
        pauseStartedAt = nil
        score = 0
        combo = 0
        bestCombo = 0
        matches = 0
        undosUsed = 0
        hintsUsed = 0
        shufflesUsed = 0
        didWin = false
        didDeadlock = false
        endedAt = nil
        history.removeAll()
    }
}

/// Recorded action used by Undo.
private enum Move {
    case match(first: PlacedTile, second: PlacedTile, award: Int, comboBefore: Int)
    case hint
    case shuffle
}

enum TapOutcome: Sendable {
    case ignored
    case selected
    case deselected
    case invalid
    case matched(firstId: Int, secondId: Int)
}
