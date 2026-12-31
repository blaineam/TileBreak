//
//  PaywallSheet.swift
//  Tilebreak
//
//  The one place Tilebreak asks for money: the full game, the layout packs,
//  Player Won and Ultimate, on the shared showcase paywall. Buying stays in
//  `CollectionStore` (the game and its packs) and `SuitePaywallModel` (plans).
//  Never shown during play.
//

import MillerSuite
import SwiftUI

/// What opened the paywall. `focus` is the product behind the locked thing that was tapped.
struct PaywallRequest: Identifiable {
    let id = UUID()
    var focus: String?

    static let store = PaywallRequest()
    static let fullGame = PaywallRequest(focus: CollectionAccess.fullGameProductID)
}

struct PaywallSheet: View {
    var focus: String?
    private let store: CollectionStore
    @State private var showcase: SuiteCombinedShowcaseStore
    @Environment(\.dismiss) private var dismiss

    init(focus: String? = nil, store: CollectionStore = .shared) {
        self.focus = focus
        self.store = store
        _showcase = State(initialValue: TilebreakShowcaseStore.combined(store))
    }

    var body: some View {
        SuiteShowcaseView(store: showcase, content: .tilebreak(store), style: .tilebreak, focus: focus) { bought in
            // After the unlock there is a pack to choose, and after a pack the rest
            // is still for sale. The Collection and the plans open everything.
            if bought != CollectionAccess.fullGameProductID && CollectionAccess.slug(forProductID: bought) == nil {
                dismiss()
            }
        }
    }
}

/// `CollectionStore` as the showcase needs it.
@MainActor @Observable
final class TilebreakShowcaseStore: SuiteShowcaseStore {
    private let store: CollectionStore

    init(store: CollectionStore) { self.store = store }

    static func combined(_ store: CollectionStore) -> SuiteCombinedShowcaseStore {
        let model = SuitePaywallModel(bundleID: PlayerWonEntitlement.bundleID, family: .game)
        model.onPurchased = { await store.refresh() }
        // With Player Won active, Ultimate is still worth offering. Player Won itself is not.
        let plans = SuiteModelShowcaseStore(model: model) { _, tier in tier == .playerWon && store.playerWonActive }
        return SuiteCombinedShowcaseStore(own: TilebreakShowcaseStore(store: store), bundles: plans)
    }

    var offers: [SuiteShowcaseOffer] {
        var out: [SuiteShowcaseOffer] = []
        // No price and not theirs: the App Store hasn't answered, so it isn't offered.
        func add(_ id: String, _ name: String, _ detail: String?, owned: Bool) {
            guard let price = store.displayPrice(for: id) ?? (owned ? "" : nil) else { return }
            out.append(SuiteShowcaseOffer(id: id, name: name, detail: detail, displayPrice: price,
                                          price: store.amount(for: id) ?? 0, term: .once, owned: owned))
        }
        add(CollectionAccess.fullGameProductID, String(localized: "Full game"),
            String(localized: "Plus one pack"), owned: store.access.fullGame)
        add(CollectionAccess.collectionProductID, String(localized: "Everything"),
            String(localized: "All \(store.shippedPacks.count) packs"),
            owned: store.ownsCompleteCollection || store.earlierBuyer)
        for slug in store.shippedPacks where !CollectionAccess.includedSlugs.contains(slug) {
            add(CollectionAccess.productID(forPack: slug), PackCatalog.shared.pack(slug: slug)?.name ?? slug.capitalized,
                String(localized: "\(PackCatalog.shared.pack(slug: slug)?.layouts.count ?? 6) boards"),
                owned: store.isUnlocked(pack: slug))
        }
        return out
    }

    var busy: Bool { store.isWorking }
    var message: String? { store.message }
    func load() async { await store.refresh() }

    func buy(_ id: String) async -> SuiteShowcaseOutcome {
        store.message = nil
        await store.buy(productID: id)
        if store.ownedProductIDs.contains(id) { return .bought }
        return store.message == nil ? .cancelled : .failed
    }

    func restore() async { await store.restore() }
}

extension SuiteShowcaseStyle {
    static let tilebreak = SuiteShowcaseStyle(always: .dark, SuiteTheme(
        background: ["#050B1C", "#0C1638"], surface: "#132048", surfaceStroke: "#343F62", accent: ["#1768E2", "#8A3BFF"],
        textPrimary: "#ffffff", textSecondary: "#BCCBEF", titleDesign: .rounded))
}

extension SuiteShowcaseContent {
    @MainActor static func tilebreak(_ store: CollectionStore) -> SuiteShowcaseContent {
        func picture(_ name: String) -> AnyViewBox {
            AnyViewBox(PaywallPicture(narrow: "Paywall-\(name)", wide: "Paywall-\(name)-wide"))
        }
        let packs = store.shippedPacks.map { slug in
            Pack(productID: CollectionAccess.productID(forPack: slug),
                 title: PackCatalog.shared.pack(slug: slug)?.name ?? slug.capitalized,
                 included: store.isUnlocked(pack: slug),
                 art: AnyViewBox(SuiteFill(Image("Paywall-pack-\(slug)")).overlay { PaywallEmojiLayer(picture: "Paywall-pack-\(slug)") }))
        }
        let freeNote = store.earlierBuyer
            ? String(localized: "Thank you for buying Tilebreak when it was a paid app. Everything is yours.")
            : String(localized: "Free for everyone: the Turtle, Garden and Blossom boards, the Ivory and Jade themes, and the Classic and Icons tile sets.")
        let freePick: FreePick? = store.canChooseIncludedPack ? FreePick(
            productIDs: Set(store.shippedPacks.filter { !store.isUnlocked(pack: $0) }.map(CollectionAccess.productID(forPack:))),
            note: String(localized: "Your unlock includes one pack. Tap the one you like best."),
            confirmation: String(localized: "One pack comes with your unlock. It can't be changed later."),
            button: { id in
                let slug = CollectionAccess.slug(forProductID: id) ?? ""
                return String(localized: "Keep \(PackCatalog.shared.pack(slug: slug)?.name ?? slug.capitalized)")
            },
            claim: { id in if let slug = CollectionAccess.slug(forProductID: id) { store.chooseIncludedPack(slug) } }) : nil
        func wall(_ tier: SuiteTier, _ colors: [Color]) -> AnyViewBox {
            AnyViewBox(PaywallBundles.wall(tier, own: PlayerWonEntitlement.bundleID, colors: colors))
        }
        return SuiteShowcaseContent(
            appName: "Tilebreak",
            headline: String(localized: "Every board,\nevery look"),
            subheadline: String(localized: "Unlock the full game once, and keep one layout pack of your choice."),
            hero: picture("hero"),
            sections: [
                .card(.init(title: String(localized: "The full game"),
                            detail: String(localized: "All 23 boards, 6 themes and 4 tile sets, plus one layout pack you choose."),
                            prices: [.init(CollectionAccess.fullGameProductID)], artHeight: 236,
                            art: AnyViewBox(FullGameArt()))),
                .card(.init(title: String(localized: "The Complete Collection"),
                            detail: String(localized: "The full game and every layout pack, including new ones."),
                            prices: [.init(CollectionAccess.collectionProductID)], artHeight: 250,
                            art: picture("the-complete-collection"))),
                .grid(title: String(localized: "Pick a world"),
                      detail: String(localized: "Six boards in each: three quick, three classic."), packs: packs),
            ],
            featured: [CollectionAccess.fullGameProductID, CollectionAccess.collectionProductID],
            preselected: CollectionAccess.fullGameProductID,
            bundlesTitle: String(localized: "Or unlock every game I make"),
            bundles: [
                .init(tier: .playerWon, title: String(localized: "Player Won"), detail: String(localized: "Tilebreak and every game."),
                      art: wall(.playerWon, [Color(red: 1, green: 0.357, blue: 0.553), Color(red: 0.478, green: 0.169, blue: 0.878)])),
                .init(tier: .ultimate, title: String(localized: "Ultimate"), detail: String(localized: "Every app and every game."),
                      art: wall(.ultimate, [Color(red: 0.247, green: 0.420, blue: 1), Color(red: 0.627, green: 0.169, blue: 0.878)])),
            ],
            freeNote: freeNote,
            freePick: freePick,
            termsURL: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!,
            privacyURL: URL(string: "https://wemiller.com/privacy/")!)
    }
}

/// What the unlock opens, drawn from the game itself: some of the other boards
/// in the other themes.
private struct FullGameArt: View {
    private var tiles: [(Layout, Theme)] {
        let themes = [ThemeCatalog.cherry, ThemeCatalog.midnight, ThemeCatalog.lantern, ThemeCatalog.cyber]
        let boards = LayoutCatalog.allLayouts.filter { !FreeTier.layouts.contains($0.id) }
        return [Layout.ID.cross, .crown, .diamond, .mosaic, .kite, .bricks, .ring, .tower]
            .enumerated().compactMap { i, id in
                boards.first { $0.id == id }.map { ($0, themes[i % themes.count]) }
            }
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(tiles, id: \.0.id) { layout, theme in
                LayoutThumbnail(positions: layout.positions, theme: theme)
                    .padding(7)
                    .frame(height: 106)
                    .background(theme.backgroundGradient, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(10)
        .frame(maxHeight: .infinity)
    }
}
