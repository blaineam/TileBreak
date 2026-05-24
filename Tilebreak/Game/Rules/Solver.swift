import Foundation

/// Game logic queries that walk the board state.
enum Solver {
    /// All pairs of currently-free, currently-matchable tiles.
    static func availablePairs(in board: Board, rules: MatchRules) -> [(PlacedTile, PlacedTile)] {
        let free = board.freeTiles()
        var result: [(PlacedTile, PlacedTile)] = []
        for i in 0..<free.count {
            for j in (i + 1)..<free.count {
                if rules.matches(free[i].tile, free[j].tile) {
                    result.append((free[i], free[j]))
                }
            }
        }
        return result
    }

    /// True when no matching pair of free tiles remains.
    static func isDeadlocked(_ board: Board, rules: MatchRules) -> Bool {
        availablePairs(in: board, rules: rules).isEmpty
    }

    /// Picks one matching pair to suggest. Prefers pairs whose removal
    /// frees the most additional tiles, breaking ties by stack height
    /// (higher tiles first feels better to clear).
    static func suggestPair(in board: Board, rules: MatchRules) -> (PlacedTile, PlacedTile)? {
        let pairs = availablePairs(in: board, rules: rules)
        guard !pairs.isEmpty else { return nil }
        return pairs.max { a, b in
            score(of: a, in: board) < score(of: b, in: board)
        }
    }

    private static func score(of pair: (PlacedTile, PlacedTile), in board: Board) -> Int {
        // Higher z = better; pairs that unblock more tiles are better.
        let stackBonus = pair.0.position.z + pair.1.position.z
        var probe = board
        probe.remove(tileId: pair.0.tile.id)
        probe.remove(tileId: pair.1.tile.id)
        let freedAfter = probe.freeTiles().count - board.freeTiles().count + 2
        return stackBonus * 10 + freedAfter
    }

    /// Reshuffles the tiles currently on the board into a solvable
    /// arrangement, keeping the same set of positions. Delegates to
    /// ``SolvableGenerator`` so the rearrangement is guaranteed playable
    /// to completion, not merely "has at least one matchable pair now."
    static func shuffleRemaining(_ board: inout Board, rules: MatchRules) {
        _ = SolvableGenerator.reshuffleSolvable(&board, rules: rules)
    }
}

