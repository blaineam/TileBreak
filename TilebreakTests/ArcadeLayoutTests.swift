import XCTest
@testable import Tilebreak

/// Structural checks every layout has to satisfy before it can ship.
///
/// Adding a layout is deliberately cheap — a handful of numbers or a few
/// lines of ASCII art — and cheap additions are exactly the ones nobody
/// re-derives by hand. These are the properties that make a layout
/// playable at all, so a new board fails here rather than in a player's
/// hands.
final class ArcadeLayoutTests: XCTestCase {

    // MARK: - Catalog wiring

    func test_everyLayoutIDResolvesToItself() {
        for id in Layout.ID.allCases where id != .random && id != .arcadeRandom {
            XCTAssertEqual(LayoutCatalog.layout(for: id).id, id,
                           "\(id) resolves to a different layout — a copy-paste slip "
                           + "in LayoutCatalog.layout(for:)")
        }
    }

    /// `layout(for:)` and `mode(for:)` are separate exhaustive switches,
    /// so they can disagree. A layout that claims Classic in one and
    /// Arcade in the other would show up in the wrong picker.
    func test_modeSwitchAgreesWithEachLayoutsOwnMode() {
        for id in Layout.ID.allCases where id != .random && id != .arcadeRandom {
            XCTAssertEqual(LayoutCatalog.mode(for: id), LayoutCatalog.layout(for: id).mode,
                           "\(id) disagrees about which mode it belongs to")
        }
    }

    func test_everyConcreteIDAppearsInExactlyOneCatalogList() {
        let concrete = Layout.ID.allCases.filter { $0 != .random && $0 != .arcadeRandom }
        let classic = Set(LayoutCatalog.classicLayouts.map(\.id))
        let arcade = Set(LayoutCatalog.arcadeLayouts.map(\.id))
        XCTAssertTrue(classic.isDisjoint(with: arcade))
        XCTAssertEqual(classic.union(arcade), Set(concrete),
                       "a layout exists as an ID but isn't in either catalog list "
                       + "(so it can never be picked), or vice versa")
    }

    func test_displayNamesAreUniqueAndNonEmpty() {
        let names = LayoutCatalog.allLayouts.map(\.displayName)
        XCTAssertEqual(Set(names).count, names.count, "two layouts share a display name")
        XCTAssertFalse(names.contains { $0.isEmpty })
    }

    // MARK: - The catalog is actually large

    func test_arcadeOffersASubstantialCatalogAcrossASpreadOfSizes() {
        XCTAssertGreaterThanOrEqual(LayoutCatalog.arcadeLayouts.count, 12)
        let counts = LayoutCatalog.arcadeLayouts.map(\.tileCount)
        XCTAssertLessThanOrEqual(counts.min() ?? 0, 30, "no genuinely short board")
        XCTAssertGreaterThanOrEqual(counts.max() ?? 0, 72, "no genuinely long board")
        // Every Arcade board must still be meaningfully smaller than Classic.
        XCTAssertTrue(counts.allSatisfy { $0 < 144 })
    }

    // MARK: - Per-layout structure

    func test_everyLayoutHasAnEvenTileCount() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertTrue(layout.tileCount.isMultiple(of: 2),
                          "\(layout.displayName) has \(layout.tileCount) tiles — "
                          + "an odd tile can never be matched")
        }
    }

    func test_noLayoutStacksTwoTilesInTheSameCell() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertEqual(Set(layout.positions).count, layout.positions.count,
                           "\(layout.displayName) declares the same position twice; "
                           + "one tile would be invisible under the other")
        }
    }

    func test_noLayoutExceedsTheTilePool() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertLessThanOrEqual(layout.tileCount, Layout.maxTileCount,
                                     "\(layout.displayName) needs more tiles than the pool holds")
        }
    }

    /// Every tile must rest on something at the layer below, or it
    /// floats visually and the stack reads as broken.
    func test_noTileFloatsAboveAGap() {
        for layout in LayoutCatalog.allLayouts {
            let occupied = Set(layout.positions)
            for p in layout.positions where p.z > 0 {
                let supported = (-1...1).contains { dx in
                    (-1...1).contains { dy in
                        occupied.contains(Position(x: p.x + dx, y: p.y + dy, z: p.z - 1))
                    }
                }
                XCTAssertTrue(supported,
                              "\(layout.displayName) has a tile at "
                              + "(\(p.x), \(p.y), z\(p.z)) with nothing beneath it")
            }
        }
    }

    // MARK: - Solvability

    /// A layout is only playable if its positions can be fully
    /// unstacked two at a time. This is a property of the *shape*, and
    /// independent of which tiles get dealt onto it — which is why a
    /// silhouette with an enclosed pocket can be perfectly reasonable
    /// looking and completely unplayable.
    func test_everyLayoutCanBeFullyUnstacked() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertTrue(canFullyUnstack(layout),
                          "\(layout.displayName) cannot be cleared: at some point "
                          + "fewer than two tiles are free. Check for enclosed pockets.")
        }
    }

    /// End-to-end: the real generator must produce a full, solvable deal
    /// for every layout under both rule sets. `strict` matters
    /// separately because it uses a different tile pool.
    func test_generatorDealsEveryLayoutUnderBothRuleSets() {
        for layout in LayoutCatalog.allLayouts {
            for rules in MatchRules.allCases {
                let board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
                XCTAssertEqual(board.tiles.count, layout.tileCount,
                               "\(layout.displayName) [\(rules.rawValue)] dealt "
                               + "\(board.tiles.count) of \(layout.tileCount) tiles")
                XCTAssertFalse(Solver.isDeadlocked(board, rules: rules),
                               "\(layout.displayName) [\(rules.rawValue)] was dealt "
                               + "with no opening move")
            }
        }
    }

    // MARK: - Helper

    /// Mirrors `SolvableGenerator`'s removal-order search, which is
    /// private. Retries because the walk picks pairs at random and an
    /// unlucky order can strand tiles on a layout that is otherwise
    /// fine — the generator retries for the same reason.
    private func canFullyUnstack(_ layout: Layout, attempts: Int = 40) -> Bool {
        for _ in 0..<attempts {
            var occupied = Set(layout.positions)
            var stuck = false
            while occupied.count >= 2 && !stuck {
                let free = occupied.filter { isFree($0, in: occupied) }
                guard free.count >= 2 else { stuck = true; break }
                var shuffled = Array(free)
                shuffled.shuffle()
                occupied.remove(shuffled[0])
                occupied.remove(shuffled[1])
            }
            if !stuck && occupied.isEmpty { return true }
        }
        return false
    }

    private func isFree(_ p: Position, in occupied: Set<Position>) -> Bool {
        for dx in -1...1 {
            for dy in -1...1 where occupied.contains(Position(x: p.x + dx, y: p.y + dy, z: p.z + 1)) {
                return false
            }
        }
        let left = (-1...1).contains { occupied.contains(Position(x: p.x - 2, y: p.y + $0, z: p.z)) }
        let right = (-1...1).contains { occupied.contains(Position(x: p.x + 2, y: p.y + $0, z: p.z)) }
        return !left || !right
    }
}
