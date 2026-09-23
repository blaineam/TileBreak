import Foundation

/// Matching variant. Settable from the Settings screen and persisted in
/// UserDefaults via ``GameSettings``.
enum MatchRules: String, Sendable, CaseIterable, Identifiable {
    /// American Mahjong solitaire convention: identical tiles match, plus
    /// any flower matches any other flower and any season matches any
    /// other season.
    case american
    /// Strict Shanghai: identical tiles only.
    case strict

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .american: return String(localized: "American")
        case .strict: return String(localized: "Strict")
        }
    }

    var subtitle: String {
        switch self {
        case .american: return String(localized: "Flowers ↔ flowers, seasons ↔ seasons")
        case .strict: return String(localized: "Identical tiles only")
        }
    }

    func matches(_ a: Tile, _ b: Tile) -> Bool {
        guard a.id != b.id else { return false }
        switch self {
        case .american:
            return a.matchKey == b.matchKey
        case .strict:
            return a.identityKey == b.identityKey
        }
    }
}
