import XCTest
@testable import Tilebreak

final class MatchRulesTests: XCTestCase {
    func test_identical_match_in_both_variants() {
        let a = Tile(id: 0, suit: .bamboo, rank: 5)
        let b = Tile(id: 1, suit: .bamboo, rank: 5)
        XCTAssertTrue(MatchRules.american.matches(a, b))
        XCTAssertTrue(MatchRules.strict.matches(a, b))
    }

    func test_different_ranks_never_match() {
        let a = Tile(id: 0, suit: .bamboo, rank: 5)
        let b = Tile(id: 1, suit: .bamboo, rank: 6)
        XCTAssertFalse(MatchRules.american.matches(a, b))
        XCTAssertFalse(MatchRules.strict.matches(a, b))
    }

    func test_flowers_match_each_other_in_american_only() {
        let plum = Tile(id: 0, suit: .flowers, rank: 1)
        let orchid = Tile(id: 1, suit: .flowers, rank: 2)
        XCTAssertTrue(MatchRules.american.matches(plum, orchid))
        XCTAssertFalse(MatchRules.strict.matches(plum, orchid))
    }

    func test_seasons_match_each_other_in_american_only() {
        let spring = Tile(id: 0, suit: .seasons, rank: 1)
        let winter = Tile(id: 1, suit: .seasons, rank: 4)
        XCTAssertTrue(MatchRules.american.matches(spring, winter))
        XCTAssertFalse(MatchRules.strict.matches(spring, winter))
    }

    func test_flower_does_not_match_season() {
        let f = Tile(id: 0, suit: .flowers, rank: 1)
        let s = Tile(id: 1, suit: .seasons, rank: 1)
        XCTAssertFalse(MatchRules.american.matches(f, s))
        XCTAssertFalse(MatchRules.strict.matches(f, s))
    }

    func test_same_tile_id_does_not_match_itself() {
        let a = Tile(id: 7, suit: .bamboo, rank: 5)
        XCTAssertFalse(MatchRules.american.matches(a, a))
    }
}
