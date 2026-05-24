import Foundation

/// A layout is just a list of grid positions where tiles can sit.
/// The count must be even (every tile needs a match partner).
///
/// Grid units: each tile occupies a 2x2 block. A ``Position`` names the
/// upper-left grid cell of the tile. ``z`` is the stacking layer (0 = bottom).
struct Layout: Sendable, Identifiable, Hashable {
    /// Concrete layout identifiers + a meta `random` selector that picks
    /// one of the concrete layouts each game.
    enum ID: String, Sendable, Hashable, CaseIterable, Codable {
        case random
        case garden, pyramid, turtle, cross, diamond, tower, bricks
    }

    let id: ID
    let displayName: String
    let positions: [Position]

    init(id: ID, displayName: String, positions: [Position]) {
        precondition(positions.count.isMultiple(of: 2),
                     "Layout must have an even number of positions (got \(positions.count))")
        self.id = id
        self.displayName = displayName
        self.positions = positions
    }

    /// Grid bounds used by the renderer to size the board.
    var bounds: (xRange: ClosedRange<Int>, yRange: ClosedRange<Int>, zMax: Int) {
        let xs = positions.map(\.x)
        let ys = positions.map(\.y)
        let zs = positions.map(\.z)
        return (
            (xs.min() ?? 0)...(xs.max().map { $0 + 2 } ?? 2),
            (ys.min() ?? 0)...(ys.max().map { $0 + 2 } ?? 2),
            zs.max() ?? 0
        )
    }
}

enum LayoutCatalog {

    // MARK: - Existing portrait layouts

    /// 144-tile garden pattern — narrow base (7 wide) with deep stacking
    /// so each tile gets plenty of screen real estate.
    /// - Z 0: 7 × 8 = 56
    /// - Z 1: 6 × 6 = 36 (centered)
    /// - Z 2: 5 × 4 = 20 (centered)
    /// - Z 3: 4 × 4 = 16 (centered)
    /// - Z 4: 4 × 4 = 16 (cap)
    static let garden: Layout = {
        var positions: [Position] = []
        let layers: [(cols: Int, rows: Int, xOff: Int, yOff: Int)] = [
            (7, 8, 0, 0),
            (6, 6, 1, 2),
            (5, 4, 2, 4),
            (4, 4, 3, 4),
            (4, 4, 3, 4)
        ]
        for (z, layer) in layers.enumerated() {
            for r in 0..<layer.rows {
                for c in 0..<layer.cols {
                    positions.append(Position(
                        x: layer.xOff + c * 2,
                        y: layer.yOff + r * 2,
                        z: z
                    ))
                }
            }
        }
        return Layout(id: .garden, displayName: "Garden", positions: positions)
    }()

    /// 144-tile narrow brick pyramid. Each upper tile bridges the seam
    /// between two tiles below — pure X-offset stacking, Y stays aligned.
    /// Capped at 7 wide so tiles render large on portrait phones.
    /// - Z 0: 7 × 8 = 56  (even x)
    /// - Z 1: 6 × 6 = 36  (odd x, brick from Z 0)
    /// - Z 2: 5 × 4 = 20  (even x at Z 1 seams)
    /// - Z 3: 4 × 4 = 16  (odd x at Z 2 seams)
    /// - Z 4: 4 × 4 = 16  (even x cap)
    static let pyramid: Layout = {
        var positions: [Position] = []
        // (cols, rows, xOff, yOff) — xOff alternates to brick-stack.
        let layers: [(cols: Int, rows: Int, xOff: Int, yOff: Int)] = [
            (7, 8, 0, 0),
            (6, 6, 1, 2),
            (5, 4, 2, 4),
            (4, 4, 3, 4),
            (4, 4, 4, 4)
        ]
        for (z, layer) in layers.enumerated() {
            for r in 0..<layer.rows {
                for c in 0..<layer.cols {
                    positions.append(Position(
                        x: layer.xOff + c * 2,
                        y: layer.yOff + r * 2,
                        z: z
                    ))
                }
            }
        }
        return Layout(id: .pyramid, displayName: "Pyramid", positions: positions)
    }()

    /// Canonical 144-tile turtle, portrait-oriented.
    static let turtle: Layout = {
        var positions: [Position] = []
        let colSpecs: [(x: Int, height: Int)] = [
            ( 0, 12), ( 2,  8), ( 4, 10), ( 6, 12),
            ( 8, 12), (10, 10), (12,  8), (14, 12)
        ]
        for spec in colSpecs {
            let startY = 14 - spec.height
            for i in 0..<spec.height {
                positions.append(Position(x: spec.x, y: startY + i * 2, z: 0))
            }
        }
        positions.append(Position(x: 6, y: -2, z: 0))
        positions.append(Position(x: 8, y: -2, z: 0))
        positions.append(Position(x: 7, y: 28, z: 0))
        // Layer 1 — 6 × 6 block, X-bricked so each tile rests on the
        // seam between two Z=0 columns (odd x = 3, 5, 7, 9, 11, 13).
        for r in 0..<6 {
            for c in 0..<6 {
                positions.append(Position(x: 3 + c * 2, y: 8 + r * 2, z: 1))
            }
        }
        // Layer 2 — 4 × 4, bricked from Z=1 (back to even x = 4, 6, 8, 10).
        for r in 0..<4 {
            for c in 0..<4 {
                positions.append(Position(x: 4 + c * 2, y: 10 + r * 2, z: 2))
            }
        }
        // Layer 3 — 2 × 2, bricked from Z=2 (odd x = 5, 7).
        for r in 0..<2 {
            for c in 0..<2 {
                positions.append(Position(x: 5 + c * 2, y: 12 + r * 2, z: 3))
            }
        }
        // Layer 4 — capstone bridging Z=3's seam.
        positions.append(Position(x: 6, y: 13, z: 4))
        return Layout(id: .turtle, displayName: "Turtle", positions: positions)
    }()

    // MARK: - New layouts

    /// 144-tile Latin/Christian cross — longer horizontal arms (10 wide)
    /// so it doesn't read as a T-rex. Above:below-the-arm ratio is 1:2.
    /// - Z 0 base: vertical 4 × 12 + horizontal 10 × 3 − 4 × 3 overlap = 66
    /// - Z 1 brick: vertical 3 × 10 + horizontal 9 × 2 − 3 × 2 overlap = 42
    /// - Z 2: 4 × 4 intersection block = 16
    /// - Z 3: 4 × 4 cap on top = 16
    /// - Z 4: 2 × 2 capstone = 4
    static let cross: Layout = {
        var seen: Set<Position> = []
        var positions: [Position] = []
        func add(_ p: Position) {
            if seen.insert(p).inserted { positions.append(p) }
        }

        // Layer 0 — base silhouette.
        // Vertical: 4 cols (x = 6, 8, 10, 12) × 12 rows (y = 0..22)
        for r in 0..<12 {
            for c in 3..<7 {
                add(Position(x: c * 2, y: r * 2, z: 0))
            }
        }
        // Horizontal: 10 cols (x = 0..18) × 3 rows (y = 6, 8, 10) at
        // upper-third. Arm extends 3 cols each side past the vertical,
        // and vertical rows 6..11 extend below — reads as a crucifix.
        for r in 3..<6 {
            for c in 0..<10 {
                add(Position(x: c * 2, y: r * 2, z: 0))
            }
        }

        // Layer 1 — brick-stacked smaller cross. Odd x positions sit on
        // the seams between Z=0 tiles.
        // Vertical: 3 cols at x=7,9,11 × 10 rows (y = 1..19).
        for r in 0..<10 {
            for cx in [7, 9, 11] {
                add(Position(x: cx, y: 1 + r * 2, z: 1))
            }
        }
        // Horizontal: 9 cols at odd x × 2 rows (y = 7, 9).
        for r in 0..<2 {
            for cx in stride(from: 1, through: 17, by: 2) {
                add(Position(x: cx, y: 7 + r * 2, z: 1))
            }
        }

        // Layer 2 — 4 × 4 intersection block (back to even x).
        for r in 2..<6 {
            for c in 3..<7 {
                add(Position(x: c * 2, y: r * 2, z: 2))
            }
        }

        // Layer 3 — 4 × 4 cap above the intersection.
        for r in 2..<6 {
            for c in 3..<7 {
                add(Position(x: c * 2, y: r * 2, z: 3))
            }
        }

        // Layer 4 — 2 × 2 capstone.
        for r in 3..<5 {
            for c in 4..<6 {
                add(Position(x: c * 2, y: r * 2, z: 4))
            }
        }

        return Layout(id: .cross, displayName: "Cross", positions: positions)
    }()

    /// 144-tile concentric-diamond tower.
    /// - Layer 0: diamond radius 6 = 85
    /// - Layer 1: diamond radius 4 = 41
    /// - Layer 2: diamond radius 2 = 13
    /// - Layer 3: diamond radius 1 =  5
    static let diamond: Layout = {
        func diamondPositions(radius: Int, z: Int, centerX: Int, centerY: Int) -> [Position] {
            var result: [Position] = []
            for dy in -radius...radius {
                let span = radius - abs(dy)
                for dx in -span...span {
                    result.append(Position(
                        x: (centerX + dx) * 2,
                        y: (centerY + dy) * 2,
                        z: z
                    ))
                }
            }
            return result
        }
        let cx = 6, cy = 6
        var positions: [Position] = []
        positions += diamondPositions(radius: 6, z: 0, centerX: cx, centerY: cy)
        positions += diamondPositions(radius: 4, z: 1, centerX: cx, centerY: cy)
        positions += diamondPositions(radius: 2, z: 2, centerX: cx, centerY: cy)
        positions += diamondPositions(radius: 1, z: 3, centerX: cx, centerY: cy)
        return Layout(id: .diamond, displayName: "Diamond", positions: positions)
    }()

    /// 144-tile brick-stacked layout. Each upper tile rests on exactly
    /// two tiles in the layer below. Capped at 6 wide so the bricks
    /// stack tall and tiles render large.
    /// - Z 0: 6 × 8 = 48
    /// - Z 1: 5 × 8 = 40   (X-inset by 1, brick from Z 0)
    /// - Z 2: 4 × 6 = 24
    /// - Z 3: 4 × 4 = 16
    /// - Z 4: 4 × 4 = 16
    static let bricks: Layout = {
        var positions: [Position] = []
        let layers: [(cols: Int, rows: Int, xOff: Int, yOff: Int)] = [
            (6, 8, 0, 0),
            (5, 8, 1, 0),
            (4, 6, 2, 2),
            (4, 4, 2, 3),
            (4, 4, 2, 3)
        ]
        for (z, layer) in layers.enumerated() {
            for r in 0..<layer.rows {
                for c in 0..<layer.cols {
                    positions.append(Position(
                        x: layer.xOff + c * 2,
                        y: layer.yOff + r * 2,
                        z: z
                    ))
                }
            }
        }
        return Layout(id: .bricks, displayName: "Bricks", positions: positions)
    }()

    /// 144-tile narrow tower with brick-stacked caps. Each upper layer
    /// is X-shifted by 1 grid unit so its tiles bridge the seams below.
    /// - Z 0:  8 × 14 = 112
    /// - Z 1:  4 ×  6 =  24  (X-bricked, odd x = 5, 7, 9, 11)
    /// - Z 2:  2 ×  4 =   8  (bricked from Z=1, even x = 6, 8)
    static let tower: Layout = {
        var positions: [Position] = []
        for row in 0..<14 {
            for col in 0..<8 {
                positions.append(Position(x: col * 2, y: row * 2, z: 0))
            }
        }
        for row in 0..<6 {
            for col in 0..<4 {
                positions.append(Position(x: 5 + col * 2, y: 4 + row * 2, z: 1))
            }
        }
        for row in 0..<4 {
            for col in 0..<2 {
                positions.append(Position(x: 6 + col * 2, y: 6 + row * 2, z: 2))
            }
        }
        return Layout(id: .tower, displayName: "Tower", positions: positions)
    }()

    /// All concrete layouts (excludes the `random` selector).
    static let concrete: [Layout] = [garden, pyramid, turtle, cross, diamond, tower, bricks]

    /// Resolves a possibly-`.random` ID into a concrete layout.
    /// `.random` picks one of the concrete layouts each call, so calling
    /// this at game start gives the player variety.
    static func layout(for id: Layout.ID) -> Layout {
        switch id {
        case .random:
            return concrete.randomElement() ?? garden
        case .garden:  return garden
        case .pyramid: return pyramid
        case .turtle:  return turtle
        case .cross:   return cross
        case .diamond: return diamond
        case .tower:   return tower
        case .bricks:  return bricks
        }
    }

    /// All layouts as they appear in the Settings picker.
    /// Random comes first so it's the prominent option.
    static let pickerOrder: [Layout.ID] = [
        .random, .garden, .pyramid, .turtle, .cross, .diamond, .tower, .bricks
    ]

    /// Display name for an ID without resolving (so `.random` reads as
    /// "Random" instead of whichever concrete layout was picked).
    static func displayName(for id: Layout.ID) -> String {
        switch id {
        case .random:  return "Random"
        case .garden:  return "Garden"
        case .pyramid: return "Pyramid"
        case .turtle:  return "Turtle"
        case .cross:   return "Cross"
        case .diamond: return "Diamond"
        case .tower:   return "Tower"
        case .bricks:  return "Bricks"
        }
    }
}
