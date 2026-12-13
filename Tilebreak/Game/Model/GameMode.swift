import Foundation

/// A way to play. Modes differ only in which layouts they offer and how
/// many tiles those layouts hold — the rules, scoring and solver are
/// shared, which is what keeps adding a mode cheap.
///
/// Scores, bests and achievements are tracked per mode so a 60-tile
/// Arcade clear can never sit above a 144-tile Classic clear in the same
/// table. (Layout IDs are unique across modes, so per-layout records are
/// already disjoint; carrying the mode explicitly lets us aggregate
/// "best in Arcade" without hardcoding which layouts belong to it.)
enum GameMode: String, Codable, CaseIterable, Sendable, Hashable {
    /// The full 144-tile set. The original game.
    case classic
    /// Reduced tile counts on smaller grids, so each tile renders much
    /// larger. Easier to hit, faster to finish, and it leaves room for
    /// layout shapes that simply don't fit at 144 tiles on a phone.
    case arcade

    var displayName: String {
        switch self {
        case .classic: return String(localized: "Classic")
        case .arcade:  return String(localized: "Arcade")
        }
    }

    var subtitle: String {
        switch self {
        case .classic: return String(localized: "The full 144-tile board")
        case .arcade:  return String(localized: "Fewer, bigger tiles")
        }
    }

    var systemImage: String {
        switch self {
        case .classic: return "square.grid.4x3.fill"
        case .arcade:  return "square.grid.2x2.fill"
        }
    }

    /// Layouts offered by this mode.
    var layouts: [Layout] {
        switch self {
        case .classic: return LayoutCatalog.classicLayouts
        case .arcade:  return LayoutCatalog.arcadeLayouts
        }
    }

    /// Layout IDs as they appear in the picker, `.random` first.
    var pickerOrder: [Layout.ID] {
        switch self {
        case .classic:
            return [.random] + LayoutCatalog.classicLayouts.map(\.id)
                + PackCatalog.shared.layoutIDs(mode: .classic, unlocked: PackCatalog.unlockedSlugs)
        case .arcade:
            return [.arcadeRandom] + LayoutCatalog.arcadeLayouts.map(\.id)
                + PackCatalog.shared.layoutIDs(mode: .arcade, unlocked: PackCatalog.unlockedSlugs)
        }
    }

    /// The `.random` selector belonging to this mode.
    var randomLayoutId: Layout.ID {
        switch self {
        case .classic: return .random
        case .arcade:  return .arcadeRandom
        }
    }
}
