import XCTest
import SwiftUI
import StoreKit
@testable import Tilebreak

/// Renders the paywall to PNG attachments (iPhone + iPad layouts,
/// several packs and purchase states) for design review and the App Store
/// review screenshots. Uses a stub store with fixed DEBUG prices, so nothing
/// touches StoreKit.
@MainActor
final class StoreShotsTests: XCTestCase {
    private struct StubSource: CollectionEntitlementSource {
        var owned: Set<String> = []
        func ownedProductIDs() async -> Set<String> { owned }
        func products(_ ids: [String]) async -> [Product] { [] }
        func purchase(_ productID: String) async throws -> Bool { false }
        func sync() async {}
    }
    private struct Claim: FreeClaimStore {
        var slug: String?
        func read() -> String? { slug }
        func write(_ slug: String) {}
    }

    private func makeStore(owned: Set<String> = [], claim: String? = nil, earlier: Bool = false) async -> CollectionStore {
        let suite = UserDefaults(suiteName: "tb.shots.\(UUID().uuidString)")!
        suite.set(earlier, forKey: "tilebreak.earlierBuyer")
        let store = CollectionStore(source: StubSource(owned: owned), defaults: suite,
                                    claimStore: Claim(slug: claim))
        var prices: [String: Decimal] = [CollectionAccess.fullGameProductID: 4.99,
                                         CollectionAccess.collectionProductID: 14.99]
        for slug in PackCatalog.shippedSlugs { prices[CollectionAccess.productID(forPack: slug)] = 1.99 }
        store.debugPrices = prices
        await store.refresh()
        return store
    }

    private func shoot(_ name: String, store: CollectionStore, size: CGSize, focus: String? = nil) {
        let view = PaywallSheet(focus: focus, store: store)
        let host = UIHostingController(rootView: view)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else {
            return XCTFail("no window scene")
        }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: size)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        host.view.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            host.view.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        window.isHidden = true
    }

    func testRenderStoreScreens() async {
        let phone = CGSize(width: 393, height: 852)
        let tall = CGSize(width: 393, height: 1500)
        let pad = CGSize(width: 1024, height: 1000)
        let fresh = await makeStore()
        shoot("phone-fresh", store: fresh, size: phone)
        shoot("phone-fresh-page", store: fresh, size: tall)
        shoot("phone-fresh-pack", store: fresh, size: phone,
              focus: CollectionAccess.productID(forPack: "zen"))
        // The unlock bought, its pack not yet chosen.
        let unlocked = await makeStore(owned: [CollectionAccess.fullGameProductID])
        shoot("phone-unlocked-choose", store: unlocked, size: tall)
        let mixed = await makeStore(owned: [CollectionAccess.fullGameProductID,
                                            CollectionAccess.productID(forPack: "ocean")], claim: "zen")
        shoot("phone-mixed", store: mixed, size: tall)
        shoot("phone-earlier-buyer", store: await makeStore(earlier: true), size: tall)
        shoot("pad-fresh", store: fresh, size: pad)
    }

    /// Nothing already owned is for sale.
    func testWhatIsMarkedOwned() async {
        func owned(_ store: CollectionStore) -> Set<String> {
            Set(TilebreakShowcaseStore(store: store).offers.filter(\.owned).map(\.id))
        }
        let fresh = await makeStore()
        XCTAssertEqual(TilebreakShowcaseStore(store: fresh).offers.count, 2 + PackCatalog.shippedSlugs.count)
        XCTAssertEqual(owned(fresh), [])
        let unlocked = await makeStore(owned: [CollectionAccess.fullGameProductID], claim: "zen")
        XCTAssertEqual(owned(unlocked), [CollectionAccess.fullGameProductID, CollectionAccess.productID(forPack: "zen")])
        let earlier = await makeStore(earlier: true)
        XCTAssertEqual(owned(earlier).count, 2 + PackCatalog.shippedSlugs.count)
    }
}
