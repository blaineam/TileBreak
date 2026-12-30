import Foundation

/// A layout is just a list of grid positions where tiles can sit.
/// The count must be even (every tile needs a match partner).
///
/// Grid units: each tile occupies a 2x2 block. A ``Position`` names the
/// upper-left grid cell of the tile. ``z`` is the stacking layer (0 = bottom).
struct Layout: Sendable, Identifiable, Hashable {
    /// Concrete layout identifiers + per-mode `random` selectors that
    /// pick one of that mode's concrete layouts each game.
    ///
    /// A struct (not a closed enum) so pack layouts, whose ids come from the
    /// shipped pack JSON, can exist alongside the built-in ones. `allCases`
    /// lists only the built-in ids; pack layouts are never part of the
    /// "clear every layout" achievements.
    struct ID: RawRepresentable, Sendable, Hashable, Codable, CaseIterable {
        let rawValue: String

        private init(_ raw: String) { rawValue = raw }

        /// Built-in ids and ids of known pack layouts only.
        init?(rawValue: String) {
            guard Self.allCases.contains(where: { $0.rawValue == rawValue })
                    || PackCatalog.shared.layoutDef(id: rawValue) != nil else { return nil }
            self.rawValue = rawValue
        }

        static let random = ID("random")
        static let garden = ID("garden"), pyramid = ID("pyramid"), turtle = ID("turtle")
        static let cross = ID("cross"), diamond = ID("diamond"), tower = ID("tower"), bricks = ID("bricks")
        // Arcade — reduced tile counts, smaller grids, bigger tiles.
        static let arcadeRandom = ID("arcadeRandom")
        static let blossom = ID("blossom"), lantern = ID("lantern"), bridge = ID("bridge"), kite = ID("kite")
        static let pebble = ID("pebble"), domino = ID("domino"), torii = ID("torii")
        static let chevron = ID("chevron"), ladder = ID("ladder"), arch = ID("arch")
        static let ring = ID("ring"), plus = ID("plus"), hourglass = ID("hourglass")
        static let steps = ID("steps"), crown = ID("crown"), mosaic = ID("mosaic")

        static let allCases: [ID] = [
            .random, .garden, .pyramid, .turtle, .cross, .diamond, .tower, .bricks,
            .arcadeRandom, .blossom, .lantern, .bridge, .kite,
            .pebble, .domino, .torii, .chevron, .ladder, .arch,
            .ring, .plus, .hourglass, .steps, .crown, .mosaic,
        ]

        /// An id for a pack layout (already validated by the catalog).
        static func pack(_ raw: String) -> ID { ID(raw) }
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

    /// Human-readable grid footprint, e.g. `6 cols x 8 rows, 3 layers`.
    /// The footprint — not the tile count — is what decides how large
    /// tiles render, so this is the number to look at when a layout
    /// comes out smaller than expected.
    var gridDescription: String {
        let b = bounds
        let cols = (b.xRange.upperBound - b.xRange.lowerBound) / 2
        let rows = (b.yRange.upperBound - b.yRange.lowerBound) / 2
        return "\(cols) cols x \(rows) rows, \(b.zMax + 1) layers"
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

    /// Builds one layer from an ASCII mask, so a layout's silhouette is
    /// legible in the source rather than implied by nested loops.
    ///
    /// `#` places a tile, any other character leaves the cell empty. The
    /// first string is the layer's **top** row as written, which is what
    /// makes the art match what you see on screen.
    ///
    ///     mask(["..##..",
    ///           ".####.",
    ///           "######"], z: 0)
    ///
    /// Grid units are the same as everywhere else: each tile occupies a
    /// 2×2 block, so column `c` sits at `x = xOff + c * 2`.
    static func mask(_ rows: [String], z: Int, xOff: Int = 0, yOff: Int = 0) -> [Position] {
        var positions: [Position] = []
        for (r, row) in rows.enumerated() {
            for (c, ch) in row.enumerated() where ch == "#" {
                positions.append(Position(x: xOff + c * 2, y: yOff + r * 2, z: z))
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
        return Layout(id: .garden, displayName: String(localized: "Garden"), positions: positions)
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
        return Layout(id: .pyramid, displayName: String(localized: "Pyramid"), positions: positions)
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
        return Layout(id: .turtle, displayName: String(localized: "Turtle"), positions: positions)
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

        return Layout(id: .cross, displayName: String(localized: "Cross"), positions: positions)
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
        return Layout(id: .diamond, displayName: String(localized: "Diamond"), positions: positions)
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
        return Layout(id: .bricks, displayName: String(localized: "Bricks"), positions: positions)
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
        return Layout(id: .tower, displayName: String(localized: "Tower"), positions: positions)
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
        id: .blossom, displayName: String(localized: "Blossom"), mode: .arcade,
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
        id: .lantern, displayName: String(localized: "Lantern"), mode: .arcade,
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
        id: .bridge, displayName: String(localized: "Bridge"), mode: .arcade,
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
        return Layout(id: .kite, displayName: String(localized: "Kite"), mode: .arcade, positions: positions)
    }()

    // MARK: - Arcade layouts, expansion
    //
    // Everything below stays inside the same budget as the four
    // originals: **at most 6 columns**, and few enough rows that the
    // board is still width-bound rather than height-bound. That budget
    // is not a style choice — `BoardMetricsTests` asserts every Arcade
    // layout renders tiles at least as large as the roomiest Classic
    // board on every reference device, and 7 columns already fails that
    // test on a large iPhone. Tile *count* is free; the grid footprint
    // is what has to stay small.

    /// 24 tiles — the shortest board in the game, four columns wide.
    static let pebble = Layout(
        id: .pebble, displayName: String(localized: "Pebble"), mode: .arcade,
        positions: stack([
            Layer(4, 4),
            Layer(3, 2, x: 1, y: 2),
            Layer(2, 1, x: 2, y: 2)
        ])
    )

    /// 28 tiles — wide and flat, with a single off-centre cap.
    static let domino = Layout(
        id: .domino, displayName: String(localized: "Domino"), mode: .arcade,
        positions: stack([
            Layer(6, 4),
            Layer(2, 2, x: 4, y: 2)
        ])
    )

    /// 30 tiles — a gate: solid lintel over two uprights.
    static let torii = Layout(
        id: .torii, displayName: String(localized: "Torii"), mode: .arcade,
        positions: mask(["######",
                         "######",
                         "##..##",
                         "##..##",
                         "##..##"], z: 0)
            + mask(["####"], z: 1, xOff: 1)
            + mask(["##"], z: 2, xOff: 2)
    )

    /// 34 tiles — a broad shoulder tapering to a point.
    ///
    /// An earlier version started with two detached top columns
    /// (`##..##`) meaning to suggest a V. Rendered, it read as a muddled
    /// T rather than a chevron: the eye joined the wide middle band, not
    /// the gap. A solid taper reads as the arrowhead it's named for.
    static let chevron = Layout(
        id: .chevron, displayName: String(localized: "Chevron"), mode: .arcade,
        positions: mask(["######",
                         "######",
                         ".####.",
                         ".####.",
                         "..##..",
                         "..##.."], z: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 2)
            + mask(["##"], z: 2, xOff: 2, yOff: 0)
    )

    /// 34 tiles — tall and narrow, rungs climbing a four-wide frame.
    ///
    /// The second layer sits on the ladder's *solid* rows, not on the
    /// open ones between them. Stacking it over the gaps left tiles
    /// hovering with nothing beneath — caught by
    /// `ArcadeLayoutTests.test_noTileFloatsAboveAGap`.
    static let ladder = Layout(
        id: .ladder, displayName: String(localized: "Ladder"), mode: .arcade,
        positions: mask(["####",
                         "#..#",
                         "####",
                         "#..#",
                         "####",
                         "#..#",
                         "####"], z: 0)
            + mask(["##"], z: 1, xOff: 1, yOff: 0)
            + mask(["##"], z: 1, xOff: 1, yOff: 4)
            + mask(["##"], z: 1, xOff: 1, yOff: 8)
            + mask(["##"], z: 1, xOff: 1, yOff: 12)
    )

    /// 40 tiles — an archway with an open doorway beneath it.
    static let arch = Layout(
        id: .arch, displayName: String(localized: "Arch"), mode: .arcade,
        positions: mask([".####.",
                         "######",
                         "##..##",
                         "##..##",
                         "##..##",
                         "##..##"], z: 0)
            + mask(["####",
                    "####"], z: 1, xOff: 1)
            + mask(["##"], z: 2, xOff: 2)
    )

    /// 40 tiles — a thick hollow square with a small courtyard.
    ///
    /// The band is two rows deep at top and bottom so the upper layer
    /// has something to rest on. A one-tile-thick ring can't be stacked
    /// at all: everything above the opening would be floating.
    static let ring = Layout(
        id: .ring, displayName: String(localized: "Ring"), mode: .arcade,
        positions: mask(["######",
                         "######",
                         "##..##",
                         "##..##",
                         "######",
                         "######"], z: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 8)
    )

    /// 46 tiles — a plus sign with a stacked centre.
    static let plus = Layout(
        id: .plus, displayName: String(localized: "Plus"), mode: .arcade,
        positions: mask(["..##..",
                         "..##..",
                         "######",
                         "######",
                         "..##..",
                         "..##.."], z: 0)
            + mask(["####",
                    "####"], z: 1, xOff: 1, yOff: 4)
            + mask(["####",
                    "####"], z: 2, xOff: 1, yOff: 4)
            + mask(["##"], z: 3, xOff: 2, yOff: 6)
    )

    /// 46 tiles — a waist-pinched hourglass, widest at top and bottom.
    ///
    /// Both stacked layers go on the solid bands at the ends. The
    /// obvious idea — capping the narrow waist — puts a tile over a
    /// two-wide pinch with nothing under it.
    static let hourglass = Layout(
        id: .hourglass, displayName: String(localized: "Hourglass"), mode: .arcade,
        positions: mask(["######",
                         "######",
                         ".####.",
                         "..##..",
                         ".####.",
                         "######",
                         "######"], z: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 0)
            + mask(["####"], z: 1, xOff: 1, yOff: 10)
            + mask(["##"], z: 2, xOff: 2, yOff: 0)
            + mask(["##"], z: 2, xOff: 2, yOff: 10)
    )

    /// 56 tiles — a staircase climbing left to right.
    static let steps = Layout(
        id: .steps, displayName: String(localized: "Steps"), mode: .arcade,
        positions: mask(["######",
                         "######",
                         "######",
                         "######",
                         "######",
                         "######"], z: 0)
            + mask(["..####",
                    "..####",
                    "..####"], z: 1, yOff: 4)
            + mask(["....##",
                    "....##"], z: 2, yOff: 6)
    )

    /// 64 tiles — a broad base under a two-tier crown.
    static let crown = Layout(
        id: .crown, displayName: String(localized: "Crown"), mode: .arcade,
        positions: stack([
            Layer(6, 6),
            Layer(5, 4, x: 1, y: 2),
            Layer(4, 2, x: 2, y: 4)
        ])
    )

    /// 84 tiles — the deepest Arcade board, and still six columns wide.
    /// Roughly half of Classic's tile count at more than twice the tile
    /// size: this is the board for a player who wants a long game
    /// without the 144-tile squint.
    static let mosaic = Layout(
        id: .mosaic, displayName: String(localized: "Mosaic"), mode: .arcade,
        positions: stack([
            Layer(6, 8),
            Layer(5, 4, x: 1, y: 4),
            Layer(4, 4, x: 2, y: 4)
        ])
    )

    // MARK: - Catalog

    /// Classic (144-tile) layouts, excluding the `.random` selector.
    static let classicLayouts: [Layout] = [
        garden, pyramid, turtle, cross, diamond, tower, bricks
    ]

    /// Arcade (reduced-count) layouts, excluding `.arcadeRandom`.
    /// Ordered smallest-first so the picker reads as a difficulty ramp.
    static let arcadeLayouts: [Layout] = [
        pebble,    //  24
        domino,    //  28
        ladder,    //  30
        torii,     //  30
        chevron,   //  34
        arch,      //  36
        plus,      //  38
        ring,      //  40
        hourglass, //  46
        bridge,    //  48
        kite,      //  52
        steps,     //  52
        lantern,   //  60
        crown,     //  64
        blossom,   //  72
        mosaic     //  84
    ]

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
        case .pebble:    return pebble
        case .domino:    return domino
        case .torii:     return torii
        case .chevron:   return chevron
        case .ladder:    return ladder
        case .arch:      return arch
        case .ring:      return ring
        case .plus:      return plus
        case .hourglass: return hourglass
        case .steps:     return steps
        case .crown:     return crown
        case .mosaic:    return mosaic
        default:
            // A pack layout (ids come from the shipped pack JSON).
            return PackCatalog.shared.layout(for: id) ?? garden
        }
    }

    /// Which mode an ID belongs to.
    static func mode(for id: Layout.ID) -> GameMode {
        switch id {
        case .random, .garden, .pyramid, .turtle, .cross, .diamond, .tower, .bricks:
            return .classic
        case .arcadeRandom, .blossom, .lantern, .bridge, .kite,
             .pebble, .domino, .torii, .chevron, .ladder, .arch,
             .ring, .plus, .hourglass, .steps, .crown, .mosaic:
            return .arcade
        default:
            return PackCatalog.shared.layoutDef(id: id.rawValue)?.mode ?? .classic
        }
    }

    /// All layouts as they appear in the Classic settings picker.
    /// Random comes first so it's the prominent option.
    static let pickerOrder: [Layout.ID] = GameMode.classic.pickerOrder

    /// Display name for an ID without resolving (so `.random` reads as
    /// "Random" instead of whichever concrete layout was picked).
    static func displayName(for id: Layout.ID) -> String {
        switch id {
        case .random, .arcadeRandom: return String(localized: "Random")
        default: return layout(for: id).displayName
        }
    }

    /// Tile count for an ID. Random reports its mode's range rather than
    /// resolving, since resolving would pick a board at random.
    static func tileCountDescription(for id: Layout.ID, access: GameAccess = .full) -> String {
        switch id {
        case .random, .arcadeRandom:
            let counts = access.randomPool(mode(for: id)).map(\.tileCount)
            let low = counts.min() ?? 0
            let high = counts.max() ?? 0
            return low == high
                ? String(localized: "\(low) tiles")
                : String(localized: "\(low)–\(high) tiles")
        default:
            return String(localized: "\(layout(for: id).tileCount) tiles")
        }
    }
}
