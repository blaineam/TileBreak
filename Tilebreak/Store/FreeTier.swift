//
//  FreeTier.swift
//  Tilebreak
//
//  What anyone can play without paying. These three lists are the only place
//  it is written down (owner decision 2026-12-30). Everything else in the base
//  game comes with the one-time full-game unlock, the Complete Collection,
//  Player Won, Ultimate, or a purchase made while the app was paid.
//

import Foundation

enum FreeTier {
    static let layouts: [Layout.ID] = [.turtle, .garden, .blossom]
    static let themes: [Theme.ID] = [.ivory, .jade]
    static let faceSets: [TileFaceSet.ID] = [.classic, .symbols]

    /// The last build sold while the app had a price was 46 (1.6.1). Anyone
    /// whose first download is older than this keeps everything.
    static let firstFreeBuild = 47
    /// The same line for a purchase recorded on a Mac, which carries the
    /// marketing version instead of the build number.
    static let firstFreeVersion = "1.7.1"
}

/// What this player may use. Layout packs are gated by ``PackCatalog`` on top
/// of this: the full game never includes a pack by itself.
struct GameAccess: Equatable, Sendable {
    var fullGame: Bool

    static let free = GameAccess(fullGame: false)
    static let full = GameAccess(fullGame: true)

    func allows(_ id: Layout.ID) -> Bool {
        if id == .random || id == .arcadeRandom { return true }
        if let slug = PackCatalog.shared.slug(forLayout: id) { return PackCatalog.unlockedSlugs.contains(slug) }
        return fullGame || FreeTier.layouts.contains(id)
    }

    /// Built-in themes only; pack themes follow their pack.
    func allows(_ id: Theme.ID) -> Bool {
        fullGame || FreeTier.themes.contains(id) || !Theme.ID.allCases.contains(id)
    }

    func allows(_ id: TileFaceSet.ID) -> Bool { fullGame || FreeTier.faceSets.contains(id) }

    /// The boards "Random" chooses from: only ones the player has.
    func randomPool(_ mode: GameMode) -> [Layout] { mode.layouts.filter { allows($0.id) } }
}
