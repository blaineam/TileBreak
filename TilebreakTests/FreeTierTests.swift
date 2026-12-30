import XCTest
@testable import Tilebreak

/// The free part of the game (owner decision 2026-12-30): what it is, that
/// "Random" and saved choices never go outside it, and that paying opens it all.
@MainActor
final class FreeTierTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private var unlockedBefore: Set<String> = []

    override func setUp() async throws {
        suite = "FreeTierTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        unlockedBefore = PackCatalog.unlockedSlugs
        PackCatalog.unlockedSlugs = []
    }

    override func tearDown() async throws {
        PackCatalog.unlockedSlugs = unlockedBefore
        defaults.removePersistentDomain(forName: suite)
    }

    private func settings(_ access: GameAccess) -> GameSettings {
        GameSettings(defaults: defaults, access: { access })
    }

    func testTheFreeList() {
        XCTAssertEqual(FreeTier.layouts, [.turtle, .garden, .blossom])
        XCTAssertEqual(FreeTier.themes, [.ivory, .jade])
        XCTAssertEqual(FreeTier.faceSets, [.classic, .symbols])
        XCTAssertEqual(LayoutCatalog.allLayouts.count, 23)
        XCTAssertEqual(LayoutCatalog.allLayouts.filter { GameAccess.free.allows($0.id) }.count, 3)
        XCTAssertEqual(Theme.ID.allCases.filter { GameAccess.free.allows($0) }, [.ivory, .jade])
        XCTAssertEqual(TileFaceSet.ID.allCases.filter { GameAccess.free.allows($0) }, [.classic, .symbols])
        XCTAssertTrue(LayoutCatalog.allLayouts.allSatisfy { GameAccess.full.allows($0.id) })
    }

    func testRandomPicksOnlyFromBoardsThePlayerHas() {
        XCTAssertEqual(GameAccess.free.randomPool(.classic).map(\.id), [.garden, .turtle])
        XCTAssertEqual(GameAccess.free.randomPool(.arcade).map(\.id), [.blossom])
        XCTAssertEqual(GameAccess.full.randomPool(.classic).count, 7)
        XCTAssertEqual(GameAccess.full.randomPool(.arcade).count, 16)

        let s = settings(.free)
        s.layoutId = .random
        s.arcadeLayoutId = .arcadeRandom
        for _ in 0..<60 {
            s.mode = .classic
            XCTAssertTrue([.garden, .turtle].contains(s.layout.id), s.layout.id.rawValue)
            s.mode = .arcade
            XCTAssertEqual(s.layout.id, .blossom)
        }
        XCTAssertEqual(LayoutCatalog.tileCountDescription(for: .arcadeRandom, access: .free),
                       LayoutCatalog.tileCountDescription(for: .blossom))
    }

    func testRandomWithTheFullGameReachesPaidBoards() {
        let s = settings(.full)
        s.mode = .arcade
        s.arcadeLayoutId = .arcadeRandom
        let seen = Set((0..<200).map { _ in s.layout.id })
        XCTAssertGreaterThan(seen.count, 8)
    }

    func testLockedChoicesAreNotPlayedButAreKept() {
        let s = settings(.full)
        s.layoutId = .pyramid
        s.arcadeLayoutId = .kite
        s.faceSetId = .animals
        defaults.set("cyber", forKey: "tilebreak.theme")

        let free = settings(.free)
        XCTAssertTrue([.garden, .turtle].contains(free.layout.id))
        XCTAssertEqual(free.theme.id, .ivory)
        XCTAssertEqual(free.faceSet.id, .classic)
        free.mode = .arcade
        XCTAssertEqual(free.layout.id, .blossom)
        XCTAssertEqual(free.arcadeLayoutId, .kite)
        XCTAssertEqual(free.themeId, .cyber)
        XCTAssertEqual(free.faceSetId, .animals)

        let again = settings(.full)
        XCTAssertEqual(again.layout.id, .kite)
        XCTAssertEqual(again.theme.id, .cyber)
        XCTAssertEqual(again.faceSet.id, .animals)
    }

    func testFreeChoicesPlayAsChosen() {
        let s = settings(.free)
        s.layoutId = .turtle
        XCTAssertEqual(s.layout.id, .turtle)
        s.faceSetId = .symbols
        XCTAssertEqual(s.faceSet.id, .symbols)
        defaults.set("jade", forKey: "tilebreak.theme")
        XCTAssertEqual(settings(.free).theme.id, .jade)
    }

    func testAPackBoardAndThemeFollowThePackNotTheFullGame() {
        let id = Layout.ID.pack(PackCatalog.shared.pack(slug: "zen")!.layouts[0].id)
        XCTAssertFalse(GameAccess.full.allows(id))
        PackCatalog.unlockedSlugs = ["zen"]
        XCTAssertTrue(GameAccess.free.allows(id))
        XCTAssertTrue(GameAccess.free.allows(Theme.ID.pack("zen")))
    }
}
