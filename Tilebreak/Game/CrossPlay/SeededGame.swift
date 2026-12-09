import Foundation

/// The cross-play game state machine: `GameState` without the clock, SwiftUI
/// or persistence, driven by `(action, nowMs)` so every peer replays identically.
///
/// A transcription of the Rust `tilebreak_core::Game` the web guests run
/// (same rules, same scoring, same RNG call order). `stateJSON()` produces
/// the exact bytes Rust's `Game::state_json()` does, and `stateHash()` is the
/// FNV-1a 64 of those bytes, so host and guests can verify each other after
/// every move and a late joiner can restore a snapshot from either side.
struct SeededGame: Sendable {
    enum Move: Sendable, Equatable {
        case match(first: PlacedTile, second: PlacedTile, award: Int)
        case hint
        case shuffle
    }

    private(set) var layout: Layout
    private(set) var rules: MatchRules
    private(set) var board: Board
    private var rng: SeededRNG
    private(set) var selected: Int?
    private(set) var hinted: (Int, Int)?
    private(set) var score = 0
    private(set) var combo = 0
    private(set) var bestCombo = 0
    private(set) var matches = 0
    private(set) var undosUsed = 0
    private(set) var hintsUsed = 0
    private(set) var shufflesUsed = 0
    private(set) var lastAward = 0
    private(set) var shuffleGeneration = 0
    private(set) var undoGeneration = 0
    private(set) var didWin = false
    private(set) var didDeadlock = false
    private var lastMatchMs: UInt64 = 0
    private var history: [Move] = []

    var remaining: Int { board.remainingCount }
    var startingTiles: Int { layout.tileCount }
    var canUndo: Bool { !history.isEmpty && !didWin }
    var isOver: Bool { didWin || didDeadlock }

    /// New solvable deal. nil if generation fails 8 times (the Rust side does the same).
    init?(seed: UInt64, layout: Layout, rules: MatchRules) {
        var r = SeededRNG(seed: seed)
        guard let b = SeededGen.makeBoard(layout, rules, &r) else { return nil }
        self.layout = layout; self.rules = rules; board = b; rng = r
    }

    // MARK: actions

    mutating func tap(_ id: Int, at nowMs: UInt64) -> TapOutcome {
        if isOver { return .ignored }
        hinted = nil
        guard let placed = find(id) else { return .ignored }
        if !board.isFree(at: placed.position) {
            if selected != nil { combo = 0 }
            return .ignored
        }
        guard let firstId = selected else { selected = id; return .selected }
        if firstId == id { selected = nil; return .deselected }
        guard let first = find(firstId) else { selected = id; return .selected }
        if rules.matches(first.tile, placed.tile) {
            applyMatch(first, placed, nowMs)
            return .matched(firstId: firstId, secondId: id)
        }
        combo = 0; selected = id
        return .invalid
    }

    /// Direct pair match (shared-board co-op keeps selection client-side).
    mutating func tryMatch(_ a: Int, _ b: Int, at nowMs: UInt64) -> Bool {
        if isOver || a == b { return false }
        guard let pa = find(a), let pb = find(b), board.isFree(at: pa.position),
              board.isFree(at: pb.position), rules.matches(pa.tile, pb.tile) else { return false }
        hinted = nil
        applyMatch(pa, pb, nowMs)
        return true
    }

    func canMatch(_ a: Int, _ b: Int) -> Bool {
        if a == b { return false }
        guard let pa = find(a), let pb = find(b) else { return false }
        return board.isFree(at: pa.position) && board.isFree(at: pb.position) && rules.matches(pa.tile, pb.tile)
    }

    private func find(_ id: Int) -> PlacedTile? {
        for (p, t) in board.tiles where t.id == id { return PlacedTile(tile: t, position: p) }
        return nil
    }

    private mutating func applyMatch(_ a: PlacedTile, _ b: PlacedTile, _ nowMs: UInt64) {
        board.remove(tileId: a.tile.id); board.remove(tileId: b.tile.id)
        selected = nil
        combo += 1; bestCombo = max(bestCombo, combo); matches += 1
        let since = nowMs >= lastMatchMs ? Double(nowMs - lastMatchMs) / 1000.0 : 0
        let award = ScoreEngine.award(combo: combo, secondsSinceLastMatch: since)
        score += award; lastAward = award; lastMatchMs = nowMs
        history.append(.match(first: a, second: b, award: award))
        if board.isClear { didWin = true } else { didDeadlock = SeededSolver.isDeadlocked(board, rules) }
    }

    @discardableResult
    mutating func hint() -> Bool {
        if isOver { return false }
        guard let (a, b) = SeededSolver.suggest(board, rules) else { return false }
        score = max(0, score - ScoreEngine.hintPenalty); hintsUsed += 1
        hinted = (a.tile.id, b.tile.id); history.append(.hint)
        return true
    }

    @discardableResult
    mutating func shuffle() -> Bool {
        if isOver { return false }
        SeededGen.reshuffle(&board, rules, &rng)
        score = max(0, score - ScoreEngine.shufflePenalty); shufflesUsed += 1; shuffleGeneration += 1
        selected = nil; hinted = nil; history.append(.shuffle)
        didDeadlock = SeededSolver.isDeadlocked(board, rules)
        return true
    }

    @discardableResult
    mutating func rescue() -> Bool {
        guard didDeadlock, !didWin else { return false }
        var rescued: Board?
        for _ in 0..<3 {
            var probe = board
            SeededGen.reshuffle(&probe, rules, &rng)
            if !SeededSolver.isDeadlocked(probe, rules) { rescued = probe; break }
        }
        guard let r = rescued else { return false }
        board = r
        score = max(0, score - ScoreEngine.shufflePenalty); shufflesUsed += 1; shuffleGeneration += 1
        selected = nil; hinted = nil; history.append(.shuffle); didDeadlock = false
        return true
    }

    @discardableResult
    mutating func undo() -> Bool {
        guard !history.isEmpty, !didWin else { return false }
        switch history.removeLast() {
        case .match(let a, let b, let award):
            board.restore(a); board.restore(b)
            matches = max(0, matches - 1); score = max(0, score - award); undoGeneration += 1
        case .hint, .shuffle: break
        }
        score = max(0, score - ScoreEngine.undoPenalty); undosUsed += 1
        combo = 0; selected = nil; hinted = nil; didDeadlock = false
        return true
    }

    // MARK: canonical state (byte-identical to Rust `Game::state_json`)

    /// Field order and number/null formats follow serde's output for Rust's `Snap`.
    func stateJSON() -> String {
        func pos(_ p: Position) -> String { "{\"x\":\(p.x),\"y\":\(p.y),\"z\":\(p.z)}" }
        func tile(_ t: Tile) -> String { "{\"id\":\(t.id),\"suit\":\"\(t.suit.rawValue)\",\"rank\":\(t.rank)}" }
        func pt(_ p: PlacedTile) -> String { "[\(pos(p.position)),\(tile(p.tile))]" }
        func opt(_ v: Int?) -> String { v.map(String.init) ?? "null" }
        let tiles = board.tiles.sorted { canonicalLess($0.key, $1.key) }
            .map { "[\(pos($0.key)),\(tile($0.value))]" }.joined(separator: ",")
        let hist = history.map { m -> String in
            switch m {
            case .match(let a, let b, let award): "{\"k\":\"match\",\"first\":\(pt(a)),\"second\":\(pt(b)),\"award\":\(award)}"
            case .hint: "{\"k\":\"hint\"}"
            case .shuffle: "{\"k\":\"shuffle\"}"
            }
        }.joined(separator: ",")
        let hint = hinted.map { "[\($0.0),\($0.1)]" } ?? "null"
        return "{\"layout\":\"\(layout.id.rawValue)\",\"rules\":\"\(rules.rawValue)\",\"tiles\":[\(tiles)],"
            + "\"rng\":\"\(rng.state)\",\"selected\":\(opt(selected)),\"hinted\":\(hint),"
            + "\"score\":\(score),\"combo\":\(combo),\"best_combo\":\(bestCombo),\"matches\":\(matches),"
            + "\"undos_used\":\(undosUsed),\"hints_used\":\(hintsUsed),\"shuffles_used\":\(shufflesUsed),"
            + "\"last_award\":\(lastAward),\"shuffle_generation\":\(shuffleGeneration),"
            + "\"undo_generation\":\(undoGeneration),\"did_win\":\(didWin),\"did_deadlock\":\(didDeadlock),"
            + "\"last_match_ms\":\(lastMatchMs),\"history\":[\(hist)]}"
    }

    /// Decimal string, as the web client's `state_hash()` returns.
    func stateHash() -> String { String(fnv1a64(Array(stateJSON().utf8))) }

    /// Loads a snapshot from either platform. False (and `self` untouched) if it doesn't validate.
    mutating func restore(json: String) -> Bool {
        guard let root = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
              let layoutRaw = root["layout"] as? String, let lid = Layout.ID(rawValue: layoutRaw),
              let rulesRaw = root["rules"] as? String, let rules = MatchRules(rawValue: rulesRaw),
              let rngRaw = root["rng"] as? String, let rngState = UInt64(rngRaw),
              let rows = root["tiles"] as? [[[String: Any]]] else { return false }
        let layout = LayoutCatalog.layout(for: lid)
        let slots = Set(layout.positions)
        func int(_ d: [String: Any], _ k: String) -> Int? {
            // Reject non-integral / out-of-range doubles instead of letting NSNumber truncate them.
            guard let n = d[k] as? NSNumber else { return nil }
            let v = n.doubleValue
            guard v.isFinite, v >= -9e15, v <= 9e15 else { return nil }
            return n.intValue
        }
        func readTile(_ d: [String: Any]) -> Tile? {
            guard let id = int(d, "id"), let rank = int(d, "rank"), let s = d["suit"] as? String,
                  let suit = Tile.Suit(rawValue: s) else { return nil }
            return Tile(id: id, suit: suit, rank: rank)
        }
        func readPos(_ d: [String: Any]) -> Position? {
            guard let x = int(d, "x"), let y = int(d, "y"), let z = int(d, "z") else { return nil }
            return Position(x: x, y: y, z: z)
        }
        func readPlaced(_ any: Any?) -> PlacedTile? {
            guard let a = any as? [[String: Any]], a.count == 2, let p = readPos(a[0]), slots.contains(p),
                  let t = readTile(a[1]) else { return nil }
            return PlacedTile(tile: t, position: p)
        }
        var tiles: [Position: Tile] = [:]
        for row in rows {
            guard row.count == 2, let p = readPos(row[0]), let t = readTile(row[1]), slots.contains(p) else { return false }
            tiles[p] = t
        }
        var hist: [Move] = []
        for h in root["history"] as? [[String: Any]] ?? [] {
            switch h["k"] as? String {
            case "match":
                guard let a = readPlaced(h["first"]), let b = readPlaced(h["second"]), let aw = int(h, "award") else { return false }
                hist.append(.match(first: a, second: b, award: aw))
            case "hint": hist.append(.hint)
            case "shuffle": hist.append(.shuffle)
            default: return false
            }
        }
        var hint: (Int, Int)?
        if let h = root["hinted"] as? [Int], h.count == 2 { hint = (h[0], h[1]) }
        self.layout = layout; self.rules = rules
        board = Board(layout: layout, tiles: tiles)
        rng = SeededRNG(state: rngState)
        selected = int(root, "selected"); hinted = hint
        score = int(root, "score") ?? 0; combo = int(root, "combo") ?? 0
        bestCombo = int(root, "best_combo") ?? 0; matches = int(root, "matches") ?? 0
        undosUsed = int(root, "undos_used") ?? 0; hintsUsed = int(root, "hints_used") ?? 0
        shufflesUsed = int(root, "shuffles_used") ?? 0; lastAward = int(root, "last_award") ?? 0
        shuffleGeneration = int(root, "shuffle_generation") ?? 0; undoGeneration = int(root, "undo_generation") ?? 0
        didWin = root["did_win"] as? Bool ?? false; didDeadlock = root["did_deadlock"] as? Bool ?? false
        lastMatchMs = UInt64(max(0, int(root, "last_match_ms") ?? 0))
        history = hist
        return true
    }
}
