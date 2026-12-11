//
//  CollectionAccess.swift
//  Tilebreak
//
//  Tilebreak Collection: an optional one-time purchase (non-consumable) that
//  adds cosmetic variety: the Cherry, Lantern and Cyber themes and the Garden
//  and Animals tile faces. Every board, mode, rule, score and Game Center
//  feature is free. Nothing here touches gameplay, so cross-play stays fair.
//
//  Owner rule (2026-12-10): anyone who PAID for the app (it was $4.99 up
//  front) keeps everything that is live today, and only genuinely new bundles
//  cost money. New free downloads get the free core. Paid buyers are
//  recognised by the build they first installed, from AppTransaction.
//

import Foundation
import Observation
import StoreKit

// MARK: - Pure decisions (unit-tested)

enum CollectionAccess {
    /// App Store product id of the one-time pack.
    static let productID = "com.blainemiller.Tilebreak.collection"

    /// The first build that sells the Collection. Anyone whose original
    /// install was an earlier build had every theme and face set for free and
    /// keeps them. Set to the first Xcode Cloud run number that ships the
    /// paywall (build numbers are the XCC run number) BEFORE releasing.
    static let firstPaidBuild = 40

    static let freeThemes: [Theme.ID] = [.ivory, .jade, .midnight]
    static let freeFaceSets: [TileFaceSet.ID] = [.classic, .symbols]

    static func isFree(_ theme: Theme.ID) -> Bool { freeThemes.contains(theme) }
    static func isFree(_ faceSet: TileFaceSet.ID) -> Bool { freeFaceSets.contains(faceSet) }

    /// `AppTransaction.originalAppVersion` is the CFBundleVersion of the first
    /// install on iOS. Unknown or unparsable means not grandfathered.
    static func isGrandfathered(originalAppVersion: String?) -> Bool {
        guard let raw = originalAppVersion,
              let build = Int(raw.trimmingCharacters(in: .whitespaces)) else { return false }
        return build < firstPaidBuild
    }

    /// The theme to actually use for a saved choice. A saved paid theme
    /// (refund, or the entitlement not yet confirmed) falls back to the first
    /// free one without overwriting the saved choice.
    static func effective(theme saved: Theme.ID, unlocked: Bool) -> Theme.ID {
        unlocked || isFree(saved) ? saved : .ivory
    }

    static func effective(faceSet saved: TileFaceSet.ID, unlocked: Bool) -> TileFaceSet.ID {
        unlocked || isFree(saved) ? saved : .classic
    }
}

// MARK: - Store

/// Where entitlement facts come from, so tests can drive the store.
protocol CollectionEntitlementSource {
    func originalAppVersion() async -> String?
    func hasVerifiedPurchase() async -> Bool
    func product() async -> Product?
    func purchase() async throws -> Bool
    func sync() async
}

struct StoreKitCollectionSource: CollectionEntitlementSource {
    func originalAppVersion() async -> String? {
        guard case .verified(let tx)? = try? await AppTransaction.shared else { return nil }
        return tx.originalAppVersion
    }

    func hasVerifiedPurchase() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let tx) = result,
               tx.productID == CollectionAccess.productID, tx.revocationDate == nil { return true }
        }
        return false
    }

    func product() async -> Product? {
        try? await Product.products(for: [CollectionAccess.productID]).first
    }

    func purchase() async throws -> Bool {
        guard let product = await product() else { return false }
        switch try await product.purchase() {
        case .success(let result):
            if case .verified(let tx) = result {
                await tx.finish()
                return true
            }
            return false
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

    /// Owned the pack, grandfathered, or covered by a bundle.
    private(set) var isUnlocked: Bool
    private(set) var product: Product?
    private(set) var isWorking = false
    var message: String?

    /// Additional entitlement sources (Player Won bundle later). Any active one unlocks.
    var bundles: [any PackEntitlementSource] = [NoBundleEntitlement()] {
        didSet { applyBundles() }
    }

    @ObservationIgnored private var owned: Bool
    @ObservationIgnored private let source: CollectionEntitlementSource
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private static let cacheKey = "tilebreak.collection.cached"
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// The last verified answer is cached so the app starts unlocked offline;
    /// it is re-checked on every launch.
    init(source: CollectionEntitlementSource = StoreKitCollectionSource(),
         defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        let cached = defaults.bool(forKey: Self.cacheKey)
        self.owned = cached
        self.isUnlocked = cached
        #if DEBUG
        if Self.hermeticUnlocked { owned = true; isUnlocked = true }
        #endif
    }

    #if DEBUG
    /// Hermetic UI-test mode has no App Store, so it runs unlocked unless the
    /// test passes `-TilebreakUITestFree 1` to see the free app.
    static var hermeticUnlocked: Bool {
        guard UITestMode.isActive else { return false }
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-TilebreakUITestFree"), i + 1 < args.count else { return true }
        return args[i + 1] != "1"
    }
    #endif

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
        #if DEBUG
        if Self.hermeticUnlocked { setOwned(true); return }
        #endif
        let grandfathered = CollectionAccess.isGrandfathered(originalAppVersion: await source.originalAppVersion())
        let purchased = await source.hasVerifiedPurchase()
        setOwned(grandfathered || purchased)
        if product == nil { product = await source.product() }
    }

    func buy() async {
        isWorking = true
        defer { isWorking = false }
        do {
            if try await source.purchase() { setOwned(true) }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        await source.sync()
        await refresh()
        if !isUnlocked { message = String(localized: "No earlier purchase was found for this Apple Account.") }
    }

    private func setOwned(_ value: Bool) {
        owned = value
        defaults.set(value, forKey: Self.cacheKey)
        applyBundles()
    }

    private func applyBundles() {
        isUnlocked = owned || bundles.contains { $0.isActive }
    }
}
