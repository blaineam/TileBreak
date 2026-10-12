import XCTest
@testable import Tilebreak

/// Which canvases get the two-column layout. The sizes are real ones, so a
/// future tweak to the thresholds has to answer for the devices it moves.
final class PlayLayoutTests: XCTestCase {
    func test_wideLandscapeCanvasesSplitIntoTwoColumns() {
        let sizes: [(String, CGSize)] = [
            ("iPhone Duo inner, unfolded", CGSize(width: 951, height: 669)),
            ("iPad Pro 13 landscape", CGSize(width: 1376, height: 1032)),
            ("iPhone 17 Pro Max landscape", CGSize(width: 956, height: 440)),
            ("Mac window, wide", CGSize(width: 1100, height: 700)),
        ]
        for (name, size) in sizes {
            XCTAssertTrue(PlayLayout.isWide(size), "\(name) should be two columns")
        }
    }

    func test_tallOrSquarishCanvasesStayStacked() {
        let sizes: [(String, CGSize)] = [
            ("iPhone Duo cover", CGSize(width: 466, height: 678)),
            ("iPhone 17 Pro Max portrait", CGSize(width: 440, height: 956)),
            ("iPad Pro 13 portrait", CGSize(width: 1032, height: 1376)),
            ("near-square Mac window", CGSize(width: 800, height: 700)),
            ("phone landscape with a sliver of height", CGSize(width: 800, height: 360)),
            ("narrow window", CGSize(width: 560, height: 400)),
        ]
        for (name, size) in sizes {
            XCTAssertFalse(PlayLayout.isWide(size), "\(name) should stay stacked")
        }
    }

    func test_wideReservesGiveTheBoardMoreHeightThanStacked() throws {
        let size = CGSize(width: 951, height: 669)
        let layout = try XCTUnwrap(LayoutCatalog.classicLayouts.first)
        let stacked = BoardMetrics(layout: layout, size: size, isPad: false)
        let wide = BoardMetrics(
            layout: layout, size: size, isPad: false,
            reserves: .init(top: 12, leading: 200, bottom: 12, trailing: 140)
        )
        XCTAssertGreaterThan(wide.tileSize.height, stacked.tileSize.height)
        // The board stays inside the area between the columns.
        let cols = CGFloat(layout.bounds.xRange.upperBound - layout.bounds.xRange.lowerBound) / 2
        let left = wide.origin.x + CGFloat(layout.bounds.xRange.lowerBound) / 2 * wide.tileSize.width
        XCTAssertGreaterThanOrEqual(left, 200 - 0.5)
        XCTAssertLessThanOrEqual(left + cols * wide.tileSize.width, size.width - 140 + 0.5)
    }
}
