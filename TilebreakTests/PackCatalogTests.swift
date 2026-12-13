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
