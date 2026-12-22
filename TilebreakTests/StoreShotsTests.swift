import XCTest
import SwiftUI
import StoreKit
@testable import Tilebreak

/// Renders the Layout Packs store to PNG attachments (iPhone + iPad layouts,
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

    private func makeStore(owned: Set<String> = [], claim: String? = nil) -> CollectionStore {
        let suite = UserDefaults(suiteName: "tb.shots.\(UUID().uuidString)")!
        let store = CollectionStore(source: StubSource(owned: owned), defaults: suite,
                                    claimStore: Claim(slug: claim))
        var prices: [String: Decimal] = [CollectionAccess.collectionProductID: 14.99]
        for slug in PackCatalog.shippedSlugs { prices[CollectionAccess.productID(forPack: slug)] = 1.99 }
        store.debugPrices = prices
        return store
    }

    private func shoot(_ name: String, store: CollectionStore, slug: String,
                       size: CGSize, regular: Bool) {
        let view = CollectionSheet(isPresented: .constant(true), store: store,
                                   initialSelection: slug, forceRegular: regular)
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

    func testRenderStoreScreens() {
        let phone = CGSize(width: 393, height: 1500)
        let pad = CGSize(width: 1024, height: 1000)
        // Fresh install: free pick available, everything previewable.
        let fresh = makeStore()
        shoot("phone-fresh-zen", store: fresh, slug: "zen", size: phone, regular: false)
        shoot("phone-fresh-neon", store: fresh, slug: "neon", size: phone, regular: false)
        // Free pick used on Zen, Ocean bought: Cosmos shows the price button.
        let mixed = makeStore(owned: [CollectionAccess.productID(forPack: "ocean")], claim: "zen")
        for slug in ["zen", "ocean", "cosmos", "forest", "castle"] {
            shoot("phone-mixed-\(slug)", store: mixed, slug: slug, size: phone, regular: false)
        }
        // Everything owned.
        let all = makeStore(owned: [CollectionAccess.collectionProductID], claim: "zen")
        shoot("phone-owned-castle", store: all, slug: "castle", size: phone, regular: false)
        for slug in PackCatalog.shippedSlugs.dropFirst(6) {
            shoot("phone-new-\(slug)", store: fresh, slug: slug, size: phone, regular: false)
        }
        shoot("pad-fresh-ocean", store: fresh, slug: "ocean", size: pad, regular: true)
        shoot("pad-mixed-castle", store: mixed, slug: "castle", size: pad, regular: true)
    }
}
