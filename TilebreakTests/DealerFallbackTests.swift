import XCTest
@testable import Tilebreak

/// The dealer must always deal exactly as many tiles as the layout holds. It used to give up after 8 tries and then
/// put 144 tiles on a smaller pack board, which trapped (about once in 500 games on Pagoda and Drawbridge).
final class DealerFallbackTests: XCTestCase {
    func testEveryLayoutDealsExactlyItsOwnTiles() {
        let pack = PackCatalog.shared.packs.flatMap(\.layouts).map { LayoutCatalog.layout(for: .pack($0.id)) }
        XCTAssertFalse(pack.isEmpty, "the shipped packs load")
        for layout in LayoutCatalog.allLayouts + pack {
            for rules in [MatchRules.allCases.first!, MatchRules.allCases.last!] {
                XCTAssertEqual(SolvableGenerator.unorderedBoard(layout: layout, rules: rules).tiles.count, layout.positions.count, layout.id.rawValue)
            }
        }
    }
}
