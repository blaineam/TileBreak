//
//  PlayerWonBridge.swift
//  Tilebreak
//
//  Player Won (and Ultimate) coverage from the shared MillerSuite package
//  (vendored in Packages/MillerSuite). Same pattern as the other Miller games:
//  `SuiteAccess` verifies Apple's own signed transactions, this app's plus the
//  one another suite app left in the shared keychain group, and this wrapper
//  caches the answer so the pack gate stays synchronous and works offline.
//

import Foundation
import MillerSuite

final class PlayerWonEntitlement: PackEntitlementSource, @unchecked Sendable {
    static let bundleID = "com.blainemiller.Tilebreak"
    static let keychainAccessGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    private static let cacheKey = "tilebreak.playerWon.cached"

    private let lock = NSLock()
    private var covered: Bool
    private let defaults: UserDefaults
    private let access: SuiteAccess?

    var isActive: Bool { lock.withLock { covered } }

    /// `access` is nil when the verifier cannot be built (no bundled Apple
    /// root); nothing is then newly unlocked.
    init(access: SuiteAccess?, defaults: UserDefaults = .standard) {
        self.access = access
        self.defaults = defaults
        self.covered = defaults.bool(forKey: Self.cacheKey)
    }

    /// Re-reads every source and caches the answer. Returns the new value.
    @discardableResult
    func refresh() async -> Bool {
        guard let access else { return isActive }
        await access.refresh()
        let now = await access.covers(bundleID: Self.bundleID)
        lock.withLock { covered = now }
        defaults.set(now, forKey: Self.cacheKey)
        return now
    }

    /// The owner's private app registry ships inside the app. Without it the
    /// catalog is empty and nothing is covered, which fails safe.
    static let catalog: SuiteCatalog = {
        guard let url = Bundle.main.url(forResource: "miller-suite-registry", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalog = try? SuiteCatalog(registryJSON: data) else { return SuiteCatalog() }
        return catalog
    }()

    static func make() -> PlayerWonEntitlement {
        guard let url = Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer"),
              let der = try? Data(contentsOf: url) else {
            return PlayerWonEntitlement(access: nil)
        }
        let verifier = SuiteVerifier.forThisBuild(trust: AppleChainTrust(rootCertificateDER: der),
                                                  allowedBundleIDs: catalog.sellingBundleIDs)
        let access = SuiteAccess(
            verifier: verifier,
            stores: [KeychainEntitlementStore(accessGroup: keychainAccessGroup, service: keychainService)],
            own: StoreKitSuiteSource(bundleID: bundleID),
            catalog: catalog)
        return PlayerWonEntitlement(access: access)
    }

    /// Player Won and Ultimate monthly and yearly, plus Ultimate Lifetime.
    static var sellableProductIDs: [String] {
        StoreKitSuiteSource.productIDs(bundleID: bundleID, family: .game)
    }
}
