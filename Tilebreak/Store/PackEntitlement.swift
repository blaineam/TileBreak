import Foundation

/// The one small seam between "what a player owns" and "what the app unlocks".
///
/// Every game in the portfolio gates its optional extras through a type that
/// answers `isUnlocked`. Today the only source is the game's own one-time
/// pack; the Player Won subscription bundle plugs in later as a second
/// ``PackEntitlementSource`` (any active source unlocks), with no change to
/// the gating code or the UI.
protocol PackEntitlementSource: Sendable {
    /// Cheap, offline-safe answer; may be a cached value.
    var isActive: Bool { get }
}

/// A source that is never active. The default until Player Won exists.
struct NoBundleEntitlement: PackEntitlementSource {
    var isActive: Bool { false }
}
