import XCTest
@testable import Tilebreak

/// Guards the one promise Arcade mode makes.
///
/// Arcade exists for exactly one reason: bigger tiles. Not fewer tiles —
/// *bigger* ones. Tile count and tile size are only loosely related,
/// because what actually sets the rendered size is the layout's **grid
/// footprint** against the screen, and a low-count layout spread wide
/// renders smaller tiles than a high-count layout stacked narrow.
///
/// That is not theoretical. The first `kite` was a diamond of radius 4.
/// A diamond of radius r spans 2r+1 columns, so it came out 9 columns
/// wide — wider than every Classic layout, and therefore rendering
/// *smaller* tiles than Classic despite holding 52 tiles instead of 144.
/// Nothing in the tile count hinted at it. Only measuring the render
/// does.
///
/// So: every Arcade layout must render tiles at least as large as the
/// **roomiest** Classic layout, on every device we care about. The
/// roomiest rather than the average, because clearing a low bar set by
/// Classic's cramped boards (Turtle is 8×16) would let an Arcade layout
/// ship that is no better than the Classic board a player already had.
final class BoardMetricsTests: XCTestCase {

    /// The largest tile any Classic layout renders on this device — the
    /// bar every Arcade layout has to clear.
    private func classicBar(on device: BoardMetrics.ReferenceDevice) -> CGFloat {
        LayoutCatalog.classicLayouts
            .map { BoardMetrics.metrics(for: $0, on: device).tileArea }
            .max() ?? 0
    }

    func test_everyArcadeLayoutRendersTilesAtLeastAsLargeAsClassic() {
        for device in BoardMetrics.ReferenceDevice.all {
            let bar = classicBar(on: device)
            XCTAssertGreaterThan(bar, 0)
            for layout in LayoutCatalog.arcadeLayouts {
                let metrics = BoardMetrics.metrics(for: layout, on: device)
                XCTAssertGreaterThanOrEqual(
                    metrics.tileArea, bar,
                    """
                    Arcade layout "\(layout.displayName)" renders SMALLER tiles \
                    than the roomiest Classic layout on \(device.name) \
                    (\(Int(metrics.tileSize.width))×\(Int(metrics.tileSize.height))pt). \
                    Arcade exists to make tiles bigger; a layout that doesn't \
                    has no reason to ship. Check the grid footprint — \
                    \(layout.gridDescription) — not the tile count.
                    """
                )
            }
        }
    }

    /// The column budget, stated directly. Six is not arbitrary: a
    /// 7-column Arcade layout already renders smaller tiles than
    /// Classic's `bricks` on a large iPhone, so it would fail the test
    /// above — this one just fails it with a diagnosis instead of a
    /// measurement.
    func test_noArcadeLayoutExceedsTheColumnBudget() {
        for layout in LayoutCatalog.arcadeLayouts {
            let bounds = layout.bounds
            let cols = (bounds.xRange.upperBound - bounds.xRange.lowerBound) / 2
            XCTAssertLessThanOrEqual(
                cols, 6,
                "\(layout.displayName) is \(cols) columns wide; Arcade's budget is 6. "
                + "Wider boards render smaller tiles than Classic."
            )
        }
    }

    /// Sanity check in the other direction: Classic's own layouts are
    /// *not* expected to clear the bar, so a bug that made every layout
    /// trivially pass (e.g. tileArea always returning a constant) would
    /// be caught here.
    func test_theBarIsActuallyDiscriminating() {
        for device in BoardMetrics.ReferenceDevice.all {
            let bar = classicBar(on: device)
            let turtle = BoardMetrics.metrics(for: LayoutCatalog.turtle, on: device)
            XCTAssertLessThan(turtle.tileArea, bar,
                              "Turtle is Classic's most cramped board; if it clears "
                              + "the bar the measurement isn't measuring anything.")
        }
    }

    /// Arcade should be a *substantial* upgrade on the small phone,
    /// which is where cramped tiles actually hurt. The smallest Arcade
    /// layout should still be comfortably larger than Classic's best.
    func test_arcadeIsAMeaningfulUpgradeOnASmallPhone() {
        let device = BoardMetrics.ReferenceDevice.smallPhone
        let bar = classicBar(on: device)
        let smallest = LayoutCatalog.arcadeLayouts
            .map { BoardMetrics.metrics(for: $0, on: device).tileArea }
            .min() ?? 0
        XCTAssertGreaterThanOrEqual(smallest / bar, 1.05,
                                    "the tightest Arcade layout is barely larger than Classic")
        // And the roomiest should be dramatically bigger.
        let largest = LayoutCatalog.arcadeLayouts
            .map { BoardMetrics.metrics(for: $0, on: device).tileArea }
            .max() ?? 0
        XCTAssertGreaterThanOrEqual(largest / bar, 3.0)
    }

    /// The board must fit on screen, not merely be large. A layout whose
    /// tiles are enormous because it overflows the viewport is worse
    /// than a small one.
    func test_everyLayoutFitsWithinItsDevice() {
        for device in BoardMetrics.ReferenceDevice.all {
            for layout in LayoutCatalog.allLayouts {
                let metrics = BoardMetrics.metrics(for: layout, on: device)
                let bounds = layout.bounds
                let cols = CGFloat(bounds.xRange.upperBound - bounds.xRange.lowerBound) / 2
                let rows = CGFloat(bounds.yRange.upperBound - bounds.yRange.lowerBound) / 2
                let width = cols * metrics.tileSize.width
                let height = rows * metrics.tileSize.height
                    + CGFloat(bounds.zMax) * metrics.stackLift
                XCTAssertLessThanOrEqual(
                    width, device.size.width + 0.5,
                    "\(layout.displayName) overflows \(device.name) horizontally"
                )
                XCTAssertLessThanOrEqual(
                    height, device.size.height + 0.5,
                    "\(layout.displayName) overflows \(device.name) vertically"
                )
                XCTAssertGreaterThan(metrics.tileSize.width, 0)
            }
        }
    }

    /// An iPadOS window is resizable, and a scene caught mid-transition
    /// can report almost any size. The HUD reserves are fixed numbers,
    /// so an unclamped short window subtracted more height than it had
    /// and produced a zero-or-negative tile: nothing rendered, nothing
    /// was tappable, and the board read as frozen.
    func test_shortAndDegenerateWindowsStillProduceUsableTiles() {
        let sizes: [CGSize] = [
            CGSize(width: 1032, height: 1376),  // iPad Pro portrait
            CGSize(width: 1376, height: 1032),  // iPad Pro landscape
            CGSize(width: 640, height: 320),    // squat Stage Manager window
            CGSize(width: 320, height: 240),    // Slide Over-ish
            CGSize(width: 120, height: 120),    // mid-transition
            CGSize(width: 1, height: 1)         // degenerate
        ]
        for layout in LayoutCatalog.allLayouts {
            for size in sizes {
                let metrics = BoardMetrics(layout: layout, size: size, isPad: true)
                XCTAssertGreaterThan(
                    metrics.tileSize.width, 0,
                    "\(layout.displayName) at \(size) produced a non-positive tile"
                )
                XCTAssertGreaterThan(metrics.tileSize.height, 0)
                XCTAssertTrue(metrics.origin.x.isFinite && metrics.origin.y.isFinite)
            }
        }
    }
}
