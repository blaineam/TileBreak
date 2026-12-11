import XCTest
import StoreKit
@testable import Tilebreak

final class CollectionAccessTests: XCTestCase {
    func testFreeAndPaidSplit() {
        XCTAssertEqual(Set(CollectionAccess.freeThemes), [.ivory, .jade, .midnight])
        XCTAssertEqual(Set(CollectionAccess.freeFaceSets), [.classic, .symbols])
        XCTAssertFalse(CollectionAccess.isFree(Theme.ID.cyber))
        XCTAssertFalse(CollectionAccess.isFree(TileFaceSet.ID.animals))
        // Every theme and face set is classified, and the free core is never empty.
        XCTAssertTrue(Theme.ID.allCases.contains { CollectionAccess.isFree($0) })
    }

    func testEffectiveFallsBackWithoutOverwriting() {
        XCTAssertEqual(CollectionAccess.effective(theme: .cyber, unlocked: false), .ivory)
        XCTAssertEqual(CollectionAccess.effective(theme: .cyber, unlocked: true), .cyber)
        XCTAssertEqual(CollectionAccess.effective(theme: .jade, unlocked: false), .jade)
        XCTAssertEqual(CollectionAccess.effective(faceSet: .garden, unlocked: false), .classic)
        XCTAssertEqual(CollectionAccess.effective(faceSet: .garden, unlocked: true), .garden)
        XCTAssertEqual(CollectionAccess.effective(faceSet: .symbols, unlocked: false), .symbols)
    }
}

private struct FakeSource: CollectionEntitlementSource {
    var purchased = false
    var buyResult = true
    func hasVerifiedPurchase() async -> Bool { purchased }
    func product() async -> Product? { nil }
    func purchase() async throws -> Bool { buyResult }
    func sync() async {}
}

private struct ActiveBundle: PackEntitlementSource { var isActive: Bool { true } }

@MainActor
final class CollectionStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() async throws {
        suite = "CollectionStoreTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suite)
    }

    private func make(_ source: FakeSource) -> CollectionStore {
        CollectionStore(source: source, defaults: defaults)
    }

    /// No grandfathering: everyone without a purchase starts locked.
    func testNoPurchaseStaysLocked() async {
        let store = make(FakeSource())
        XCTAssertFalse(store.isUnlocked)
        await store.refresh()
        XCTAssertFalse(store.isUnlocked)
    }

    func testPurchaseUnlocks() async {
        let store = make(FakeSource(purchased: true))
        await store.refresh()
        XCTAssertTrue(store.isUnlocked)
    }

    func testBuyUnlocksAndCachesForOffline() async {
        let store = make(FakeSource())
        await store.buy()
        XCTAssertTrue(store.isUnlocked)
        // A fresh store with no network answer still starts unlocked from the cache.
        XCTAssertTrue(make(FakeSource()).isUnlocked)
    }

    func testFailedBuyStaysLocked() async {
        let store = make(FakeSource(buyResult: false))
        await store.buy()
        XCTAssertFalse(store.isUnlocked)
    }

    func testRestoreWithNothingShowsMessage() async {
        let store = make(FakeSource())
        await store.restore()
        XCTAssertFalse(store.isUnlocked)
        XCTAssertNotNil(store.message)
    }

    func testRefundRelocks() async {
        let store = make(FakeSource(purchased: true))
        await store.refresh()
        XCTAssertTrue(store.isUnlocked)
        let refunded = CollectionStore(source: FakeSource(), defaults: defaults)
        await refunded.refresh()
        XCTAssertFalse(refunded.isUnlocked)
    }

    func testBundleEntitlementUnlocksWithoutPurchase() {
        let store = make(FakeSource())
        XCTAssertFalse(store.isUnlocked)
        store.bundles = [NoBundleEntitlement(), ActiveBundle()]
        XCTAssertTrue(store.isUnlocked)
        store.bundles = [NoBundleEntitlement()]
        XCTAssertFalse(store.isUnlocked)
    }
}
