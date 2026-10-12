import CoreGraphics

/// How big a tile renders, and where the board sits, for a given layout
/// on a given screen.
///
/// This is deliberately a plain value type with no UIKit and no
/// SpriteKit in it: ``BoardScene`` used to compute the same numbers
/// inline, which meant the single most important property of an Arcade
/// layout — *that its tiles are actually bigger than Classic's* — could
/// only be checked by looking at a running app.
///
/// That is not a hypothetical. The first draft of the `kite` layout was
/// a diamond of radius 4. A diamond of radius r spans 2r+1 columns, so
/// it came out **9 columns wide** — wider than every Classic layout, and
/// therefore rendering *smaller* tiles than Classic on the same phone,
/// which defeats the entire purpose of Arcade mode. Nothing about the
/// tile count (52, comfortably under Classic's 144) hinted at the
/// problem. Pulling the arithmetic out here let `BoardMetricsTests`
/// assert the invariant directly, and the layout was redesigned as a
/// chamfered 6×6 block before it ever shipped.
///
/// Keep this free of framework dependencies. The `isPad` flag is passed
/// in rather than read from `UIDevice` for exactly that reason.
struct BoardMetrics: Equatable, Sendable {
    /// Rendered size of a single tile's face.
    let tileSize: CGSize
    /// How far each stack layer lifts a tile above the one below.
    let stackLift: CGFloat
    /// Scene-space origin the layout's grid is drawn from.
    let origin: CGPoint

    /// Classic narrow Mahjong aspect everywhere — the same tile shape on
    /// iPhone and iPad, so a tile reads identically on both. On iPad
    /// portrait the 7-column layouts can't simultaneously fill width and
    /// fit height at this aspect, so the board is centred with side
    /// margins rather than skewing the tile just to fill pixels.
    static let aspect: CGFloat = 0.78

    /// Fraction of its own height each stack layer lifts a tile by.
    /// MUST match `TileNode`'s bevel-depth ratio: when lift exceeds the
    /// bevel, upper tiles visibly hover above the layer below; when they
    /// match, the side wall meets the layer below cleanly.
    static let liftRatio: CGFloat = 0.12

    /// Computes the metrics a layout renders at inside `size`.
    ///
    /// The reserves match the actual SwiftUI overlay heights in
    /// `GameView` — HUD bar and status bar at the top, controls bar and
    /// home indicator at the bottom. iPhone uses proportional reserves
    /// with a floor for shorter devices (mini, SE). iPad uses fixed
    /// values: the HUD doesn't grow with screen size, so scaling the
    /// reserves by height over-reserved ~190pt top and ~206pt bottom and
    /// left the board far too short to fill the width.
    /// Explicit space kept clear of the board on each edge, for the wide
    /// two-column layout where the HUD sits in a side column instead of
    /// bars above and below. When nil the stacked (phone / portrait)
    /// reserves below apply, unchanged.
    struct Reserves: Equatable, Sendable {
        var top: CGFloat
        var leading: CGFloat
        var bottom: CGFloat
        var trailing: CGFloat
    }

    init(layout: Layout, size: CGSize, isPad: Bool, reserves: Reserves? = nil) {
        let bounds = layout.bounds
        let cols = CGFloat(bounds.xRange.upperBound - bounds.xRange.lowerBound) / 2.0
        let rows = CGFloat(bounds.yRange.upperBound - bounds.yRange.lowerBound) / 2.0
        let zMax = CGFloat(bounds.zMax)

        let rawTop: CGFloat = reserves?.top ?? (isPad ? 100 : max(118, size.height * 0.135))
        let rawBottom: CGFloat = reserves?.bottom ?? (isPad ? 120 : max(128, size.height * 0.150))
        // A resizable iPadOS window can be shorter than the fixed HUD
        // reserves — and a scene caught mid-transition can report a size
        // near zero. Unclamped, the reserves then exceed the height and
        // the tile comes out zero or negative: nothing renders and
        // nothing is tappable, which reads as a frozen board. Squeeze
        // both reserves proportionally so the board always keeps at
        // least 45% of the height. Reference devices are far from this
        // bound, so their metrics are unchanged.
        let reserveScale = min(1, (size.height * 0.55) / max(1, rawTop + rawBottom))
        let topReserve = rawTop * reserveScale
        let bottomReserve = rawBottom * reserveScale
        let leftEdge: CGFloat = reserves?.leading ?? size.width * 0.010
        let rightEdge: CGFloat = reserves?.trailing ?? size.width * 0.010

        let availableW = max(1, size.width - leftEdge - rightEdge)
        let availableH = max(1, size.height - topReserve - bottomReserve)

        let effectiveRows = rows + zMax * Self.liftRatio

        // Strict fit on both axes — whichever axis runs out first sets
        // the tile size. (An older iPad-only 1.2× scale-up cap was a
        // workaround for tile nodes being built at the placeholder
        // scene size; `BoardScene.didChangeSize` rebuilds them now, so
        // this can fit cleanly.)
        let tileHByWidth  = (availableW / max(cols, 1)) / Self.aspect
        let tileHByHeight = availableH / max(effectiveRows, 1)
        let tileH = min(tileHByWidth, tileHByHeight)
        let tileW = tileH * Self.aspect

        self.tileSize = CGSize(width: tileW, height: tileH)
        self.stackLift = tileH * Self.liftRatio

        let totalW = cols * tileW
        let totalH = rows * tileH + zMax * stackLift
        let originX = leftEdge + (availableW - totalW) / 2
            - CGFloat(bounds.xRange.lowerBound) / 2.0 * tileW
        let centerY = bottomReserve + availableH / 2
        let originY = centerY - totalH / 2
            - CGFloat(bounds.yRange.lowerBound) / 2.0 * tileH
        self.origin = CGPoint(x: originX, y: originY)
    }

    /// Face area of one tile — the number that actually decides whether
    /// a board is comfortable to tap. Comparing areas rather than a
    /// single dimension keeps the check honest, since the aspect is
    /// fixed and both dimensions move together.
    var tileArea: CGFloat { tileSize.width * tileSize.height }
}

// MARK: - Reference devices

extension BoardMetrics {
    /// The screens layouts are validated against. A layout that renders
    /// acceptably on the smallest phone and the largest tablet renders
    /// acceptably in between; the small phone is the binding constraint
    /// for tile size, and the iPad is where an over-tall layout shows up.
    struct ReferenceDevice: Sendable {
        let name: String
        let size: CGSize
        let isPad: Bool

        /// iPhone SE (3rd gen) — the smallest screen the app supports,
        /// and the one that decides whether Arcade actually delivers
        /// bigger tiles where it matters most.
        static let smallPhone = ReferenceDevice(
            name: "iPhone SE", size: CGSize(width: 375, height: 667), isPad: false
        )
        /// iPhone 17 Pro Max — the largest phone.
        static let largePhone = ReferenceDevice(
            name: "iPhone 17 Pro Max", size: CGSize(width: 440, height: 956), isPad: false
        )
        /// iPad Pro 13", portrait.
        static let pad = ReferenceDevice(
            name: "iPad Pro 13\"", size: CGSize(width: 1032, height: 1376), isPad: true
        )

        static let all: [ReferenceDevice] = [smallPhone, largePhone, pad]
    }

    static func metrics(for layout: Layout, on device: ReferenceDevice) -> BoardMetrics {
        BoardMetrics(layout: layout, size: device.size, isPad: device.isPad)
    }
}
