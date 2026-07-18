import Foundation

/// Generates a deal that is guaranteed to be solvable.
///
/// Approach: simulate solving an empty layout by repeatedly removing
/// pairs of currently-free positions. The resulting sequence is a valid
/// removal order. Then assign tile-pair identities to those position
/// pairs — any two tiles that match under the active rules. Reversing
/// the removal sequence gives a playable initial deal.
enum SolvableGenerator {
    /// Builds a solvable board. Falls back to a random shuffle only if
    /// the layout itself has a structural issue that prevents generation
    /// (shouldn't happen for any layout we ship).
    static func makeBoard(layout: Layout, rules: MatchRules) -> Board {
        for _ in 0..<8 {
            if let board = tryGenerate(layout: layout, rules: rules) {
                return board
            }
        }
        // Fallback: random shuffle. Better than crashing.
        return Board(layout: layout)
    }

    private static func tryGenerate(layout: Layout, rules: MatchRules) -> Board? {
        guard let order = findRemovalOrder(positions: Set(layout.positions)),
              order.count * 2 == layout.positions.count
        else { return nil }

        guard let shuffledPairs = generateTilePairs(rules: rules, pairsNeeded: order.count)
        else { return nil }

        var tiles: [Position: Tile] = [:]
        for (i, posPair) in order.enumerated() {
            let (a, b) = shuffledPairs[i]
            tiles[posPair.0] = a
            tiles[posPair.1] = b
        }
        return Board(layout: layout, tiles: tiles)
    }

    /// Re-deals the tiles currently on the board into a solvable
    /// arrangement using the SAME positions. Returns true on success.
    /// Used by the in-game Shuffle action so the user never gets stuck
    /// after shuffling.
    static func reshuffleSolvable(_ board: inout Board, rules: MatchRules) -> Bool {
        let positions = Set(board.tiles.keys)
        let currentTiles = Array(board.tiles.values)
        for _ in 0..<8 {
            guard let order = findRemovalOrder(positions: positions),
                  order.count * 2 == positions.count
            else { continue }
            let pairs = pairUp(currentTiles, rules: rules)
            guard pairs.count == order.count else { continue }
            var shuffledPairs = pairs
            shuffledPairs.shuffle()
            var newTiles: [Position: Tile] = [:]
            for (i, posPair) in order.enumerated() {
                let (a, b) = shuffledPairs[i]
                newTiles[posPair.0] = a
                newTiles[posPair.1] = b
            }
            board.replaceTiles(newTiles)
            return true
        }
        return false
    }

    /// Pairs up a given set of tiles (the ones still on the board)
    /// using the active rules. Same grouping logic as the full-set
    /// generator but works on a subset.
    private static func pairUp(_ tiles: [Tile], rules: MatchRules) -> [(Tile, Tile)] {
        let groups = Dictionary(grouping: tiles) { groupKey(for: $0, rules: rules) }
        var pairs: [(Tile, Tile)] = []
        for (_, group) in groups {
            var shuffled = group.shuffled()
            while shuffled.count >= 2 {
                pairs.append((shuffled.removeLast(), shuffled.removeLast()))
            }
        }
        return pairs
    }

    private static func groupKey(for tile: Tile, rules: MatchRules) -> String {
        switch rules {
        case .american: return tile.matchKey
        case .strict:   return tile.identityKey
        }
    }

    // MARK: - Removal order discovery

    /// Walks the given position set removing pairs of currently-free
    /// positions until empty. Returns the sequence of pairs removed, or
    /// nil if at some step fewer than 2 positions are free.
    private static func findRemovalOrder(positions: Set<Position>) -> [(Position, Position)]? {
        var occupied = positions
        var result: [(Position, Position)] = []

        while occupied.count >= 2 {
            let free = occupied.filter { isFree($0, in: occupied) }
            guard free.count >= 2 else { return nil }
            let pair = pickPair(from: Array(free))
            result.append(pair)
            occupied.remove(pair.0)
            occupied.remove(pair.1)
        }
        return occupied.isEmpty ? result : nil
    }

    private static func pickPair(from free: [Position]) -> (Position, Position) {
        var shuffled = free
        shuffled.shuffle()
        return (shuffled[0], shuffled[1])
    }

    /// A position is free when nothing covers it (z+1 layer empty around
    /// its footprint) and at least one of its horizontal sides is open.
    private static func isFree(_ p: Position, in occupied: Set<Position>) -> Bool {
        for dx in -1...1 {
            for dy in -1...1 {
                if occupied.contains(Position(x: p.x + dx, y: p.y + dy, z: p.z + 1)) {
                    return false
                }
            }
        }
        let leftBlocked = (-1...1).contains { dy in
            occupied.contains(Position(x: p.x - 2, y: p.y + dy, z: p.z))
        }
        let rightBlocked = (-1...1).contains { dy in
            occupied.contains(Position(x: p.x + 2, y: p.y + dy, z: p.z))
        }
        return !leftBlocked || !rightBlocked
    }

    // MARK: - Tile pair generation

    /// Builds `pairsNeeded` tile pairs from the full set, grouped by what
    /// matches under the active rules. With group-match rules (American),
    /// all flowers go in one group and all seasons in another, so they're
    /// paired across.
    ///
    /// A layout smaller than the full set (any Arcade board) takes a
    /// random subset of the available pairs, which is what lets tile
    /// count be a layout parameter rather than a fixed 144. Drawing the
    /// subset *after* shuffling means a small board isn't always dealt
    /// from the same corner of the tile pool.
    ///
    /// Returns nil if the pool can't supply that many pairs.
    private static func generateTilePairs(rules: MatchRules,
                                          pairsNeeded: Int) -> [(Tile, Tile)]? {
        // Strict mode uses a wholly different tile pool — no flowers
        // or seasons (they ship as singles and have no exact partner
        // under strict rules, so they'd be unmatchable). The strict
        // pool replaces those 8 slots with extra winds.
        let tiles = (rules == .strict) ? TileSet.strict() : TileSet.standard()
        let groups = Dictionary(grouping: tiles) { tile -> String in
            switch rules {
            case .american: return tile.matchKey
            case .strict:   return tile.identityKey
            }
        }
        var pairs: [(Tile, Tile)] = []
        for (_, group) in groups {
            var shuffled = group.shuffled()
            while shuffled.count >= 2 {
                pairs.append((shuffled.removeLast(), shuffled.removeLast()))
            }
            // Any odd leftover (shouldn't happen with standard set) drops.
        }
        guard pairs.count >= pairsNeeded else { return nil }
        pairs.shuffle()
        return Array(pairs.prefix(pairsNeeded))
    }
}
