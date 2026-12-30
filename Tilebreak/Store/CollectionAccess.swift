//
//  CollectionAccess.swift
//  Tilebreak
//
//  Optional themed layout packs and the Complete Collection. All are
//  non-consumable one-time purchases layered on the PAID base app (owner
//  decision 2026-12-12: the base app keeps its paid price; revisit a free base
//  only after real pack sales data). Everything live today (18 layouts, 6
//  themes, 4 tile face sets, every mode) stays in the base app for everyone
//  who bought it. Only NEW pack content is sold, so there is no grandfathering
//  logic: nobody loses anything.
//
//  Products:
//   - `com.blainemiller.Tilebreak.pack.<slug>`  one pack, $1.99
//   - `com.blainemiller.Tilebreak.collection`   Complete Collection, $14.99,
//     every pack shipped in the Collection's window (see docs/LAYOUT-PACKS.md)
//  Plus one free pack of the player's choice (a one-time claim) and the Player
//  Won subscription bundle through `PackEntitlementSource`.
//
//  Multiplayer: only the game starter needs a pack; callers check access at game
//  creation and never for an invited player.
//

import Foundation
import Observation
import StoreKit

// MARK: - Pure decisions (unit-tested)

enum CollectionAccess {
    /// Complete Collection product id (covers every pack in its window).
    static let collectionProductID = "com.blainemiller.Tilebreak.collection"
    private static let packPrefix = "com.blainemiller.Tilebreak.pack."

    /// Pack slugs in release order (docs/LAYOUT-PACKS.md). Launch ships a
    /// subset; the rest are added as they are built, never gated in advance.
    static let allPackSlugs = [
        "zen", "ocean", "cosmos", "forest", "castle", "neon", "desert", "arctic",
        "carnival", "west", "jungle", "steam", "haunted", "harvest", "winter", "pirate",
        "egypt", "olympus", "viking", "dino", "music", "toybox", "alpine", "pixel",
    ]

    /// Packs that are free for everyone. Empty: every pack is sold. To give a
    /// pack away, put its slug here; it then unlocks on every device, its
    /// product is never loaded and it no longer counts as money saved.
    static let includedSlugs: Set<String> = []

    static func productID(forPack slug: String) -> String { packPrefix + slug }

    static func slug(forProductID id: String) -> String? {
        id.hasPrefix(packPrefix) ? String(id.dropFirst(packPrefix.count)) : nil
    }

    /// Product ids to load from the App Store for the given shipped packs.
    static func productIDs(shipped slugs: [String], included: Set<String> = includedSlugs) -> [String] {
        [collectionProductID] + slugs.filter { !included.contains($0) }.map(productID(forPack:))
    }

    /// Whether a pack's layouts, theme, music and background can be used.
    /// Any one reason is enough: bought it, owns the Complete Collection,
    /// an active Player Won bundle, or it is the player's free-claimed pack.
    /// The Complete Collection covers EVERY pack, including any added in a
    /// future update (owner decision 2026-12-13, promised in the store copy):
    /// there is deliberately no release-window cut-off here.
    static func isPackUnlocked(slug: String,
                               ownedProductIDs: Set<String>,
                               bundleActive: Bool,
                               freeClaim: String?,
                               included: Set<String> = includedSlugs) -> Bool {
        if included.contains(slug) { return true }
        if freeClaim == slug { return true }
        if bundleActive { return true }
        if ownedProductIDs.contains(collectionProductID) { return true }
        return ownedProductIDs.contains(productID(forPack: slug))
    }

    /// The store entry appears only when there is something to sell (the App
    /// Store returned products) or something the player already has.
    static func showsStore(productsLoaded: Bool, ownedProductIDs: Set<String>,
                           freeClaim: String?, bundleActive: Bool) -> Bool {
        productsLoaded || !ownedProductIDs.isEmpty || freeClaim != nil || bundleActive
    }

    /// A free claim is valid once, for a known pack. Returns the stored claim.
    static func claimFree(slug: String, existing: String?) -> String? {
        if let existing { return existing }
        return allPackSlugs.contains(slug) ? slug : nil
    }
}

// MARK: - Free claim storage

/// One-time "choose your free pack". Local defaults plus iCloud key-value so it
/// survives reinstall and syncs across the player's devices. Never rewritten.
protocol FreeClaimStore {
    func read() -> String?
    func write(_ slug: String)
}

struct DefaultsFreeClaimStore: FreeClaimStore {
    var defaults: UserDefaults = .standard
    var cloud: NSUbiquitousKeyValueStore? = .default
    private let key = "tilebreak.freePackClaim"
    func read() -> String? { defaults.string(forKey: key) ?? cloud?.string(forKey: key) }
    func write(_ slug: String) {
        defaults.set(slug, forKey: key)
        cloud?.set(slug, forKey: key)
        cloud?.synchronize()
    }
}

// MARK: - Store

/// Where entitlement facts come from, so tests can drive the store.
protocol CollectionEntitlementSource: Sendable {
    func ownedProductIDs() async -> Set<String>
    func products(_ ids: [String]) async -> [Product]
    func purchase(_ productID: String) async throws -> Bool
    func sync() async
}

struct StoreKitCollectionSource: CollectionEntitlementSource {
    func ownedProductIDs() async -> Set<String> {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result, tx.revocationDate == nil { ids.insert(tx.productID) }
        }
        return ids
    }

    func products(_ ids: [String]) async -> [Product] {
        (try? await Product.products(for: ids)) ?? []
    }

    func purchase(_ productID: String) async throws -> Bool {
        guard let product = await products([productID]).first else { return false }
        switch try await product.purchase() {
        case .success(.verified(let tx)):
            await tx.finish()
            return true
        default:
            return false
        }
    }

    func sync() async { try? await AppStore.sync() }
}

@Observable
@MainActor
final class CollectionStore {
    static let shared = CollectionStore()

    private(set) var ownedProductIDs: Set<String>
    private(set) var products: [String: Product] = [:]
    private(set) var freeClaim: String?
    private(set) var isWorking = false
    var message: String?

    /// Slugs of the packs that ship in this build.
    var shippedPacks: [String] = PackCatalog.shippedSlugs

    /// Additional entitlement sources (Player Won bundle later). Any active one unlocks.
    var bundles: [any PackEntitlementSource] = [NoBundleEntitlement()] {
        didSet { publish() }
    }

    @ObservationIgnored private let source: CollectionEntitlementSource
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let claimStore: FreeClaimStore
    @ObservationIgnored private static let cacheKey = "tilebreak.collection.ownedProducts"
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// The last verified set is cached so owned packs work offline; it is
    /// re-checked on every launch.
    init(source: CollectionEntitlementSource = StoreKitCollectionSource(),
         defaults: UserDefaults = .standard,
         claimStore: FreeClaimStore = DefaultsFreeClaimStore()) {
        self.source = source
        self.defaults = defaults
        self.claimStore = claimStore
        self.ownedProductIDs = Set(defaults.stringArray(forKey: Self.cacheKey) ?? [])
        self.freeClaim = claimStore.read()
        publish()
    }

    /// Mirrors what is unlocked into `PackCatalog.unlockedSlugs` so the model
    /// layer (pickers, settings) can read it from any isolation.
    private func publish() {
        PackCatalog.unlockedSlugs = Set(shippedPacks.filter { isUnlocked(pack: $0) })
    }

    #if DEBUG
    /// Test/screenshot seam: fixed prices instead of StoreKit products. Never
    /// compiled into a release build, so shipped prices come only from StoreKit.
    var debugPrices: [String: Decimal] = [:]
    #endif

    /// Localised price string for a product id (StoreKit only in release).
    func displayPrice(for id: String) -> String? {
        #if DEBUG
        if let d = debugPrices[id] { return format(d) }
        #endif
        return products[id]?.displayPrice
    }

    func amount(for id: String) -> Decimal? {
        #if DEBUG
        if let d = debugPrices[id] { return d }
        #endif
        return products[id]?.price
    }

    func format(_ amount: Decimal) -> String {
        if let any = products.values.first { return amount.formatted(any.priceFormatStyle) }
        return amount.formatted(.currency(code: "USD"))
    }

    var bundleActive: Bool { playerWonActive || bundles.contains { $0.isActive } }

    // MARK: Player Won / Ultimate

    /// Last verified suite answer. Stored here so screens update when it changes.
    private(set) var playerWonActive = false
    @ObservationIgnored private var playerWon: PlayerWonEntitlement?

    /// Call once at launch, before `start()`. The cached answer applies at once.
    func attachPlayerWon(_ entitlement: PlayerWonEntitlement) {
        guard playerWon == nil else { return }
        playerWon = entitlement
        playerWonActive = entitlement.isActive
        publish()
    }

    /// The App Store returned a Player Won or Ultimate plan.
    var suitePlansAvailable: Bool { PlayerWonEntitlement.sellableProductIDs.contains { products[$0] != nil } }

    /// Whether the store has any reason to be reachable from the menus.
    var showsStore: Bool {
        CollectionAccess.showsStore(productsLoaded: !products.isEmpty, ownedProductIDs: ownedProductIDs,
                                    freeClaim: freeClaim, bundleActive: bundleActive)
    }

    func isUnlocked(pack slug: String) -> Bool {
        CollectionAccess.isPackUnlocked(slug: slug, ownedProductIDs: ownedProductIDs,
                                        bundleActive: bundleActive, freeClaim: freeClaim)
    }

    var ownsCompleteCollection: Bool { ownedProductIDs.contains(CollectionAccess.collectionProductID) }

    /// Check at game CREATION only. Invited players never need the pack.
    func canStartGame(usingPack slug: String?) -> Bool {
        guard let slug else { return true }
        return isUnlocked(pack: slug)
    }

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let tx) = result { await tx.finish() }
                await self?.refresh()
            }
        }
        Task { await refresh() }
    }

    func refresh() async {
        setOwned(await source.ownedProductIDs())
        if let playerWon { playerWonActive = await playerWon.refresh() }
        if products.isEmpty, !shippedPacks.isEmpty {
            let loaded = await source.products(CollectionAccess.productIDs(shipped: shippedPacks)
                                               + PlayerWonEntitlement.sellableProductIDs)
            products = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
        }
        freeClaim = claimStore.read()
        publish()
    }

    func buy(productID: String) async {
        isWorking = true
        defer { isWorking = false }
        do {
            if try await source.purchase(productID) {
                setOwned(ownedProductIDs.union([productID]))
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func buyCompleteCollection() async { await buy(productID: CollectionAccess.collectionProductID) }
    func buy(pack slug: String) async { await buy(productID: CollectionAccess.productID(forPack: slug)) }

    /// One-time free pack. Ignored when a claim already exists.
    @discardableResult
    func claimFreePack(_ slug: String) -> Bool {
        guard freeClaim == nil, let claim = CollectionAccess.claimFree(slug: slug, existing: nil) else { return false }
        claimStore.write(claim)
        freeClaim = claim
        publish()
        return true
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        await source.sync()
        await refresh()
        if ownedProductIDs.isEmpty { message = String(localized: "No earlier purchase was found for this Apple Account.") }
    }

    private func setOwned(_ ids: Set<String>) {
        ownedProductIDs = ids
        defaults.set(Array(ids), forKey: Self.cacheKey)
        publish()
    }
}
