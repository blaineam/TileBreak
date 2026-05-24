import Foundation

/// A single Mahjong tile.
///
/// Tiles are grouped into match-equivalence classes via ``matchKey``:
/// identical tiles share a key, plus all flowers share one key and all
/// seasons share another (American convention). The strict variant
/// compares ``identityKey`` instead.
struct Tile: Hashable, Sendable, Identifiable {
    enum Suit: String, Hashable, Sendable, CaseIterable {
        case bamboo, dots, characters, winds, dragons, flowers, seasons
    }

    /// Stable identity for an individual tile instance on the board.
    let id: Int
    let suit: Suit
    /// Suit-specific rank.
    /// - bamboo/dots/characters: 1...9
    /// - winds: 1...4 (E,S,W,N)
    /// - dragons: 1...3 (Red, Green, White)
    /// - flowers: 1...4 (Plum, Orchid, Chrysanthemum, Bamboo)
    /// - seasons: 1...4 (Spring, Summer, Autumn, Winter)
    let rank: Int

    /// Key used for the American matching variant: flowers all share one
    /// key, seasons all share one key, everything else is identical-match.
    var matchKey: String {
        switch suit {
        case .flowers: return "flowers:any"
        case .seasons: return "seasons:any"
        default: return "\(suit.rawValue):\(rank)"
        }
    }

    /// Key used for the strict matching variant: identical tiles only.
    var identityKey: String { "\(suit.rawValue):\(rank)" }
}

extension Tile {
    /// Display glyph for the tile face. Kept simple so we can render
    /// in SpriteKit without bundled image assets.
    var glyph: String {
        switch suit {
        case .bamboo:
            return ["🀐", "🀑", "🀒", "🀓", "🀔", "🀕", "🀖", "🀗", "🀘"][safe: rank - 1] ?? "🀐"
        case .dots:
            return ["🀙", "🀚", "🀛", "🀜", "🀝", "🀞", "🀟", "🀠", "🀡"][safe: rank - 1] ?? "🀙"
        case .characters:
            return ["🀇", "🀈", "🀉", "🀊", "🀋", "🀌", "🀍", "🀎", "🀏"][safe: rank - 1] ?? "🀇"
        case .winds:
            return ["🀀", "🀁", "🀂", "🀃"][safe: rank - 1] ?? "🀀"
        case .dragons:
            return ["🀄", "🀅", "🀆"][safe: rank - 1] ?? "🀄"
        case .flowers:
            return ["🀢", "🀣", "🀤", "🀥"][safe: rank - 1] ?? "🀢"
        case .seasons:
            return ["🀦", "🀧", "🀨", "🀩"][safe: rank - 1] ?? "🀦"
        }
    }

    /// True for tiles that match by group (any flower matches any flower,
    /// any season matches any season). Always false in strict mode.
    var isGrouped: Bool { suit == .flowers || suit == .seasons }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
