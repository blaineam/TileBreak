import Foundation

/// Builds 144-tile Mahjong sets keyed to the active match rules.
enum TileSet {
    /// Standard 144-tile American/Western set. Flowers and seasons are
    /// included as singles since under American rules any flower
    /// matches any flower and any season matches any season.
    /// - 4 of each suited 1-9 (bamboo, dots, characters) = 108
    /// - 4 of each wind (E,S,W,N) = 16
    /// - 4 of each dragon (R,G,W) = 12
    /// - 1 of each flower (4)
    /// - 1 of each season (4)
    static func standard() -> [Tile] {
        var tiles: [Tile] = []
        tiles.reserveCapacity(144)
        var id = 0
        func add(_ suit: Tile.Suit, rank: Int, count: Int) {
            for _ in 0..<count {
                tiles.append(Tile(id: id, suit: suit, rank: rank))
                id += 1
            }
        }

        for rank in 1...9 {
            add(.bamboo, rank: rank, count: 4)
            add(.dots, rank: rank, count: 4)
            add(.characters, rank: rank, count: 4)
        }
        for rank in 1...4 { add(.winds, rank: rank, count: 4) }
        for rank in 1...3 { add(.dragons, rank: rank, count: 4) }
        for rank in 1...4 { add(.flowers, rank: rank, count: 1) }
        for rank in 1...4 { add(.seasons, rank: rank, count: 1) }

        assert(tiles.count == 144, "Standard set must have 144 tiles, got \(tiles.count)")
        return tiles
    }

    /// Strict-rules set — flowers and seasons are dropped entirely
    /// because they only ship as singles and have no exact-match
    /// partner. Replaces the 8 missing slots with 2 extra of each
    /// wind so the count stays at 144 and the suit balance still
    /// feels Mahjong-ish.
    /// - 4 of each suited 1-9 = 108
    /// - 6 of each wind = 24
    /// - 4 of each dragon = 12
    /// - no flowers, no seasons
    static func strict() -> [Tile] {
        var tiles: [Tile] = []
        tiles.reserveCapacity(144)
        var id = 0
        func add(_ suit: Tile.Suit, rank: Int, count: Int) {
            for _ in 0..<count {
                tiles.append(Tile(id: id, suit: suit, rank: rank))
                id += 1
            }
        }

        for rank in 1...9 {
            add(.bamboo, rank: rank, count: 4)
            add(.dots, rank: rank, count: 4)
            add(.characters, rank: rank, count: 4)
        }
        for rank in 1...4 { add(.winds, rank: rank, count: 6) }
        for rank in 1...3 { add(.dragons, rank: rank, count: 4) }

        assert(tiles.count == 144, "Strict set must have 144 tiles, got \(tiles.count)")
        return tiles
    }
}
