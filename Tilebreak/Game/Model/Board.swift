import Foundation

/// Mutable board state. Tracks which tiles are still on the board and
/// supplies free-tile queries for the matcher.
struct Board: Sendable {
    let layout: Layout
    /// Map of position → tile for tiles still on the board.
    /// Empty entry means the tile at that position was removed.
    private(set) var tiles: [Position: Tile]

    init(layout: Layout, tiles: [Tile], rng: inout SystemRandomNumberGenerator) {
        precondition(tiles.count == layout.positions.count,
                     "Tile count (\(tiles.count)) must match layout slot count (\(layout.positions.count))")
        self.layout = layout
        var shuffled = tiles
        shuffled.shuffle(using: &rng)
        var dict: [Position: Tile] = [:]
        dict.reserveCapacity(layout.positions.count)
        for (pos, tile) in zip(layout.positions, shuffled) {
            dict[pos] = tile
        }
        self.tiles = dict
    }

    /// Convenience constructor that builds the standard 144 tiles and
    /// shuffles them across the layout.
    init(layout: Layout) {
        var rng = SystemRandomNumberGenerator()
        self.init(layout: layout, tiles: TileSet.standard(), rng: &rng)
    }

    var remainingCount: Int { tiles.count }
    var isClear: Bool { tiles.isEmpty }

    /// All tiles still on the board.
    var placedTiles: [PlacedTile] {
        tiles.map { PlacedTile(tile: $0.value, position: $0.key) }
    }

    /// Restores a board from a snapshot. Layout is used for free-tile
    /// detection; tiles override the initial deal.
    init(layout: Layout, tiles: [Position: Tile]) {
        precondition(
            tiles.allSatisfy { layout.positions.contains($0.key) },
            "Snapshot tiles must reference layout positions"
        )
        self.layout = layout
        self.tiles = tiles
    }

    /// Returns true if the tile at the given position is "free":
    /// nothing covers it from above, and at least one of its left/right
    /// neighbors at the same z is empty.
    func isFree(at position: Position) -> Bool {
        guard tiles[position] != nil else { return false }
        if hasCover(at: position) { return false }
        return !hasNeighbor(at: position, dx: -2) || !hasNeighbor(at: position, dx: 2)
    }

    /// Any tile occupying a 2x2 block at z+1 that overlaps this position
    /// blocks it.
    private func hasCover(at position: Position) -> Bool {
        let cover = position.z + 1
        for dx in -1...1 {
            for dy in -1...1 {
                let candidate = Position(x: position.x + dx, y: position.y + dy, z: cover)
                if tiles[candidate] != nil { return true }
            }
        }
        return false
    }

    /// A neighbor is any tile at the same z whose 2x2 block overlaps the
    /// target side. Two tiles overlap horizontally when their y-ranges
    /// intersect and their x-positions differ by less than 2.
    private func hasNeighbor(at position: Position, dx: Int) -> Bool {
        for dy in -1...1 {
            let candidate = Position(x: position.x + dx, y: position.y + dy, z: position.z)
            if tiles[candidate] != nil { return true }
        }
        return false
    }

    /// All free tiles on the board.
    func freeTiles() -> [PlacedTile] {
        placedTiles.filter { isFree(at: $0.position) }
    }

    /// Removes a tile by its id. Returns the placed tile if it existed.
    @discardableResult
    mutating func remove(tileId: Int) -> PlacedTile? {
        for (pos, tile) in tiles where tile.id == tileId {
            tiles.removeValue(forKey: pos)
            return PlacedTile(tile: tile, position: pos)
        }
        return nil
    }

    /// Restores a previously removed tile to its position. Used by undo.
    mutating func restore(_ placed: PlacedTile) {
        tiles[placed.position] = placed.tile
    }

    /// Replaces all tile placements at once. Used by Shuffle to re-deal
    /// the remaining tiles into new positions.
    mutating func replaceTiles(_ newTiles: [Position: Tile]) {
        precondition(newTiles.count == tiles.count,
                     "Shuffled tile count must match current count")
        tiles = newTiles
    }
}
