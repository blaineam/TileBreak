import Foundation

/// Board grid position. The board has discrete half-step units along x/y
/// to allow tiles to sit on half-row offsets (used by some classic
/// layouts like the turtle's leftmost row).
///
/// - x: column in half-units. Standard layouts use a 30-wide grid.
/// - y: row in half-units. Standard layouts use a 16-tall grid.
/// - z: stacking level, 0 = bottom.
struct Position: Hashable, Sendable {
    let x: Int
    let y: Int
    let z: Int
}

/// A tile placed at a board position.
struct PlacedTile: Hashable, Sendable, Identifiable {
    let tile: Tile
    let position: Position
    var id: Int { tile.id }
}
