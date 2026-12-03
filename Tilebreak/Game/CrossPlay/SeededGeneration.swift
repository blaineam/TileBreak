import Foundation

// Seeded, canonical-order board generation for Invite-by-link play.
//
// The solo game deals with `SolvableGenerator`, which draws on the global
// RNG and iterates `Dictionary`/`Set` (both per-process random). That can
// never reproduce a board on another device. Cross-play instead uses this
// file: one Splitmix64 stream drives the deal and every later shuffle, and
// every collection is walked in a fixed order (positions by z, y, x; tile
// groups by key). It is the same algorithm, in the same RNG call order, as
// the Rust `tilebreak-core` crate the web guests run (`gen.rs`, `solver.rs`),
// and `TilebreakTests/CrossPlayGoldenTests` replays that crate's golden
// vectors to prove it. Do not reorder anything here without regenerating
// the vectors (`Tether/tools/golden-tilebreak`).

/// Splitmix64, identical to `tether_core::SeededRng`.
struct SeededRNG: Sendable {
    private(set) var state: UInt64

    /// A zero seed is remapped, exactly like the Rust side.
    init(seed: UInt64) { state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed }
    /// Rebuild from a snapshot value (no zero remap).
    init(state: UInt64) { self.state = state }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func nextUnit() -> Double { Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0) }
    mutating func nextInt(_ n: Int) -> Int { Int(nextUnit() * Double(n)) }
}

/// FNV-1a 64 (the desync hash both sides compute over the canonical state JSON).
func fnv1a64(_ bytes: [UInt8]) -> UInt64 {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for b in bytes { h ^= UInt64(b); h = h &* 0x0000_0100_0000_01b3 }
    return h
}

/// Canonical board order: z, then y, then x.
func canonicalLess(_ a: Position, _ b: Position) -> Bool {
    if a.z != b.z { return a.z < b.z }
    if a.y != b.y { return a.y < b.y }
    return a.x < b.x
}

enum SeededGen {
    /// Fisher-Yates from the end, drawing `nextInt(i + 1)`.
    static func shuffle<T>(_ a: inout [T], _ r: inout SeededRNG) {
        guard a.count >= 2 else { return }
        for i in stride(from: a.count - 1, through: 1, by: -1) {
            a.swapAt(i, r.nextInt(i + 1))
        }
    }

    static func isFree(_ p: Position, in occupied: Set<Position>) -> Bool {
        for dx in -1...1 { for dy in -1...1 where occupied.contains(Position(x: p.x + dx, y: p.y + dy, z: p.z + 1)) {
            return false
        } }
        let l = (-1...1).contains { occupied.contains(Position(x: p.x - 2, y: p.y + $0, z: p.z)) }
        let r = (-1...1).contains { occupied.contains(Position(x: p.x + 2, y: p.y + $0, z: p.z)) }
        return !l || !r
    }

    /// A removal order proving the position set can be cleared pair by pair.
    static func removalOrder(_ positions: Set<Position>, _ r: inout SeededRNG) -> [(Position, Position)]? {
        var occ = positions
        var out: [(Position, Position)] = []
        while occ.count >= 2 {
            var free = occ.filter { isFree($0, in: occ) }.sorted(by: canonicalLess)
            guard free.count >= 2 else { return nil }
            shuffle(&free, &r)
            let pair = (free[0], free[1])
            out.append(pair); occ.remove(pair.0); occ.remove(pair.1)
        }
        return occ.isEmpty ? out : nil
    }

    private static func key(_ t: Tile, _ rules: MatchRules) -> String {
        rules == .american ? t.matchKey : t.identityKey
    }

    private static func pairGroups(_ tiles: [Tile], _ rules: MatchRules, _ r: inout SeededRNG) -> [(Tile, Tile)] {
        let groups = Dictionary(grouping: tiles) { key($0, rules) }.sorted { $0.key < $1.key }
        var pairs: [(Tile, Tile)] = []
        for (_, g0) in groups {
            var g = g0
            shuffle(&g, &r)
            while g.count >= 2 { let a = g.removeLast(); let b = g.removeLast(); pairs.append((a, b)) }
        }
        return pairs
    }

    private static func tryGenerate(_ layout: Layout, _ rules: MatchRules, _ r: inout SeededRNG) -> Board? {
        guard let order = removalOrder(Set(layout.positions), &r), order.count * 2 == layout.positions.count
        else { return nil }
        let pool = rules == .strict ? TileSet.strict() : TileSet.standard()
        var pairs = pairGroups(pool, rules, &r)
        guard pairs.count >= order.count else { return nil }
        shuffle(&pairs, &r)
        var tiles: [Position: Tile] = [:]
        for (i, pp) in order.enumerated() { tiles[pp.0] = pairs[i].0; tiles[pp.1] = pairs[i].1 }
        return Board(layout: layout, tiles: tiles)
    }

    /// A solvable deal for `(layout, rules)` from the stream; nil after 8 failed attempts.
    static func makeBoard(_ layout: Layout, _ rules: MatchRules, _ r: inout SeededRNG) -> Board? {
        for _ in 0..<8 { if let b = tryGenerate(layout, rules, &r) { return b } }
        return nil
    }

    private static func deal(_ tiles: [Tile], _ order: [(Position, Position)], _ board: inout Board,
                             _ rules: MatchRules, _ r: inout SeededRNG) -> Bool {
        var pairs = pairGroups(tiles, rules, &r)
        guard pairs.count == order.count else { return false }
        shuffle(&pairs, &r)
        var nt: [Position: Tile] = [:]
        for (i, pp) in order.enumerated() { nt[pp.0] = pairs[i].0; nt[pp.1] = pairs[i].1 }
        board.replaceTiles(nt)
        return true
    }

    /// Re-deals the remaining tiles into a clearable arrangement.
    @discardableResult
    static func reshuffle(_ board: inout Board, _ rules: MatchRules, _ r: inout SeededRNG) -> Bool {
        let positions = Set(board.tiles.keys)
        let current = board.tiles.sorted { canonicalLess($0.key, $1.key) }.map { $0.value }
        for _ in 0..<8 {
            guard let order = removalOrder(positions, &r), order.count * 2 == positions.count else { continue }
            if deal(current, order, &board, rules, &r) { return true }
        }
        let count = positions.count
        for _ in 0..<8 {
            guard count % 2 == 0, count > 0, count <= board.layout.positions.count else { continue }
            guard let full = removalOrder(Set(board.layout.positions), &r),
                  full.count * 2 == board.layout.positions.count else { continue }
            if deal(current, Array(full.suffix(count / 2)), &board, rules, &r) { return true }
        }
        return false
    }
}

/// Order-stable twin of `Solver` (whose `board.freeTiles()` walks a Dictionary).
enum SeededSolver {
    static func freeSorted(_ b: Board) -> [PlacedTile] {
        b.freeTiles().sorted { canonicalLess($0.position, $1.position) }
    }

    static func availablePairs(_ b: Board, _ rules: MatchRules) -> [(PlacedTile, PlacedTile)] {
        let free = freeSorted(b)
        var out: [(PlacedTile, PlacedTile)] = []
        for i in 0..<free.count { for j in (i + 1)..<free.count where rules.matches(free[i].tile, free[j].tile) {
            out.append((free[i], free[j]))
        } }
        return out
    }

    static func isDeadlocked(_ b: Board, _ rules: MatchRules) -> Bool { availablePairs(b, rules).isEmpty }

    private static func score(_ pair: (PlacedTile, PlacedTile), _ b: Board) -> Int {
        let stack = pair.0.position.z + pair.1.position.z
        var probe = b
        probe.remove(tileId: pair.0.tile.id); probe.remove(tileId: pair.1.tile.id)
        return stack * 10 + (probe.freeTiles().count - b.freeTiles().count + 2)
    }

    static func suggest(_ b: Board, _ rules: MatchRules) -> (PlacedTile, PlacedTile)? {
        let pairs = availablePairs(b, rules)
        guard !pairs.isEmpty else { return nil }
        return pairs.max { score($0, b) < score($1, b) }
    }
}
