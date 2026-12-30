#if DEBUG
import Foundation
import MillerKit
import MillerSuite
import StoreKit
import UIKit

/// Debug-only deterministic mode for the XCUITest suite (`TilebreakUITests`).
///
/// Active only when the app is launched with `-UITestMode`, and this whole
/// file is inside `#if DEBUG`, so none of it exists in a Release build.
///
/// What it does at launch (from `TilebreakApp.init`, before anything reads
/// settings or the store):
/// - points ``PersistenceStore`` at a fresh, empty temporary directory and
///   writes the requested fixture into it (`-UITestFixture <name>`);
/// - backs ``GameSettings/shared`` with a throwaway `UserDefaults` suite
///   seeded with test-friendly values (music, sound and haptics off; Arcade
///   on the 24-tile Pebble board), so nothing a test toggles survives the
///   launch and the player's real preferences are never read or written.
///   Any `tilebreak.*` key passed on the command line (`-tilebreak.mode
///   classic`) still overrides the seed;
/// - skips Game Center authentication (no sign-in sheet; Scores always
///   opens the local table) and gives the rating prompt gates that can
///   never be met, so no system review sheet appears;
/// - turns off UIKit animations and the home screen's perpetual ones, so
///   XCUITest sees an idle app.
///
/// The existing screenshot hooks (`-TilebreakLaunchRoute`,
/// `-TilebreakEndOverlayPreview`, `-TilebreakDeadEndDebugPreview`,
/// `-TilebreakStillTitle`) are untouched and combine with this mode.
enum UITestMode {
    static let launchFlag = "-UITestMode"
    static let fixtureFlag = "-UITestFixture"
    /// `-UITestAccess free` launches as a new free player. Without it the
    /// player bought the app while it was paid, so every board is open.
    static let accessFlag = "-UITestAccess"

    static let isActive: Bool = ProcessInfo.processInfo.arguments.contains(launchFlag)

    /// What the temporary store holds at launch.
    enum Fixture: String, CaseIterable {
        /// Nothing on disk: fresh install.
        case empty
        /// High-score tables plus 5 of 19 achievements unlocked.
        case scores
        /// A Pebble game in progress (Home shows Resume).
        case savedGame
        /// A Pebble game with two free matching pairs left, so a test can
        /// clear the board deterministically through the real win path.
        case nearlyClear
        /// A Garden game whose last pair is stacked: restores dead-ended.
        case deadEnd
    }

    static var fixture: Fixture {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: fixtureFlag), idx + 1 < args.count,
              let value = Fixture(rawValue: args[idx + 1]) else { return .empty }
        return value
    }

    // MARK: - Launch

    /// Call first thing in `TilebreakApp.init`. No-op unless active.
    @MainActor
    static func prepareIfActive() {
        guard isActive else { return }
        UIView.setAnimationsEnabled(false)
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("uitest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        PersistenceStore.directoryOverride = dir
        write(fixture)
    }

    /// Writes a fixture into the (already overridden) store.
    static func write(_ fixture: Fixture) {
        switch fixture {
        case .empty:
            break
        case .scores:
            PersistenceStore.saveHighScores(Fixtures.highScores)
            PersistenceStore.saveAchievements(Fixtures.achievements)
        case .savedGame:
            PersistenceStore.saveGame(Fixtures.midGame)
        case .nearlyClear:
            PersistenceStore.saveGame(Fixtures.nearlyClear)
        case .deadEnd:
            PersistenceStore.saveGame(DeadEndDebugPreview.buriedLastPair)
        }
    }

    // MARK: - Purchases

    /// Real StoreKit products and transactions (a test drives them with
    /// `SKTestSession`), with throwaway caches. Who bought the app while it was
    /// paid comes from the launch arguments, never from StoreKit.
    private struct Purchases: CollectionEntitlementSource {
        let paidBefore: Bool
        private let store = StoreKitCollectionSource()
        func ownedProductIDs() async -> Set<String> { await store.ownedProductIDs() }
        func products(_ ids: [String]) async -> [Product] { await store.products(ids) }
        func purchase(_ productID: String) async throws -> Bool { try await store.purchase(productID) }
        func sync() async { await store.sync() }
        func earlierBuyer() async -> SuiteGrandfather.Answer { paidBefore ? .yes : .no }
    }

    private final class MemoryClaim: FreeClaimStore {
        var slug: String?
        func read() -> String? { slug }
        func write(_ slug: String) { self.slug = slug }
    }

    @MainActor
    static func makeCollectionStore() -> CollectionStore {
        let args = ProcessInfo.processInfo.arguments
        let free = args.firstIndex(of: accessFlag).map { $0 + 1 < args.count && args[$0 + 1] == "free" } ?? false
        let name = "uitest-store-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        // Seeded so the first frame already shows the right locks.
        defaults.set(!free, forKey: "tilebreak.earlierBuyer")
        return CollectionStore(source: Purchases(paidBefore: !free), defaults: defaults, claimStore: MemoryClaim())
    }

    // MARK: - Settings

    /// Throwaway defaults for ``GameSettings/shared``; nil when inactive.
    nonisolated(unsafe) static let settingsDefaults: UserDefaults? = {
        guard isActive else { return nil }
        let name = "uitest-\(UUID().uuidString)"
        guard let suite = UserDefaults(suiteName: name) else { return nil }
        suite.removePersistentDomain(forName: name)
        // Only the command line may override a seed — never whatever the
        // app's real defaults hold on this simulator.
        let args = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        func seed(_ key: String, _ value: String) {
            suite.set(args[key] as? String ?? value, forKey: key)
        }
        func seed(_ key: String, _ value: Bool) {
            let override: Bool? = switch args[key] {
            case let flag as Bool: flag
            case let text as String: ["yes", "true", "1"].contains(text.lowercased())
            case let number as NSNumber: number.boolValue
            default: nil
            }
            suite.set(override ?? value, forKey: key)
        }
        seed("tilebreak.music", false)
        seed("tilebreak.sfx", false)
        seed("tilebreak.haptics", false)
        seed("tilebreak.tutorialSeen", true)
        seed("tilebreak.mode", GameMode.arcade.rawValue)
        seed("tilebreak.arcadeLayout", Layout.ID.pebble.rawValue)
        seed("tilebreak.layout", Layout.ID.garden.rawValue)
        seed("tilebreak.rules", MatchRules.american.rawValue)
        seed("tilebreak.theme", Theme.ID.ivory.rawValue)
        seed("tilebreak.faceSet", TileFaceSet.ID.classic.rawValue)
        return suite
    }()

    /// Rating gates that can never be met, over throwaway defaults, so the
    /// system review sheet can't appear mid-test.
    @MainActor
    static func makeRatingManager() -> RatingManager {
        RatingManager(
            gates: RatingManager.Gates(minimumLaunches: .max, minimumDays: .max,
                                       minimumSignificantActions: .max),
            defaults: settingsDefaults ?? .standard
        )
    }
}

// MARK: - Fixtures

extension UITestMode {
    /// Fixture builders. Built from the app's own types so they always
    /// encode exactly like data the app wrote itself.
    enum Fixtures {
        /// Fixed reference date for every fixture timestamp.
        static let referenceDate = Date(timeIntervalSince1970: 1_780_000_000) // 2026-05-28

        static func daysBefore(_ days: Int) -> Date {
            referenceDate.addingTimeInterval(-Double(days) * 86_400)
        }

        static var highScores: HighScoreList {
            var list = HighScoreList()
            let rows: [(Layout.ID, Int, Double, Int, Int, Int)] = [
                (.pebble, 6_300, 96, 7, 12, 5),
                (.pebble, 5_120, 121, 5, 12, 9),
                (.pebble, 7_480, 88, 8, 12, 2),
                (.blossom, 15_940, 228, 11, 36, 1),
                (.garden, 26_480, 512, 9, 72, 2),
                (.garden, 22_900, 602, 7, 72, 12),
            ]
            for (layout, score, secs, combo, matches, ago) in rows {
                _ = list.insert(HighScoreEntry(
                    layoutId: layout, score: score, elapsedSeconds: secs,
                    bestCombo: combo, matches: matches, date: daysBefore(ago)
                ))
            }
            return list
        }

        /// The five unlocked achievements in ``achievements``.
        static let unlockedIDs: [Achievement.ID] = [
            .firstClear, .arcadeSprint, .combo8, .bothModes, .threeDayStreak,
        ]

        static var achievements: AchievementProgress {
            AchievementProgress(debugUnlocked: Dictionary(
                uniqueKeysWithValues: unlockedIDs.enumerated().map { idx, id in
                    (id, daysBefore(idx * 3 + 1))
                }
            ))
        }

        /// Pebble positions on the bottom layer, left to right then top
        /// to bottom.
        private static var pebbleBase: [Position] {
            LayoutCatalog.pebble.positions
                .filter { $0.z == 0 }
                .sorted { ($0.y, $0.x) < ($1.y, $1.x) }
        }

        /// Pebble's four bottom-layer corners. Each is uncovered and has
        /// an open outer side, so all four are free.
        static var pebbleCorners: [Position] {
            let base = pebbleBase
            let xs = base.map(\.x), ys = base.map(\.y)
            guard let minX = xs.min(), let maxX = xs.max(),
                  let minY = ys.min(), let maxY = ys.max() else { return [] }
            return [
                Position(x: minX, y: minY, z: 0), Position(x: maxX, y: minY, z: 0),
                Position(x: minX, y: maxY, z: 0), Position(x: maxX, y: maxY, z: 0),
            ]
        }

        /// Two free pairs on Pebble: dots-5 across the top corners and
        /// bamboo-3 across the bottom ones. Ids 1/2 and 3/4.
        static var nearlyClear: SavedGame {
            let corners = pebbleCorners
            let tiles = [
                Tile(id: 1, suit: .dots, rank: 5).snapshot(at: corners[0]),
                Tile(id: 2, suit: .dots, rank: 5).snapshot(at: corners[1]),
                Tile(id: 3, suit: .bamboo, rank: 3).snapshot(at: corners[2]),
                Tile(id: 4, suit: .bamboo, rank: 3).snapshot(at: corners[3]),
            ]
            return SavedGame(
                layoutId: .pebble, rulesRaw: MatchRules.american.rawValue,
                elapsedSeconds: 61, score: 4_200, combo: 0, bestCombo: 4,
                matches: 10, undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                tiles: tiles
            )
        }

        /// A Pebble game in progress: the whole board minus one pair of
        /// matching corner tiles, with 22 tiles left. Every remaining
        /// tile is a member of an identical pair, so it's never stuck.
        static var midGame: SavedGame {
            let layout = LayoutCatalog.pebble
            let corners = Set(pebbleCorners.prefix(2))
            let remaining = layout.positions.filter { !corners.contains($0) }
                .sorted { ($0.z, $0.y, $0.x) < ($1.z, $1.y, $1.x) }
            // Pair up neighbours in reading order with identical faces
            // drawn from the numbered suits (11 pairs).
            let faces: [(Tile.Suit, Int)] = (1...9).map { (.dots, $0) } + [(.bamboo, 1), (.bamboo, 2)]
            var tiles: [SavedGame.PlacedSnapshot] = []
            for (i, position) in remaining.enumerated() {
                let (suit, rank) = faces[(i / 2) % faces.count]
                tiles.append(Tile(id: 100 + i, suit: suit, rank: rank).snapshot(at: position))
            }
            return SavedGame(
                layoutId: .pebble, rulesRaw: MatchRules.american.rawValue,
                elapsedSeconds: 42, score: 1_150, combo: 1, bestCombo: 1,
                matches: 1, undosUsed: 0, hintsUsed: 0, shufflesUsed: 0,
                tiles: tiles
            )
        }
    }
}
#endif

/// Whether the perpetual decorative motion (floating motes, the title
/// cluster's drift, the Play button's breathing) is parked. Always false in
/// Release; true only under `-UITestMode`, where a never-idle screen would
/// make every XCUITest query wait out its quiescence timeout.
enum AppMotion {
    static var isParked: Bool {
        #if DEBUG
        UITestMode.isActive
        #else
        false
        #endif
    }
}
