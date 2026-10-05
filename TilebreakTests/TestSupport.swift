import Foundation
@testable import Tilebreak

/// Search-based solver used to *prove* a board can be cleared,
/// independent of the game's own greedy hint (greedy play can dead-end
/// on a perfectly solvable board, so "the hint ran out" proves nothing).
///
/// The board is reduced to bit masks over its occupied slots so each
/// search node costs a few integer operations. The free-tile rule is
/// re-derived from the same geometry `Board.isFree` uses; callers replay
/// every returned sequence through the real game, so a disagreement
/// between the two shows up as a failed tap rather than a false green.
///
/// Returns the tile-id pairs that clear the board, in order, or nil when
/// no clearing sequence was found within the budget. Callers treat nil
/// as failure, so a budget that is too small is a red test.
enum ProofSolver {

    private struct Mask: Hashable {
        var w: [UInt64]
        init(count: Int) { w = Array(repeating: 0, count: max(1, (count + 63) / 64)) }
        @inline(__always) func has(_ i: Int) -> Bool { w[i >> 6] & (1 << UInt64(i & 63)) != 0 }
        @inline(__always) mutating func set(_ i: Int) { w[i >> 6] |= (1 << UInt64(i & 63)) }
        @inline(__always) mutating func clear(_ i: Int) { w[i >> 6] &= ~(1 << UInt64(i & 63)) }
        var isEmpty: Bool { w.allSatisfy { $0 == 0 } }
    }

    static func solve(_ board: Board, rules: MatchRules,
                      restarts: Int = 100, budgetPerRestart: Int = 20_000) -> [(Int, Int)]? {
        let g = Geometry(board, rules: rules)
        // Search time on these boards is heavy-tailed: one bad early
        // choice can bury a plain depth-first search. Many short,
        // randomised attempts escape that far more reliably than one long.
        var rng = SystemRandomNumberGenerator()
        for attempt in 0..<restarts {
            if let path = g.search(budget: budgetPerRestart, noise: attempt == 0 ? 0 : 2, rng: &rng) {
                return path.map { (g.tileIds[$0.0], g.tileIds[$0.1]) }
            }
        }
        return nil
    }

    private struct Geometry {
        let n: Int
        let tileIds: [Int]
        let classOf: [Int]
        let classCount: Int
        let covers: [[Int]]
        let lefts: [[Int]]
        let rights: [[Int]]
        /// Slots whose freedom depends on slot i.
        let dependents: [[Int]]
        /// Every slot stacked (transitively) above slot i.
        let above: [Mask]

        init(_ board: Board, rules: MatchRules) {
            let placed = board.placedTiles
            n = placed.count
            tileIds = placed.map(\.tile.id)
            let index = Dictionary(uniqueKeysWithValues: placed.enumerated().map { ($1.position, $0) })
            var covers = [[Int]](repeating: [], count: n)
            var lefts = [[Int]](repeating: [], count: n)
            var rights = [[Int]](repeating: [], count: n)
            var dependents = [[Int]](repeating: [], count: n)
            for (i, pt) in placed.enumerated() {
                let p = pt.position
                for dx in -1...1 { for dy in -1...1 {
                    if let j = index[Position(x: p.x + dx, y: p.y + dy, z: p.z + 1)] {
                        covers[i].append(j); dependents[j].append(i)
                    }
                } }
                for dy in -1...1 {
                    if let j = index[Position(x: p.x - 2, y: p.y + dy, z: p.z)] {
                        lefts[i].append(j); dependents[j].append(i)
                    }
                    if let j = index[Position(x: p.x + 2, y: p.y + dy, z: p.z)] {
                        rights[i].append(j); dependents[j].append(i)
                    }
                }
            }
            var classIds: [String: Int] = [:]
            var classOf = [Int](repeating: 0, count: n)
            for (i, pt) in placed.enumerated() {
                let key = rules == .strict ? pt.tile.identityKey : pt.tile.matchKey
                if let c = classIds[key] { classOf[i] = c } else {
                    classOf[i] = classIds.count; classIds[key] = classIds.count
                }
            }
            // Transitive "above" closure, highest layers first.
            var above = [Mask](repeating: Mask(count: n), count: n)
            let byZ = (0..<n).sorted { placed[$0].position.z > placed[$1].position.z }
            for i in byZ {
                for j in covers[i] {
                    above[i].set(j)
                    for k in 0..<above[j].w.count { above[i].w[k] |= above[j].w[k] }
                }
            }
            self.covers = covers; self.lefts = lefts; self.rights = rights
            self.dependents = dependents; self.classOf = classOf
            self.classCount = classIds.count; self.above = above
        }

        @inline(__always) func isFree(_ i: Int, _ m: Mask) -> Bool {
            for j in covers[i] where m.has(j) { return false }
            var leftOpen = true
            for j in lefts[i] where m.has(j) { leftOpen = false; break }
            if leftOpen { return true }
            for j in rights[i] where m.has(j) { return false }
            return true
        }

        func search(budget: Int, noise: Int,
                    rng: inout SystemRandomNumberGenerator) -> [(Int, Int)]? {
            var start = Mask(count: n)
            for i in 0..<n { start.set(i) }
            var failed = Set<Mask>()
            var nodes = 0
            var path: [(Int, Int)] = []

            func dfs(_ m: Mask) -> Bool {
                if m.isEmpty { return true }
                if failed.contains(m) { return false }
                nodes += 1
                if nodes > budget { return false }

                var free = [[Int]](repeating: [], count: classCount)
                var members = [[Int]](repeating: [], count: classCount)
                for i in 0..<n where m.has(i) {
                    members[classOf[i]].append(i)
                    if isFree(i, m) { free[classOf[i]].append(i) }
                }
                // A class down to two tiles, one stacked anywhere above
                // the other, can never be cleared.
                for c in 0..<classCount where members[c].count == 2 {
                    let a = members[c][0], b = members[c][1]
                    if above[a].has(b) || above[b].has(a) { failed.insert(m); return false }
                }

                var moves: [(Int, Int)] = []
                for c in 0..<classCount where free[c].count >= 2 {
                    let f = free[c]
                    // Every remaining tile of the class is free: pairing
                    // two of them can't hurt (removal only frees tiles).
                    if f.count == members[c].count { moves = [(f[0], f[1])]; break }
                    for a in 0..<f.count { for b in (a + 1)..<f.count { moves.append((f[a], f[b])) } }
                }
                if moves.count > 1 {
                    var scored: [((Int, Int), Int)] = []
                    for mv in moves {
                        var next = m; next.clear(mv.0); next.clear(mv.1)
                        var gain = 0
                        for d in dependents[mv.0] + dependents[mv.1]
                        where next.has(d) && !isFree(d, m) && isFree(d, next) { gain += 1 }
                        if noise > 0 { gain += Int.random(in: 0...noise, using: &rng) }
                        scored.append((mv, gain))
                    }
                    moves = scored.sorted { $0.1 > $1.1 }.map(\.0)
                }
                for mv in moves {
                    var next = m; next.clear(mv.0); next.clear(mv.1)
                    path.append(mv)
                    if dfs(next) { return true }
                    path.removeLast()
                    if nodes > budget { return false }
                }
                failed.insert(m)
                return false
            }
            return dfs(start) ? path : nil
        }
    }
}

/// Manually-advanced clock so clock transitions are deterministic.
final class ManualClock: @unchecked Sendable {
    private var current: Date
    init(_ start: Date = Date(timeIntervalSince1970: 2_000_000)) { current = start }
    var nowValue: Date { current }
    func advance(_ seconds: TimeInterval) { current += seconds }
    var read: @Sendable () -> Date { { [self] in current } }
}
