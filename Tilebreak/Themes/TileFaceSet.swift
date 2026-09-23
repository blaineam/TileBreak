import Foundation
import UIKit

/// What goes on the face of a tile.
/// - ``text``: a unicode glyph rendered as a label.
/// - ``symbol``: an SF Symbol name rendered as an image.
/// - ``classic``: a procedurally-drawn classic Mahjong face for a given
///   (suit, rank); rendered via ``ClassicTileRenderer`` so it composites
///   onto our tile face without bringing its own tile rectangle along.
struct TileFace: Sendable, Hashable {
    enum Kind: Sendable, Hashable {
        case text(String)
        case symbol(String)
        case classic(Tile)
    }
    let kind: Kind
    let color: UIColor

    static func text(_ glyph: String, color: UIColor) -> TileFace {
        TileFace(kind: .text(glyph), color: color)
    }
    static func symbol(_ name: String, color: UIColor) -> TileFace {
        TileFace(kind: .symbol(name), color: color)
    }
    static func classic(_ tile: Tile) -> TileFace {
        TileFace(kind: .classic(tile),
                 color: ClassicTileRenderer.color(for: tile))
    }
}

/// A complete set of 42 faces — one per unique (suit, rank) identity.
/// Orthogonal to ``Theme``: any face set works on any theme.
struct TileFaceSet: Sendable, Identifiable, Hashable {
    enum ID: String, Sendable, Hashable, CaseIterable, Codable {
        case classic, symbols, garden, animals
    }

    let id: ID
    let displayName: String
    let subtitle: String

    /// Pure function returning the face for a given tile identity. Must
    /// be deterministic so two instances of the same tile always render
    /// identically (essential for matching).
    private let producer: @Sendable (Tile) -> TileFace

    init(id: ID, displayName: String, subtitle: String,
         producer: @escaping @Sendable (Tile) -> TileFace) {
        self.id = id
        self.displayName = displayName
        self.subtitle = subtitle
        self.producer = producer
    }

    func face(for tile: Tile) -> TileFace { producer(tile) }

    static func == (lhs: TileFaceSet, rhs: TileFaceSet) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum TileFaceCatalog {
    static let classic = TileFaceSet(
        id: .classic,
        displayName: String(localized: "Classic"),
        subtitle: String(localized: "Traditional Mahjong tiles"),
        producer: { tile in TileFace.classic(tile) }
    )

    static let symbols = TileFaceSet(
        id: .symbols,
        displayName: String(localized: "Icons"),
        subtitle: String(localized: "SF Symbol icons — modern look"),
        producer: { tile in
            let (name, color) = SymbolFaces.faceFor(tile)
            return TileFace.symbol(name, color: color)
        }
    )

    static let garden = TileFaceSet(
        id: .garden,
        displayName: String(localized: "Garden"),
        subtitle: String(localized: "Flowers, animals, weather"),
        producer: { tile in
            let (name, color) = GardenFaces.faceFor(tile)
            return TileFace.symbol(name, color: color)
        }
    )

    static let animals = TileFaceSet(
        id: .animals,
        displayName: String(localized: "Animals"),
        subtitle: String(localized: "42 critters in full color"),
        producer: { tile in
            TileFace.text(AnimalFaces.glyph(for: tile),
                          color: UIColor(white: 0.20, alpha: 1.0))
        }
    )

    static let all: [TileFaceSet] = [classic, symbols, garden, animals]
    static func set(for id: TileFaceSet.ID) -> TileFaceSet {
        all.first { $0.id == id } ?? classic
    }
}

// MARK: - Animals

private enum AnimalFaces {
    /// One emoji animal per identity, themed by suit:
    /// - bamboo:     creepy-crawlies (bugs, snails, butterflies)
    /// - dots:       small mammals (mouse → fox)
    /// - characters: large mammals (cow → elephant)
    /// - winds:      birds (four cardinal directions of flight)
    /// - dragons:    mythical (red dragon, dinosaur, unicorn)
    /// - flowers:    colorful fish & ornamental birds
    /// - seasons:    one animal per season (chick, turtle, turkey, penguin)
    static func glyph(for tile: Tile) -> String {
        switch tile.suit {
        case .bamboo:
            return at(["🐛", "🐌", "🐝", "🐞", "🦗", "🦋", "🐜", "🕷️", "🦂"],
                      tile.rank - 1, fallback: "🐛")
        case .dots:
            return at(["🐭", "🐹", "🐰", "🐿️", "🦔", "🐱", "🐶", "🐺", "🦊"],
                      tile.rank - 1, fallback: "🐭")
        case .characters:
            return at(["🐮", "🐷", "🐴", "🦌", "🐯", "🦁", "🐻", "🦓", "🐘"],
                      tile.rank - 1, fallback: "🐮")
        case .winds:
            return at(["🐦", "🦉", "🦅", "🦢"], tile.rank - 1, fallback: "🐦")
        case .dragons:
            return at(["🐉", "🦕", "🦄"], tile.rank - 1, fallback: "🐉")
        case .flowers:
            return at(["🐠", "🦜", "🦩", "🦚"], tile.rank - 1, fallback: "🐠")
        case .seasons:
            return at(["🐣", "🐢", "🦃", "🐧"], tile.rank - 1, fallback: "🐣")
        }
    }

    private static func at(_ arr: [String], _ i: Int, fallback: String) -> String {
        arr.indices.contains(i) ? arr[i] : fallback
    }
}

// Classic faces are now drawn via ``ClassicTileRenderer`` — the legacy
// unicode-glyph path used to live here.

// MARK: - Symbols (modern SF Symbol set)

private enum SymbolFaces {
    static func faceFor(_ tile: Tile) -> (name: String, color: UIColor) {
        switch tile.suit {
        case .bamboo:
            // Plants and bugs — green family.
            return (bambooNames[safeIdx(tile.rank - 1, in: bambooNames)],
                    UIColor(red: 0.18, green: 0.55, blue: 0.32, alpha: 1.0))
        case .dots:
            // Geometric — red family.
            return (dotsNames[safeIdx(tile.rank - 1, in: dotsNames)],
                    UIColor(red: 0.78, green: 0.22, blue: 0.30, alpha: 1.0))
        case .characters:
            // Tools — slate family.
            return (charsNames[safeIdx(tile.rank - 1, in: charsNames)],
                    UIColor(red: 0.20, green: 0.24, blue: 0.32, alpha: 1.0))
        case .winds:
            return (windNames[safeIdx(tile.rank - 1, in: windNames)],
                    UIColor(red: 0.30, green: 0.40, blue: 0.65, alpha: 1.0))
        case .dragons:
            let pairs: [(String, UIColor)] = [
                ("flame.fill",      UIColor(red: 0.85, green: 0.30, blue: 0.20, alpha: 1.0)),
                // Was leaf.fill (green) — identical to the green bamboo leaf.fill on
                // the same board. Distinct green emblem so the pairs aren't confusable.
                ("circle.hexagongrid.fill", UIColor(red: 0.25, green: 0.65, blue: 0.35, alpha: 1.0)),
                ("snowflake",       UIColor(red: 0.85, green: 0.88, blue: 0.92, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        case .flowers:
            return (flowerNames[safeIdx(tile.rank - 1, in: flowerNames)],
                    UIColor(red: 0.85, green: 0.40, blue: 0.55, alpha: 1.0))
        case .seasons:
            let pairs: [(String, UIColor)] = [
                ("cloud.sun.fill",      UIColor(red: 0.40, green: 0.78, blue: 0.55, alpha: 1.0)),
                ("sun.max.fill",        UIColor(red: 0.95, green: 0.75, blue: 0.20, alpha: 1.0)),
                ("leaf.arrow.triangle.circlepath", UIColor(red: 0.85, green: 0.50, blue: 0.20, alpha: 1.0)),
                ("snowflake",           UIColor(red: 0.55, green: 0.75, blue: 0.95, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        }
    }

    private static let bambooNames = [
        "leaf.fill", "camera.macro", "tree.fill", "laurel.leading",
        "laurel.trailing", "ant.fill", "ladybug.fill", "fish.fill", "bird.fill"
    ]
    private static let dotsNames = [
        "circle.fill", "circlebadge.2.fill", "triangle.fill",
        "square.fill", "diamond.fill", "hexagon.fill",
        "seal.fill", "star.fill", "sparkle"
    ]
    private static let charsNames = [
        "hammer.fill", "screwdriver.fill", "scissors", "paintbrush.fill",
        "pencil", "ruler.fill", "wrench.adjustable.fill",
        "gearshape.fill", "magnifyingglass"
    ]
    private static let windNames = [
        "arrow.up", "arrow.right", "arrow.down", "arrow.left"
    ]
    private static let flowerNames = [
        "leaf.circle.fill", "fan.fill", "camera.aperture", "rosette"
    ]

    private static func safeIdx<T>(_ i: Int, in arr: [T]) -> Int {
        guard !arr.isEmpty else { return 0 }
        return max(0, min(arr.count - 1, i))
    }
}

// MARK: - Garden (nature-leaning SF Symbol set)

private enum GardenFaces {
    static func faceFor(_ tile: Tile) -> (name: String, color: UIColor) {
        switch tile.suit {
        case .bamboo:
            return (bambooNames[safeIdx(tile.rank - 1, in: bambooNames)],
                    UIColor(red: 0.20, green: 0.60, blue: 0.30, alpha: 1.0))
        case .dots:
            return (dotsNames[safeIdx(tile.rank - 1, in: dotsNames)],
                    UIColor(red: 0.95, green: 0.60, blue: 0.30, alpha: 1.0))
        case .characters:
            return (charsNames[safeIdx(tile.rank - 1, in: charsNames)],
                    UIColor(red: 0.75, green: 0.25, blue: 0.50, alpha: 1.0))
        case .winds:
            let pairs: [(String, UIColor)] = [
                ("wind",                UIColor(red: 0.50, green: 0.70, blue: 0.90, alpha: 1.0)),
                ("tornado",             UIColor(red: 0.50, green: 0.55, blue: 0.85, alpha: 1.0)),
                ("hurricane",           UIColor(red: 0.40, green: 0.50, blue: 0.80, alpha: 1.0)),
                ("aqi.medium",          UIColor(red: 0.30, green: 0.45, blue: 0.75, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        case .dragons:
            let pairs: [(String, UIColor)] = [
                ("flame",       UIColor(red: 0.95, green: 0.40, blue: 0.20, alpha: 1.0)),
                ("drop.fill",   UIColor(red: 0.30, green: 0.65, blue: 0.95, alpha: 1.0)),
                ("bolt.fill",   UIColor(red: 0.95, green: 0.85, blue: 0.30, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        case .flowers:
            let pairs: [(String, UIColor)] = [
                ("camera.macro.circle.fill",  UIColor(red: 0.95, green: 0.50, blue: 0.65, alpha: 1.0)),
                ("circle.hexagongrid.fill",   UIColor(red: 0.85, green: 0.30, blue: 0.45, alpha: 1.0)),
                ("seal.fill",                 UIColor(red: 0.95, green: 0.65, blue: 0.45, alpha: 1.0)),
                ("rosette",                   UIColor(red: 0.75, green: 0.40, blue: 0.65, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        case .seasons:
            let pairs: [(String, UIColor)] = [
                ("camera.macro",       UIColor(red: 0.55, green: 0.85, blue: 0.55, alpha: 1.0)),
                ("sun.max.fill",       UIColor(red: 0.95, green: 0.75, blue: 0.20, alpha: 1.0)),
                ("leaf.fill",          UIColor(red: 0.85, green: 0.50, blue: 0.20, alpha: 1.0)),
                ("snowflake.circle.fill", UIColor(red: 0.60, green: 0.80, blue: 0.95, alpha: 1.0))
            ]
            let i = safeIdx(tile.rank - 1, in: pairs)
            return pairs[i]
        }
    }

    private static let bambooNames = [
        // Was [leaf, leaf.fill, tree, tree.fill, …] — the outline+filled variants
        // render as identical green pairs at tile size. All distinct now.
        "leaf.fill", "camera.macro", "tree.fill", "carrot.fill", "tortoise.fill",
        "hare.fill", "ant.fill", "ladybug.fill", "fish.fill"
    ]
    private static let dotsNames = [
        "sun.min.fill", "sun.max.fill", "moon.fill", "moon.stars.fill",
        "cloud.fill", "cloud.rain.fill", "cloud.bolt.fill",
        "sparkles", "star.fill"
    ]
    private static let charsNames = [
        "heart.fill", "diamond.fill", "suit.spade.fill", "suit.club.fill",
        "moonphase.full.moon", "circle.grid.cross.fill",
        "gift.fill", "crown.fill", "key.fill"
    ]

    private static func safeIdx<T>(_ i: Int, in arr: [T]) -> Int {
        guard !arr.isEmpty else { return 0 }
        return max(0, min(arr.count - 1, i))
    }
}
