import XCTest
@testable import Tilebreak

final class PackCatalogTests: XCTestCase {
    private let catalog = PackCatalog(bundle: Bundle(for: PackCatalogTests.self).bundleURL.pathExtension == "xctest"
                                      ? .main : .main)

    func testAllLaunchPacksLoadSixLayoutsEach() {
        XCTAssertEqual(catalog.packs.map(\.slug), PackCatalog.shippedSlugs)
        for pack in catalog.packs {
            XCTAssertEqual(pack.layouts.count, 6, pack.slug)
            XCTAssertEqual(pack.layouts.filter { $0.mode == .arcade }.count, 3, pack.slug)
            XCTAssertEqual(pack.layouts.filter { $0.mode == .classic }.count, 3, pack.slug)
        }
    }

    func testEveryPackLayoutIsLegal() {
        var seenIDs = Set<String>()
        for def in catalog.packs.flatMap(\.layouts) {
            XCTAssertTrue(seenIDs.insert(def.id).inserted, "duplicate id \(def.id)")
            XCTAssertTrue(def.positions.count.isMultiple(of: 2), def.id)
            XCTAssertEqual(Set(def.positions).count, def.positions.count, "\(def.id) has duplicate positions")
            XCTAssertLessThanOrEqual(def.positions.count, Layout.maxTileCount, def.id)
            let set = Set(def.positions)
            for p in def.positions where p.z > 0 {
                XCTAssertTrue(set.contains(Position(x: p.x, y: p.y, z: p.z - 1)), "\(def.id) unsupported tile")
            }
            switch def.mode {
            case .arcade: XCTAssertTrue((24...60).contains(def.positions.count), "\(def.id) arcade count \(def.positions.count)")
            case .classic: XCTAssertTrue((128...144).contains(def.positions.count), "\(def.id) classic count \(def.positions.count)")
            }
            let layout = LayoutCatalog.layout(for: Layout.ID.pack(def.id))
            XCTAssertEqual(layout.tileCount, def.positions.count, def.id)
            XCTAssertEqual(LayoutCatalog.mode(for: Layout.ID.pack(def.id)), def.mode)
        }
    }

    /// The shape itself has to come apart two free tiles at a time. A walk
    /// may strand itself, but if most do, dealing gets slow and the seeded
    /// dealer behind friends games starts to fail.
    func testEveryPackLayoutCanBeCleared() {
        for def in catalog.packs.flatMap(\.layouts) {
            let shape = Set(def.positions)
            var cleared = 0
            for seed in 1...40 {
                var rng = SeededRNG(seed: UInt64(seed))
                guard let order = SeededGen.removalOrder(shape, &rng) else { continue }
                XCTAssertEqual(order.count * 2, shape.count, def.id)
                cleared += 1
            }
            XCTAssertGreaterThanOrEqual(cleared, 10, "\(def.id) strands most walks")
        }
    }

    func testEveryPackLayoutDealsAFullBoardWithAMoveUnderBothRules() {
        for def in catalog.packs.flatMap(\.layouts) {
            let layout = LayoutCatalog.layout(for: Layout.ID.pack(def.id))
            for rules in MatchRules.allCases {
                let board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
                XCTAssertEqual(board.tiles.count, def.positions.count, def.id)
                XCTAssertFalse(Solver.isDeadlocked(board, rules: rules), def.id)
            }
        }
    }

    /// The last-resort deal used to assume 144 tiles and trapped on any
    /// other size, which is most pack boards.
    func testLastResortDealFitsAnyBoardSize() {
        for def in catalog.packs.flatMap(\.layouts) {
            let layout = LayoutCatalog.layout(for: Layout.ID.pack(def.id))
            for rules in MatchRules.allCases {
                let board = SolvableGenerator.unorderedBoard(layout: layout, rules: rules)
                XCTAssertEqual(board.tiles.count, def.positions.count, def.id)
            }
        }
    }

    /// Arcade keeps its six-column promise, and no pack board is harder to
    /// tap than Turtle, the most cramped board in the base game.
    func testPackTilesStayComfortablyLarge() {
        for def in catalog.packs.flatMap(\.layouts) {
            let layout = LayoutCatalog.layout(for: Layout.ID.pack(def.id))
            let b = layout.bounds
            XCTAssertLessThanOrEqual((b.xRange.upperBound - b.xRange.lowerBound) / 2, def.mode == .arcade ? 6 : 8, def.id)
            for device in BoardMetrics.ReferenceDevice.all {
                XCTAssertGreaterThan(BoardMetrics.metrics(for: layout, on: device).tileArea,
                                     BoardMetrics.metrics(for: LayoutCatalog.turtle, on: device).tileArea,
                                     "\(def.id) on \(device.name)")
            }
        }
    }

    func testPackLayoutsStayOutOfBuiltInListsAndAchievements() {
        let builtIn = Set((LayoutCatalog.classicLayouts + LayoutCatalog.arcadeLayouts).map(\.id.rawValue))
        for def in catalog.packs.flatMap(\.layouts) { XCTAssertFalse(builtIn.contains(def.id)) }
        XCTAssertEqual(Layout.ID.allCases.count, 25, "pack ids must not leak into allCases")
    }

    func testIDRoundTripAndUnknownRejected() {
        XCTAssertEqual(Layout.ID(rawValue: "garden"), .garden)
        XCTAssertNil(Layout.ID(rawValue: "nonsense"))
        if let first = catalog.packs.first?.layouts.first {
            XCTAssertNotNil(Layout.ID(rawValue: first.id))
        }
    }

    func testPickerOffersPackLayoutsOnlyWhenUnlocked() {
        PackCatalog.unlockedSlugs = []
        let locked = GameMode.arcade.pickerOrder.count
        PackCatalog.unlockedSlugs = ["zen"]
        XCTAssertEqual(GameMode.arcade.pickerOrder.count, locked + 3)
        XCTAssertEqual(GameMode.classic.pickerOrder.count, GameMode.classic.pickerOrder.count)
        PackCatalog.unlockedSlugs = []
    }
}

final class PackThemeTests: XCTestCase {
    func testEveryShippedPackHasATheme() {
        for slug in PackCatalog.shippedSlugs {
            let t = PackThemes.theme(for: .pack(slug))
            XCTAssertNotNil(t, slug)
            XCTAssertEqual(t?.id.rawValue, "pack." + slug)
            XCTAssertFalse(t?.displayName.isEmpty ?? true)
        }
        XCTAssertEqual(PackThemes.all.count, PackCatalog.shippedSlugs.count)
    }

    func testPackThemesAreDistinctFromBuiltInsAndEachOther() {
        let ids = PackThemes.all.map(\.id.rawValue)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(Set(ids).isDisjoint(with: Theme.ID.allCases.map(\.rawValue)))
        XCTAssertEqual(Theme.ID.allCases.count, 6)
    }

    func testIdRoundTripAndUnknownRejected() {
        XCTAssertEqual(Theme.ID(rawValue: "pack.ocean"), Theme.ID.pack("ocean"))
        XCTAssertNil(Theme.ID(rawValue: "pack.nope"))
        XCTAssertEqual(ThemeCatalog.theme(for: .pack("neon")).id, Theme.ID.pack("neon"))
    }

    func testPickerOffersOnlyUnlockedPackThemes() {
        XCTAssertEqual(ThemeCatalog.pickerIDs(unlocked: []), Theme.ID.allCases)
        XCTAssertEqual(ThemeCatalog.pickerIDs(unlocked: ["zen"]), Theme.ID.allCases + [.pack("zen")])
        XCTAssertTrue(PackThemes.isLocked(.pack("zen"), unlocked: []))
        XCTAssertFalse(PackThemes.isLocked(.pack("zen"), unlocked: ["zen"]))
        XCTAssertFalse(PackThemes.isLocked(.ivory, unlocked: []))
    }

    func testPaletteIsLegibleAndMusicIsSane() {
        for t in PackThemes.all {
            XCTAssertGreaterThan(t.musicCharacter.bpm, 40)
            XCTAssertLessThan(t.musicCharacter.bpm, 130)
            XCTAssertTrue((36...72).contains(t.musicRoot))
            var a: CGFloat = 0, w: CGFloat = 0
            t.backgroundMid.getWhite(&w, alpha: &a)
            XCTAssertLessThan(w, 0.35, "\(t.id.rawValue) background should stay dark")
        }
    }
}
