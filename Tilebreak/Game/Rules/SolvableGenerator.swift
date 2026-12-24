import Foundation

/// Generates a deal that is guaranteed to be solvable.
///
/// Approach: simulate solving an empty layout by repeatedly removing
/// pairs of currently-free positions. The resulting sequence is a valid
/// removal order. Then assign tile-pair identities to those position
/// pairs — any two tiles that match under the active rules. Reversing
/// the removal sequence gives a playable initial deal.
enum SolvableGenerator {
    /// How many walks to try before giving up on a layout. A single walk
    /// strands tiles up to 46% of the time on the tallest pack boards
    /// (Pagoda, Drawbridge), so the old limit of 8 ran out about once in
    /// 500 games. Every layout we ship clears a walk at least half the
    /// time, so 200 failures in a row will not happen, and the usual game
    /// still needs only one or two walks.
    static let maxAttempts = 200

    /// Builds a solvable board. Falls back to a random deal only if the
    /// layout itself can't be cleared (`PackCatalogTests` and
    /// `Tools/packs/verify.py` check that none we ship is like that).
    static func makeBoard(layout: Layout, rules: MatchRules) -> Board {
        for _ in 0..<maxAttempts {
            if let board = tryGenerate(layout: layout, rules: rules) {
                return board
            }
        }
        return unorderedBoard(layout: layout, rules: rules)
    }

    /// Last resort: matching pairs dropped anywhere on the layout. It
    /// deals exactly as many tiles as the layout holds.
    /// (`Board(layout:)` always deals 144, which traps on any other size.)
    static func unorderedBoard(layout: Layout, rules: MatchRules) -> Board {
        let pairs = generateTilePairs(rules: rules, pairsNeeded: layout.positions.count / 2) ?? []
        var tiles: [Position: Tile] = [:]
        for (position, tile) in zip(layout.positions.shuffled(), pairs.flatMap { [$0.0, $0.1] }) {
            tiles[position] = tile
        }
        return Board(layout: layout, tiles: tiles)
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
    /// arrangement. Returns true on success. Used by the in-game Shuffle
    /// action so the user never gets stuck after shuffling.
    ///
    /// Two passes, in order of how disruptive they are:
    ///
    /// 1. **In place** — keep the exact positions the tiles occupy now
    ///    and only re-deal which tile sits where. This is what a player
    ///    expects from Shuffle, so it is always tried first.
    /// 2. **Relocate** — move the tiles onto a different subset of the
    ///    layout. Necessary when the *positions themselves* have no
    ///    solution, no matter which tiles fill them. The canonical case
    ///    is two tiles left with one stacked directly on the other: the
    ///    lower tile is covered, so it is never free and the pair can
    ///    never be matched. Re-dealing faces cannot fix geometry, so
    ///    without this pass a shuffle there returns false and the game
    ///    dead-ends with tiles still on the board.
    static func reshuffleSolvable(_ board: inout Board, rules: MatchRules) -> Bool {
        let positions = Set(board.tiles.keys)
        let currentTiles = Array(board.tiles.values)
        for _ in 0..<8 {
            guard let order = findRemovalOrder(positions: positions),
                  order.count * 2 == positions.count
            else { continue }
            if deal(currentTiles, into: order, on: &board, rules: rules) { return true }
        }
        for _ in 0..<maxAttempts {
            guard let order = solvableSubset(ofSize: positions.count,
                                             in: board.layout)
            else { continue }
            if deal(currentTiles, into: order, on: &board, rules: rules) { return true }
        }
        return false
    }

    /// Assigns matched tile pairs to an ordered list of position pairs
    /// and commits them to the board. The order is a valid removal
    /// sequence, so pairing matched tiles onto it makes the board
    /// playable to completion.
    private static func deal(_ tiles: [Tile],
                             into order: [(Position, Position)],
                             on board: inout Board,
                             rules: MatchRules) -> Bool {
        let pairs = pairUp(tiles, rules: rules)
        guard pairs.count == order.count else { return false }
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

    /// A removal order over `count` positions drawn from the full layout,
    /// used when the currently-occupied positions are unsolvable.
    ///
    /// Take a removal order for the *whole* layout and keep its tail: the
    /// last `count / 2` pairs are exactly the board state reached after
    /// playing the earlier pairs, and the rest of that same order clears
    /// them — so the tail is solvable by construction. It also lands the
    /// tiles low and central (the last positions to come free are the
    /// ones everything else was stacked on), which is where a nearly
    /// finished board should look like it is finishing.
    private static func solvableSubset(ofSize count: Int,
                                       in layout: Layout) -> [(Position, Position)]? {
        guard count % 2 == 0, count > 0, count <= layout.positions.count
        else { return nil }
        guard let full = findRemovalOrder(positions: Set(layout.positions)),
              full.count * 2 == layout.positions.count
        else { return nil }
        return Array(full.suffix(count / 2))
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
