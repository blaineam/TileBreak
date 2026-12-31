import XCTest
import MillerSuite
import StoreKit
@testable import Tilebreak

final class CollectionAccessTests: XCTestCase {
    func testProductIDsRoundTrip() {
        XCTAssertEqual(CollectionAccess.productID(forPack: "zen"), "com.blainemiller.Tilebreak.pack.zen")
        XCTAssertEqual(CollectionAccess.slug(forProductID: "com.blainemiller.Tilebreak.pack.zen"), "zen")
        XCTAssertNil(CollectionAccess.slug(forProductID: CollectionAccess.collectionProductID))
        XCTAssertEqual(CollectionAccess.allPackSlugs.count, 24)
        XCTAssertEqual(Set(CollectionAccess.allPackSlugs).count, 24, "slugs are unique")
    }

    func testPackUnlockRules() {
        let zen = CollectionAccess.productID(forPack: "zen")
        func ok(_ slug: String, owned: Set<String> = [], bundle: Bool = false, claim: String? = nil) -> Bool {
            CollectionAccess.isPackUnlocked(slug: slug, ownedProductIDs: owned, bundleActive: bundle, freeClaim: claim)
        }
        XCTAssertFalse(ok("zen"))
        XCTAssertTrue(ok("zen", owned: [zen]))
        XCTAssertFalse(ok("ocean", owned: [zen]), "one pack never unlocks another")
        XCTAssertTrue(ok("ocean", owned: [CollectionAccess.collectionProductID]))
        // The Collection's promise: every pack, including ones added later
        // (a slug this build has never heard of), unlocks with no new purchase.
        for future in CollectionAccess.allPackSlugs + ["a-pack-added-next-year"] {
            XCTAssertTrue(ok(future, owned: [CollectionAccess.collectionProductID]), future)
        }
        XCTAssertTrue(ok("ocean", bundle: true))
        let unlock: Set<String> = [CollectionAccess.fullGameProductID]
        XCTAssertFalse(ok("zen", owned: unlock), "the unlock alone holds no pack")
        XCTAssertTrue(ok("ocean", owned: unlock, claim: "ocean"))
        XCTAssertFalse(ok("zen", owned: unlock, claim: "ocean"))
        XCTAssertFalse(ok("ocean", claim: "ocean"), "a refunded unlock takes its pack back")
    }

    func testIncludedPacksAreFreeForEveryoneAndNeverSold() {
        let free: Set<String> = ["pixel"]
        XCTAssertTrue(CollectionAccess.isPackUnlocked(slug: "pixel", ownedProductIDs: [], bundleActive: false,
                                                      freeClaim: nil, included: free))
        XCTAssertFalse(CollectionAccess.isPackUnlocked(slug: "dino", ownedProductIDs: [], bundleActive: false,
                                                       freeClaim: nil, included: free))
        XCTAssertEqual(CollectionAccess.productIDs(shipped: ["dino", "pixel"], included: free),
                       [CollectionAccess.fullGameProductID, CollectionAccess.collectionProductID,
                        CollectionAccess.productID(forPack: "dino")])
    }

    func testFreeClaimIsOneTimeAndValidated() {
        XCTAssertEqual(CollectionAccess.claimFree(slug: "zen", existing: nil), "zen")
        XCTAssertNil(CollectionAccess.claimFree(slug: "bogus", existing: nil))
        XCTAssertEqual(CollectionAccess.claimFree(slug: "ocean", existing: "zen"), "zen", "never changes once made")
    }

    func testEarlierBuyersKeepEveryPackIncludingLaterOnes() {
        for slug in CollectionAccess.allPackSlugs + ["a-pack-added-next-year"] {
            XCTAssertTrue(CollectionAccess.isPackUnlocked(slug: slug, ownedProductIDs: [], bundleActive: false,
                                                          freeClaim: nil, earlierBuyer: true), slug)
        }
    }

    func testWhatOpensTheFullGame() {
        func full(_ owned: Set<String> = [], bundle: Bool = false, earlier: Bool = false) -> Bool {
            CollectionAccess.hasFullGame(ownedProductIDs: owned, bundleActive: bundle, earlierBuyer: earlier)
        }
        XCTAssertFalse(full())
        XCTAssertFalse(full([CollectionAccess.productID(forPack: "zen")]), "a pack is only a pack")
        XCTAssertTrue(full([CollectionAccess.fullGameProductID]))
        XCTAssertTrue(full([CollectionAccess.collectionProductID]))
        XCTAssertTrue(full(bundle: true), "Player Won and Ultimate")
        XCTAssertTrue(full(earlier: true))
    }

    func testProductIDsToLoad() {
        XCTAssertEqual(CollectionAccess.productIDs(shipped: ["zen"]),
                       ["com.blainemiller.Tilebreak.fullgame", CollectionAccess.collectionProductID,
                        "com.blainemiller.Tilebreak.pack.zen"])
    }
}

private struct FakeSource: CollectionEntitlementSource {
    var owned: Set<String> = []
    var buyResult = true
    var earlier = SuiteGrandfather.Answer.no
    func earlierBuyer() async -> SuiteGrandfather.Answer { earlier }
    func ownedProductIDs() async -> Set<String> { owned }
    func products(_ ids: [String]) async -> [Product] { [] }
    func purchase(_ productID: String) async throws -> Bool { buyResult }
    func sync() async {}
}

private struct ActiveBundle: PackEntitlementSource { var isActive: Bool { true } }

private final class MemoryClaim: FreeClaimStore {
    var value: String?
    func read() -> String? { value }
    func write(_ slug: String) { value = slug }
}

@MainActor
final class CollectionStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!
    private var claim: MemoryClaim!

    override func setUp() async throws {
        suite = "CollectionStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        claim = MemoryClaim()
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func make(_ source: FakeSource) -> CollectionStore {
        CollectionStore(source: source, defaults: defaults, claimStore: claim)
    }

    func testNothingOwnedEverythingLocked() async {
        let store = make(FakeSource())
        await store.refresh()
        XCTAssertFalse(store.isUnlocked(pack: "zen"))
        XCTAssertFalse(store.ownsCompleteCollection)
    }

    func testBuyPackUnlocksOnlyThatPackAndCachesOffline() async {
        let store = make(FakeSource())
        await store.buy(pack: "zen")
        XCTAssertTrue(store.isUnlocked(pack: "zen"))
        XCTAssertFalse(store.isUnlocked(pack: "ocean"))
        XCTAssertTrue(make(FakeSource()).isUnlocked(pack: "zen"), "cache keeps owned packs offline")
    }

    func testCompleteCollectionUnlocksEveryPack() async {
        let store = make(FakeSource())
        await store.buyCompleteCollection()
        XCTAssertTrue(store.ownsCompleteCollection)
        for slug in CollectionAccess.allPackSlugs { XCTAssertTrue(store.isUnlocked(pack: slug)) }
    }

    func testFailedBuyStaysLocked() async {
        let store = make(FakeSource(buyResult: false))
        await store.buy(pack: "zen")
        XCTAssertFalse(store.isUnlocked(pack: "zen"))
    }

    func testRestoreFindsPurchaseAndEmptyShowsMessage() async {
        let empty = make(FakeSource())
        await empty.restore()
        XCTAssertNotNil(empty.message)
        let owner = make(FakeSource(owned: [CollectionAccess.productID(forPack: "zen")]))
        await owner.restore()
        XCTAssertTrue(owner.isUnlocked(pack: "zen"))
        XCTAssertNil(owner.message)
    }

    func testRefundRelocks() async {
        let store = make(FakeSource(owned: [CollectionAccess.productID(forPack: "zen")]))
        await store.refresh()
        XCTAssertTrue(store.isUnlocked(pack: "zen"))
        let refunded = CollectionStore(source: FakeSource(), defaults: defaults, claimStore: claim)
        await refunded.refresh()
        XCTAssertFalse(refunded.isUnlocked(pack: "zen"))
    }

    func testNewPlayerHasTheFreeListOnly() async {
        let store = make(FakeSource())
        await store.refresh()
        XCTAssertEqual(store.access, .free)
        XCTAssertFalse(store.earlierBuyer)
        XCTAssertFalse(store.canChooseIncludedPack)
        XCTAssertFalse(store.chooseIncludedPack("ocean"), "no pack without the unlock")
    }

    func testUnlockOpensTheGameAndOnePackChosenOnce() async {
        let store = make(FakeSource())
        await store.buyFullGame()
        XCTAssertEqual(store.access, .full)
        XCTAssertFalse(store.isUnlocked(pack: "ocean"), "not before it is chosen")
        XCTAssertTrue(store.canChooseIncludedPack)
        XCTAssertFalse(store.chooseIncludedPack("bogus"))
        XCTAssertTrue(store.chooseIncludedPack("ocean"))
        XCTAssertFalse(store.canChooseIncludedPack)
        XCTAssertFalse(store.chooseIncludedPack("zen"), "the choice never changes")
        XCTAssertTrue(store.isUnlocked(pack: "ocean"))
        XCTAssertFalse(store.isUnlocked(pack: "zen"))
        let relaunched = make(FakeSource())
        XCTAssertEqual(relaunched.access, .full)
        XCTAssertTrue(relaunched.isUnlocked(pack: "ocean"))
    }

    func testAPackAlreadyBoughtIsNotSpentAsTheIncludedOne() async {
        let store = make(FakeSource())
        await store.buy(pack: "zen")
        await store.buyFullGame()
        XCTAssertFalse(store.chooseIncludedPack("zen"))
        XCTAssertTrue(store.canChooseIncludedPack)
    }

    func testEarlierBuyerGetsEverythingAndKeepsItOffline() async {
        let store = make(FakeSource(earlier: .yes))
        await store.refresh()
        XCTAssertTrue(store.earlierBuyer)
        XCTAssertEqual(store.access, .full)
        for slug in CollectionAccess.allPackSlugs + ["a-pack-added-next-year"] {
            XCTAssertTrue(store.isUnlocked(pack: slug), slug)
        }
        XCTAssertFalse(store.canChooseIncludedPack)
        XCTAssertTrue(store.showsStore)
        // A later launch that cannot read the App Store's record keeps the answer.
        let offline = make(FakeSource(earlier: .unknown))
        XCTAssertTrue(offline.earlierBuyer)
        await offline.refresh()
        XCTAssertEqual(offline.access, .full)
    }

    func testThePlansButtonGoesQuietOnceAnythingIsOwned() async {
        let fresh = make(FakeSource())
        await fresh.refresh()
        XCTAssertFalse(fresh.ownsAnything)
        await fresh.buy(pack: "zen")
        XCTAssertTrue(fresh.ownsAnything)
        let earlier = make(FakeSource(earlier: .yes))
        await earlier.refresh()
        XCTAssertTrue(earlier.ownsAnything)
    }

    func testUnreadablePurchaseRecordUnlocksNothing() async {
        let store = make(FakeSource(earlier: .unknown))
        await store.refresh()
        XCTAssertEqual(store.access, .free)
        XCTAssertFalse(store.isUnlocked(pack: "zen"))
    }

    func testRestoreSaysNothingIsMissingToAnEarlierBuyer() async {
        let store = make(FakeSource(earlier: .yes))
        await store.restore()
        XCTAssertNil(store.message)
    }

    func testBundleUnlocksWithoutPurchaseAndDropsOnCancel() {
        let store = make(FakeSource())
        store.bundles = [NoBundleEntitlement(), ActiveBundle()]
        XCTAssertTrue(store.isUnlocked(pack: "zen"))
        store.bundles = [NoBundleEntitlement()]
        XCTAssertFalse(store.isUnlocked(pack: "zen"), "packs only the subscription unlocked lock again")
    }

    func testOnlyTheStarterNeedsThePack() {
        let store = make(FakeSource())
        XCTAssertTrue(store.canStartGame(usingPack: nil), "base layouts always start")
        XCTAssertFalse(store.canStartGame(usingPack: "zen"))
        store.bundles = [ActiveBundle()]
        XCTAssertTrue(store.canStartGame(usingPack: "zen"))
    }
}
