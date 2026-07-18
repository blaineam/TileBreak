import Foundation

/// A layout is just a list of grid positions where tiles can sit.
/// The count must be even (every tile needs a match partner).
///
/// Grid units: each tile occupies a 2x2 block. A ``Position`` names the
/// upper-left grid cell of the tile. ``z`` is the stacking layer (0 = bottom).
struct Layout: Sendable, Identifiable, Hashable {
    /// Concrete layout identifiers + per-mode `random` selectors that
    /// pick one of that mode's concrete layouts each game.
    enum ID: String, Sendable, Hashable, CaseIterable, Codable {
        case random
        case garden, pyramid, turtle, cross, diamond, tower, bricks
        // Arcade — reduced tile counts, smaller grids, bigger tiles.
        case arcadeRandom
        case blossom, lantern, bridge, kite
    }

    let id: ID
    let displayName: String
    let positions: [Position]
    /// Which mode offers this layout.
    let mode: GameMode

    /// How many tiles this layout holds. Nothing in the game assumes
    /// 144: the tile pool is dealt to fit whatever a layout declares.
    var tileCount: Int { positions.count }

    init(id: ID, displayName: String, mode: GameMode = .classic, positions: [Position]) {
        precondition(positions.count.isMultiple(of: 2),
                     "Layout must have an even number of positions (got \(positions.count))")
        precondition(positions.count <= Layout.maxTileCount,
                     "Layout needs \(positions.count) tiles but the pool caps at \(Layout.maxTileCount)")
        self.id = id
        self.displayName = displayName
        self.mode = mode
        self.positions = positions
    }

    /// Upper bound on tiles a layout may declare — the size of the
    /// smallest tile pool (`TileSet.strict`/`.standard`, both 144).
    static let maxTileCount = 144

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

    // MARK: - Building blocks
    //
    // Most layouts are a stack of rectangular layers, so that pattern is
    // factored out here. Adding a layout is then a handful of numbers
    // rather than a fresh set of nested loops — which is the whole point
    // of making tile count a parameter instead of a constant.

    /// One rectangular layer of a stacked layout.
    /// `xOff`/`yOff` are in grid units; offsetting by an odd number
    /// brick-stacks the layer onto the seams of the one below.
    struct Layer: Sendable {
        let cols: Int
        let rows: Int
        let xOff: Int
        let yOff: Int

        init(_ cols: Int, _ rows: Int, x xOff: Int = 0, y yOff: Int = 0) {
            self.cols = cols
            self.rows = rows
            self.xOff = xOff
            self.yOff = yOff
        }

        var tileCount: Int { cols * rows }
    }

    /// Expands stacked rectangular layers into positions, z ascending.
    static func stack(_ layers: [Layer]) -> [Position] {
        var positions: [Position] = []
        positions.reserveCapacity(layers.reduce(0) { $0 + $1.tileCount })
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
        return positions
    }

    /// A diamond (rotated square) of tiles centred on `centerX`/`centerY`.
    static func diamondLayer(radius: Int, z: Int, centerX: Int, centerY: Int) -> [Position] {
        var result: [Position] = []
        for dy in -radius...radius {
            let span = radius - abs(dy)
            for dx in -span...span {
                result.append(Position(x: (centerX + dx) * 2, y: (centerY + dy) * 2, z: z))
            }
        }
        return result
    }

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

    // MARK: - Arcade layouts
    //
    // Fewer tiles on a tighter grid. BoardScene sizes tiles to fit the
    // layout's grid bounds, so shrinking the footprint is what makes the
    // tiles render larger — the reduced count follows from the smaller
    // grid rather than being imposed separately.
    //
    // Each is ≤ 6 columns and ≤ 7 rows, against Classic's 7×8 base.

    /// 72 tiles — a compact stacked block, the arcade counterpart to Garden.
    /// - Z 0: 6 × 6 = 36
    /// - Z 1: 5 × 4 = 20 (bricked onto the seams below)
    /// - Z 2: 4 × 4 = 16
    static let blossom = Layout(
        id: .blossom, displayName: "Blossom", mode: .arcade,
        positions: stack([
            Layer(6, 6),
            Layer(5, 4, x: 1, y: 2),
            Layer(4, 4, x: 2, y: 2)
        ])
    )

    /// 60 tiles — tall and narrow with a two-column crown.
    /// - Z 0: 6 × 6 = 36
    /// - Z 1: 4 × 4 = 16
    /// - Z 2: 2 × 4 =  8
    static let lantern = Layout(
        id: .lantern, displayName: "Lantern", mode: .arcade,
        positions: stack([
            Layer(6, 6),
            Layer(4, 4, x: 2, y: 2),
            Layer(2, 4, x: 4, y: 2)
        ])
    )

    /// 48 tiles — wide and shallow, the quickest board in the game.
    /// - Z 0: 6 × 4 = 24
    /// - Z 1: 5 × 2 = 10 (bricked)
    /// - Z 2: 4 × 2 =  8
    /// - Z 3: 3 × 2 =  6 (bricked)
    static let bridge = Layout(
        id: .bridge, displayName: "Bridge", mode: .arcade,
        positions: stack([
            Layer(6, 4),
            Layer(5, 2, x: 1, y: 2),
            Layer(4, 2, x: 2, y: 2),
            Layer(3, 2, x: 3, y: 2)
        ])
    )

    /// 52 tiles — a chamfered block, so the silhouette reads differently
    /// from the squared-off arcade boards without growing the footprint.
    ///
    /// A true concentric diamond was the obvious choice here, but a
    /// diamond of radius r spans 2r+1 columns, so any diamond big enough
    /// to hold a reasonable base is wider than the narrowest Classic
    /// board — which would render *smaller* tiles than Classic and
    /// defeat the whole point of Arcade. Cutting the corners off a 6×6
    /// block gets the tapered look inside a 6-column budget.
    /// - Z 0: 6 × 6 less 4 corners = 32
    /// - Z 1: 4 × 4 = 16
    /// - Z 2: 2 × 2 =  4
    static let kite: Layout = {
        var positions: [Position] = []
        let corners: Set<[Int]> = [[0, 0], [5, 0], [0, 5], [5, 5]]
        for r in 0..<6 {
            for c in 0..<6 where !corners.contains([c, r]) {
                positions.append(Position(x: c * 2, y: r * 2, z: 0))
            }
        }
        positions += stack([Layer(4, 4, x: 2, y: 2)]).map {
            Position(x: $0.x, y: $0.y, z: 1)
        }
        positions += stack([Layer(2, 2, x: 4, y: 4)]).map {
            Position(x: $0.x, y: $0.y, z: 2)
        }
        return Layout(id: .kite, displayName: "Kite", mode: .arcade, positions: positions)
    }()

    // MARK: - Catalog

    /// Classic (144-tile) layouts, excluding the `.random` selector.
    static let classicLayouts: [Layout] = [
        garden, pyramid, turtle, cross, diamond, tower, bricks
    ]

    /// Arcade (reduced-count) layouts, excluding `.arcadeRandom`.
    static let arcadeLayouts: [Layout] = [blossom, lantern, bridge, kite]

    /// Every concrete layout across all modes.
    static let allLayouts: [Layout] = classicLayouts + arcadeLayouts

    /// Back-compat alias — `concrete` historically meant "the playable
    /// classic layouts", which is still what callers iterating the
    /// Classic picker want.
    static let concrete: [Layout] = classicLayouts

    /// Resolves a possibly-random ID into a concrete layout. Each mode's
    /// random selector only ever picks from that mode's own layouts, so
    /// Arcade can't hand back a 144-tile board.
    static func layout(for id: Layout.ID) -> Layout {
        switch id {
        case .random:       return classicLayouts.randomElement() ?? garden
        case .arcadeRandom: return arcadeLayouts.randomElement() ?? blossom
        case .garden:  return garden
        case .pyramid: return pyramid
        case .turtle:  return turtle
        case .cross:   return cross
        case .diamond: return diamond
        case .tower:   return tower
        case .bricks:  return bricks
        case .blossom: return blossom
        case .lantern: return lantern
        case .bridge:  return bridge
        case .kite:    return kite
        }
    }

    /// Which mode an ID belongs to.
    static func mode(for id: Layout.ID) -> GameMode {
        switch id {
        case .random, .garden, .pyramid, .turtle, .cross, .diamond, .tower, .bricks:
            return .classic
        case .arcadeRandom, .blossom, .lantern, .bridge, .kite:
            return .arcade
        }
    }

    /// All layouts as they appear in the Classic settings picker.
    /// Random comes first so it's the prominent option.
    static let pickerOrder: [Layout.ID] = GameMode.classic.pickerOrder

    /// Display name for an ID without resolving (so `.random` reads as
    /// "Random" instead of whichever concrete layout was picked).
    static func displayName(for id: Layout.ID) -> String {
        switch id {
        case .random, .arcadeRandom: return "Random"
        default: return layout(for: id).displayName
        }
    }

    /// Tile count for an ID. Random reports its mode's range rather than
    /// resolving, since resolving would pick a board at random.
    static func tileCountDescription(for id: Layout.ID) -> String {
        switch id {
        case .random, .arcadeRandom:
            let counts = mode(for: id).layouts.map(\.tileCount)
            let low = counts.min() ?? 0
            let high = counts.max() ?? 0
            return low == high ? "\(low) tiles" : "\(low)–\(high) tiles"
        default:
            return "\(layout(for: id).tileCount) tiles"
        }
    }
}
