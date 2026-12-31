//
//  CollectionAccess.swift
//  Tilebreak
//
//  Tilebreak is free with a part of the base game (see ``FreeTier``). All
//  purchases are one-time, non-consumable:
//   - `com.blainemiller.Tilebreak.fullgame`     the rest of the base game plus
//     one layout pack of the buyer's choice, $4.99
//   - `com.blainemiller.Tilebreak.pack.<slug>`  one pack, $1.99
//   - `com.blainemiller.Tilebreak.collection`   Complete Collection, $14.99:
//     the whole game and every pack, including packs added later
//  Player Won and Ultimate unlock all of it while active, through
//  `PackEntitlementSource`. Anyone who bought the app while it was paid keeps
//  everything, every pack included, for good.
//
//  Multiplayer: only the game starter needs a board; callers check access at
//  game creation and never for an invited player.
//

import Foundation
import MillerSuite
import Observation
import StoreKit

// MARK: - Pure decisions (unit-tested)

enum CollectionAccess {
    /// Complete Collection product id (covers every pack in its window).
    static let collectionProductID = "com.blainemiller.Tilebreak.collection"
    /// The one-time unlock of the base game, with one pack of choice.
    static let fullGameProductID = "com.blainemiller.Tilebreak.fullgame"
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
        [fullGameProductID, collectionProductID] + slugs.filter { !included.contains($0) }.map(productID(forPack:))
    }

    /// Whether a pack's layouts, theme, music and background can be used.
    /// Any one reason is enough: bought the app while it was paid, bought the
    /// pack, owns the Complete Collection, an active Player Won bundle, or it
    /// is the pack chosen with the full-game unlock.
    /// The Complete Collection and an earlier purchase of the app cover EVERY
    /// pack, including any added in a future update: there is deliberately no
    /// release-window cut-off here.
    static func isPackUnlocked(slug: String,
                               ownedProductIDs: Set<String>,
                               bundleActive: Bool,
                               freeClaim: String?,
                               earlierBuyer: Bool = false,
                               included: Set<String> = includedSlugs) -> Bool {
        if included.contains(slug) || earlierBuyer || bundleActive { return true }
        // The chosen pack comes with the unlock, so a refunded unlock takes it back.
        if freeClaim == slug, ownedProductIDs.contains(fullGameProductID) { return true }
        if ownedProductIDs.contains(collectionProductID) { return true }
        return ownedProductIDs.contains(productID(forPack: slug))
    }

    /// Whether the whole base game (boards, themes, tile sets) is open.
    static func hasFullGame(ownedProductIDs: Set<String>, bundleActive: Bool, earlierBuyer: Bool) -> Bool {
        earlierBuyer || bundleActive || ownedProductIDs.contains(fullGameProductID)
            || ownedProductIDs.contains(collectionProductID)
    }

    /// The store entry appears only when there is something to sell (the App
    /// Store returned products) or something the player already has.
    static func showsStore(productsLoaded: Bool, ownedProductIDs: Set<String>,
                           freeClaim: String?, bundleActive: Bool) -> Bool {
        productsLoaded || !ownedProductIDs.isEmpty || freeClaim != nil || bundleActive
    }

    /// The included pack is chosen once, from the known packs. Returns the stored claim.
    static func claimFree(slug: String, existing: String?) -> String? {
        if let existing { return existing }
        return allPackSlugs.contains(slug) ? slug : nil
    }
}

// MARK: - Included pack storage

/// The one-time choice of the pack that comes with the full-game unlock. Local defaults plus iCloud key-value so it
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
    /// Whether this Apple Account first downloaded the app while it was paid.
    func earlierBuyer() async -> SuiteGrandfather.Answer
}

extension CollectionEntitlementSource {
    func earlierBuyer() async -> SuiteGrandfather.Answer { .unknown }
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

    func earlierBuyer() async -> SuiteGrandfather.Answer {
        await SuiteGrandfather.answer(cutoff: .init(firstFreeBuild: FreeTier.firstFreeBuild,
                                                    firstFreeMacVersion: FreeTier.firstFreeVersion))
    }
}

@Observable
@MainActor
final class CollectionStore {
    #if DEBUG
    /// UI-test mode keeps purchases in throwaway storage (see UITestMode.swift).
    static let shared = UITestMode.isActive ? UITestMode.makeCollectionStore() : CollectionStore()
    #else
    static let shared = CollectionStore()
    #endif

    private(set) var ownedProductIDs: Set<String>
    private(set) var products: [String: Product] = [:]
    private(set) var freeClaim: String?
    /// Bought the app while it was paid. Once proven it is never taken back.
    private(set) var earlierBuyer: Bool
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
    @ObservationIgnored private static let earlierKey = "tilebreak.earlierBuyer"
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
        self.earlierBuyer = defaults.bool(forKey: Self.earlierKey)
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
    /// Any pack or plan is owned, or the app was bought when it was paid.
    var ownsAnything: Bool {
        earlierBuyer || !ownedProductIDs.isEmpty || freeClaim != nil || bundleActive
    }

    var showsStore: Bool {
        earlierBuyer || CollectionAccess.showsStore(productsLoaded: !products.isEmpty, ownedProductIDs: ownedProductIDs,
                                                    freeClaim: freeClaim, bundleActive: bundleActive)
    }

    func isUnlocked(pack slug: String) -> Bool {
        CollectionAccess.isPackUnlocked(slug: slug, ownedProductIDs: ownedProductIDs,
                                        bundleActive: bundleActive, freeClaim: freeClaim,
                                        earlierBuyer: earlierBuyer)
    }

    /// What of the base game is open.
    var access: GameAccess {
        GameAccess(fullGame: CollectionAccess.hasFullGame(ownedProductIDs: ownedProductIDs,
                                                          bundleActive: bundleActive, earlierBuyer: earlierBuyer))
    }

    /// The unlock was bought and its included pack is still to be chosen.
    var canChooseIncludedPack: Bool {
        ownedProductIDs.contains(CollectionAccess.fullGameProductID) && freeClaim == nil
            && !earlierBuyer && !ownsCompleteCollection && !bundleActive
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
        if !earlierBuyer, await source.earlierBuyer() == .yes {
            earlierBuyer = true
            defaults.set(true, forKey: Self.earlierKey)
        }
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

    func buyFullGame() async { await buy(productID: CollectionAccess.fullGameProductID) }
    func buyCompleteCollection() async { await buy(productID: CollectionAccess.collectionProductID) }
    func buy(pack slug: String) async { await buy(productID: CollectionAccess.productID(forPack: slug)) }

    /// Keeps the pack that comes with the unlock. Once only.
    @discardableResult
    func chooseIncludedPack(_ slug: String) -> Bool {
        guard canChooseIncludedPack, !isUnlocked(pack: slug),
              let claim = CollectionAccess.claimFree(slug: slug, existing: nil) else { return false }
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
        if ownedProductIDs.isEmpty && !earlierBuyer { message = String(localized: "No earlier purchase was found for this Apple Account.") }
    }

    private func setOwned(_ ids: Set<String>) {
        ownedProductIDs = ids
        defaults.set(Array(ids), forKey: Self.cacheKey)
        publish()
    }
}
