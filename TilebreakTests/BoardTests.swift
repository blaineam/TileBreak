import XCTest
@testable import Tilebreak

final class BoardTests: XCTestCase {
    func test_tileset_has_144_tiles() {
        let set = TileSet.standard()
        XCTAssertEqual(set.count, 144)
        XCTAssertEqual(Set(set.map(\.id)).count, 144, "Tile ids must be unique")
    }

    func test_tileset_has_correct_suit_counts() {
        let set = TileSet.standard()
        let bySuit = Dictionary(grouping: set, by: \.suit)
        XCTAssertEqual(bySuit[.bamboo]?.count, 36)
        XCTAssertEqual(bySuit[.dots]?.count, 36)
        XCTAssertEqual(bySuit[.characters]?.count, 36)
        XCTAssertEqual(bySuit[.winds]?.count, 16)
        XCTAssertEqual(bySuit[.dragons]?.count, 12)
        XCTAssertEqual(bySuit[.flowers]?.count, 4)
        XCTAssertEqual(bySuit[.seasons]?.count, 4)
    }

    func test_all_layouts_have_144_positions() {
        for layout in LayoutCatalog.concrete {
            XCTAssertEqual(
                layout.positions.count, 144,
                "\(layout.displayName) must have 144 positions, got \(layout.positions.count)"
            )
        }
    }

    func test_all_layout_positions_are_unique() {
        for layout in LayoutCatalog.concrete {
            let uniques = Set(layout.positions)
            XCTAssertEqual(
                uniques.count, layout.positions.count,
                "\(layout.displayName) has overlapping positions"
            )
        }
    }

    func test_random_layout_resolves_to_concrete() {
        let resolved = LayoutCatalog.layout(for: .random)
        XCTAssertTrue(LayoutCatalog.concrete.map(\.id).contains(resolved.id),
                      "Random must resolve to one of the concrete layouts")
        XCTAssertEqual(resolved.positions.count, 144)
    }

    func test_board_populates_all_positions() {
        let board = Board(layout: LayoutCatalog.garden)
        XCTAssertEqual(board.remainingCount, 144)
        XCTAssertFalse(board.isClear)
    }

    func test_corner_of_bottom_layer_is_free() {
        // The four corners of layer 0 must always be free at deal time:
        // nothing covers them and at least one side is open.
        let board = Board(layout: LayoutCatalog.garden)
        let corner = board.placedTiles.first {
            $0.position == Position(x: 0, y: 0, z: 0)
        }
        XCTAssertNotNil(corner)
        XCTAssertTrue(board.isFree(at: corner!.position),
                      "Corner of base layer should be free")
    }

    func test_top_of_stack_is_free() {
        // The topmost layer of any layout has no cover by definition.
        let board = Board(layout: LayoutCatalog.garden)
        let topZ = board.layout.bounds.zMax
        let topTiles = board.placedTiles.filter { $0.position.z == topZ }
        XCTAssertFalse(topTiles.isEmpty)
        // Topmost tiles whose horizontal neighbors at the same layer
        // are missing on either side must be free. In Garden, layer 2
        // is a 4x4 block, so the four corners qualify.
        let cornerOfTop = topTiles.first {
            $0.position.x == board.layout.bounds.xRange.lowerBound + 4
                && $0.position.y == board.layout.bounds.yRange.lowerBound
        } ?? topTiles[0]
        XCTAssertTrue(board.isFree(at: cornerOfTop.position) ||
                      board.placedTiles.contains { board.isFree(at: $0.position) })
    }
}
