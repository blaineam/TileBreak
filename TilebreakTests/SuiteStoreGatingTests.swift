import MillerSuite
import StoreKit
import XCTest
@testable import Tilebreak

/// When the store is reachable, what it sells, and what a plan unlocks.
final class SuiteStoreGatingTests: XCTestCase {
    func testStoreIsHiddenUntilSomethingLoadsOrIsOwned() {
        func shows(loaded: Bool = false, owned: Set<String> = [], claim: String? = nil, bundle: Bool = false) -> Bool {
            CollectionAccess.showsStore(productsLoaded: loaded, ownedProductIDs: owned,
                                        freeClaim: claim, bundleActive: bundle)
        }
        XCTAssertFalse(shows())
        XCTAssertTrue(shows(loaded: true))
        XCTAssertTrue(shows(owned: [CollectionAccess.productID(forPack: "zen")]))
        XCTAssertTrue(shows(claim: "zen"))
        XCTAssertTrue(shows(bundle: true))
    }

    func testSellsExactlyTheFiveSuiteProducts() {
        let base = "com.blainemiller.Tilebreak.suite."
        XCTAssertEqual(Set(PlayerWonEntitlement.sellableProductIDs),
                       Set(["playerwon.monthly", "playerwon.yearly", "ultimate.monthly",
                            "ultimate.yearly", "ultimate.lifetime"].map { base + $0 }))
    }

    func testRegistryAndAppleRootShipWithTheApp() {
        XCTAssertEqual(PlayerWonEntitlement.catalog.family(of: PlayerWonEntitlement.bundleID), .game)
        XCTAssertNotNil(Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer"))
    }

    func testTheSixNewerPacksShipWithSixBoardsEach() {
        for slug in ["arctic", "carnival", "desert", "dino", "pirate", "pixel"] {
            XCTAssertEqual(PackCatalog.shared.pack(slug: slug)?.layouts.count, 6, slug)
        }
    }

    @MainActor
    func testCachedPlanUnlocksEveryPackAndLosingItLocksAgain() {
        let suite = "SuiteStoreGatingTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let before = PackCatalog.unlockedSlugs
        defer { PackCatalog.unlockedSlugs = before }

        func store(covered: Bool) -> CollectionStore {
            defaults.set(covered, forKey: "tilebreak.playerWon.cached")
            let store = CollectionStore(source: EmptySource(), defaults: defaults, claimStore: NoClaim())
            store.attachPlayerWon(PlayerWonEntitlement(access: nil, defaults: defaults))
            return store
        }
        let covered = store(covered: true)
        XCTAssertTrue(covered.bundleActive)
        XCTAssertTrue(covered.showsStore)
        XCTAssertTrue(PackCatalog.shippedSlugs.allSatisfy { covered.isUnlocked(pack: $0) })
        let none = store(covered: false)
        XCTAssertFalse(none.showsStore)
        XCTAssertFalse(none.isUnlocked(pack: "arctic"))
    }
}

private struct EmptySource: CollectionEntitlementSource {
    func ownedProductIDs() async -> Set<String> { [] }
    func products(_ ids: [String]) async -> [Product] { [] }
    func purchase(_ productID: String) async throws -> Bool { false }
    func sync() async {}
}

private struct NoClaim: FreeClaimStore {
    func read() -> String? { nil }
    func write(_ slug: String) {}
}
