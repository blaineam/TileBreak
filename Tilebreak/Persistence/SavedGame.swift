import Foundation

/// Snapshot of an in-progress game. Stores the tile placements (so the
/// shuffle that was rolled isn't lost), the elapsed time net of pauses,
/// the score and combo state, and the chosen rules/theme/layout so
/// resuming feels seamless.
struct SavedGame: Codable, Sendable {
    let layoutId: Layout.ID
    let rulesRaw: String
    let elapsedSeconds: Double
    let score: Int
    let combo: Int
    let bestCombo: Int
    let matches: Int
    let undosUsed: Int
    let hintsUsed: Int
    let shufflesUsed: Int
    /// Placed tiles still on the board.
    let tiles: [PlacedSnapshot]

    struct PlacedSnapshot: Codable, Sendable {
        let id: Int
        let suit: String
        let rank: Int
        let x: Int
        let y: Int
        let z: Int
    }
}

extension Tile {
    init?(from snap: SavedGame.PlacedSnapshot) {
        guard let suit = Suit(rawValue: snap.suit) else { return nil }
        self.init(id: snap.id, suit: suit, rank: snap.rank)
    }

    func snapshot(at position: Position) -> SavedGame.PlacedSnapshot {
        SavedGame.PlacedSnapshot(
            id: id, suit: suit.rawValue, rank: rank,
            x: position.x, y: position.y, z: position.z
        )
    }
}
