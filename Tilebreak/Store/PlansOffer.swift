//
//  PlansOffer.swift
//  Tilebreak
//
//  Shows the layout packs on their own, rarely, to someone who keeps clearing boards and has bought no pack. The rule is the one the
//  owner's other apps use (SuiteOffer.swift, a copy): five cleared boards on three different days, three offers in all, weeks apart, and
//  a quiet week around a review request. Buying the game itself is not a pack purchase, and neither is the free pick. The only moment it
//  may appear is back on the home screen, never over a board.
//

import Foundation

@MainActor
enum PlansOffer {
    static let center = makeCenter()

    private static func makeCenter() -> SuiteOfferCenter {
        let center = SuiteOfferCenter(
            policy: SuiteOfferPolicy(appID: "com.blainemiller.Tilebreak", rules: .utility),
            productIDs: CollectionAccess.productIDs(shipped: PackCatalog.shippedSlugs),
            ownership: {
                let store = CollectionStore.shared
                await store.refresh()
                return await .check(alreadyPaid: store.hasBought)
            })
        center.isEnabled = !ScreenshotMode.isActive
        #if DEBUG
        if UITestMode.isActive { center.isEnabled = false }
        #endif
        return center
    }
}

extension CollectionStore {
    /// Whether a pack or the Complete Collection was ever bought, or a bundle covers them. The free pick is not a purchase.
    var hasBought: Bool { !ownedProductIDs.isEmpty || bundleActive }
}
