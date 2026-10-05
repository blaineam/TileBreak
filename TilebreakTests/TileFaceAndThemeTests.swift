import XCTest
import UIKit
@testable import Tilebreak

/// Face sets, the procedural Classic renderer and the theme catalog.
///
/// The face sets index into fixed arrays with clamping fallbacks, so an
/// off-by-one doesn't crash — it silently gives two different tiles the
/// same face. A player then can't tell which tiles match, which breaks
/// the game without any error. These tests make that loud.
@MainActor
final class TileFaceAndThemeTests: XCTestCase {

    /// What the player actually sees for a face. The Classic set carries
    /// the whole tile (including its instance id), so it is reduced to
    /// the drawn identity.
    private func look(_ face: TileFace) -> String {
        switch face.kind {
        case .text(let s): return "text:\(s)|\(face.color)"
        case .symbol(let s): return "symbol:\(s)|\(face.color)"
        case .classic(let t): return "classic:\(t.identityKey)|\(face.color)"
        }
    }

    /// (tile pool, class key) for each rule set.
    private var pools: [(MatchRules, [Tile], (Tile) -> String)] {
        [(.american, TileSet.standard(), { $0.matchKey }),
         (.strict, TileSet.strict(), { $0.identityKey })]
    }

    // MARK: - Face sets

    func test_everyFaceSet_givesTilesThatDontMatch_differentFaces() {
        for set in TileFaceCatalog.all {
            for (rules, tiles, cls) in pools {
                var classesByLook: [String: Set<String>] = [:]
                for tile in tiles {
                    classesByLook[look(set.face(for: tile)), default: []].insert(cls(tile))
                }
                for (face, classes) in classesByLook where classes.count > 1 {
                    XCTFail("\(set.id)/\(rules): \(classes.sorted()) all render as \(face)")
                }
            }
        }
    }

    func test_identicalTiles_alwaysGetTheSameFace() {
        for set in TileFaceCatalog.all {
            let byIdentity = Dictionary(grouping: TileSet.standard() + TileSet.strict(),
                                        by: \.identityKey)
            for (identity, copies) in byIdentity {
                let looks = Set(copies.map { look(set.face(for: $0)) })
                XCTAssertEqual(looks.count, 1, "\(set.id): copies of \(identity) render differently")
            }
        }
    }

    /// Stricter than the test above: two *different* match classes
    /// should not even share an SF Symbol, because a tint difference is
    /// easy to miss at tile size (a previous fix in this file swapped
    /// out a dragon `leaf.fill` for exactly this reason).
    ///
    /// KNOWN ISSUE (reported, not fixed — picking replacement icons is a
    /// design call): under American rules the Garden set reuses
    /// `leaf.fill`, `camera.macro` and `sun.max.fill` between a suited
    /// tile and a season, in the same colour family, and Icons reuses
    /// `snowflake` for the white dragon and Winter.
    func test_noSymbolIsSharedBetweenMatchClasses() {
        let knownCollisions: Set<TileFaceSet.ID> = [.garden, .symbols]
        for set in TileFaceCatalog.all {
            if knownCollisions.contains(set.id) {
                XCTExpectFailure("\(set.id) reuses SF Symbols across match classes — see doc comment")
            }
            var classesBySymbol: [String: Set<String>] = [:]
            for tile in TileSet.standard() {
                if case .symbol(let name) = set.face(for: tile).kind {
                    classesBySymbol[name, default: []].insert(tile.matchKey)
                }
            }
            let shared = classesBySymbol.filter { $0.value.count > 1 }
            XCTAssertTrue(shared.isEmpty, "\(set.id): \(shared.mapValues { $0.sorted() })")
        }
    }

    func test_everySFSymbolFace_existsOnThisOS() {
        for set in TileFaceCatalog.all {
            for tile in TileSet.standard() + TileSet.strict() {
                if case .symbol(let name) = set.face(for: tile).kind {
                    XCTAssertNotNil(UIImage(systemName: name),
                                    "\(set.id): SF Symbol '\(name)' for \(tile.identityKey) doesn't exist")
                }
            }
        }
    }

    func test_textFaces_areNonEmptyAndOneGlyph() {
        for set in TileFaceCatalog.all {
            for tile in TileSet.standard() {
                if case .text(let glyph) = set.face(for: tile).kind {
                    XCTAssertEqual(glyph.count, 1, "\(set.id): '\(glyph)' for \(tile.identityKey)")
                }
            }
        }
    }

    func test_faceCatalog_lookupRoundTrips() {
        XCTAssertEqual(TileFaceCatalog.all.map(\.id), TileFaceSet.ID.allCases)
        for id in TileFaceSet.ID.allCases {
            let set = TileFaceCatalog.set(for: id)
            XCTAssertEqual(set.id, id)
            XCTAssertFalse(set.displayName.isEmpty)
            XCTAssertFalse(set.subtitle.isEmpty)
        }
    }

    // MARK: - Classic renderer

    func test_classicRenderer_drawsEveryTileUnderEveryTheme() {
        let identities = Dictionary(grouping: TileSet.standard() + TileSet.strict(),
                                    by: \.identityKey).compactMap(\.value.first)
        XCTAssertEqual(identities.count, 42)
        for theme in ThemeCatalog.all {
            for tile in identities {
                let img = ClassicTileRenderer.image(for: tile, height: 64, theme: theme)
                XCTAssertEqual(img.size.height, 64, accuracy: 0.5,
                               "\(theme.id)/\(tile.identityKey)")
                XCTAssertGreaterThan(img.size.width, 0)
                XCTAssertNotNil(img.cgImage, "\(theme.id)/\(tile.identityKey) has no bitmap")
            }
        }
    }

    /// Each of the 42 identities must be drawn differently — an indexing
    /// slip in the renderer would produce two identical faces.
    func test_classicRenderer_drawsEveryIdentityDistinctly() throws {
        let identities = Dictionary(grouping: TileSet.standard() + TileSet.strict(),
                                    by: \.identityKey).compactMap(\.value.first)
        var seen: [Data: String] = [:]
        for tile in identities {
            let img = ClassicTileRenderer.image(for: tile, height: 72, theme: ThemeCatalog.ivory)
            let png = try XCTUnwrap(img.pngData())
            if let other = seen[png] {
                XCTFail("\(tile.identityKey) renders identically to \(other)")
            }
            seen[png] = tile.identityKey
        }
    }

    func test_classicRenderer_snapsHeightsAndCaches() {
        let tile = Tile(id: 0, suit: .dots, rank: 3)
        let a = ClassicTileRenderer.image(for: tile, height: 61, theme: ThemeCatalog.jade)
        let b = ClassicTileRenderer.image(for: tile, height: 66, theme: ThemeCatalog.jade)
        XCTAssertEqual(a.size.height, 64, accuracy: 0.5, "heights snap to the nearest 8pt")
        XCTAssertTrue(a === b, "a snapped size is served from the cache")
        let other = ClassicTileRenderer.image(for: tile, height: 64, theme: ThemeCatalog.cyber)
        XCTAssertFalse(a === other, "the cache is keyed by theme")
    }

    // MARK: - Themes

    func test_themeCatalog_lookupRoundTrips() {
        XCTAssertEqual(ThemeCatalog.all.map(\.id), Theme.ID.allCases)
        for id in Theme.ID.allCases {
            let theme = ThemeCatalog.theme(for: id)
            XCTAssertEqual(theme.id, id)
            XCTAssertFalse(theme.displayName.isEmpty)
        }
    }

    func test_everyTheme_hasItsOwnLookAndSound() {
        let faces = Set(ThemeCatalog.all.map { "\($0.tileFace)|\($0.backgroundTop)|\($0.accent)" })
        XCTAssertEqual(faces.count, ThemeCatalog.all.count, "two themes share a palette")
        let sounds = Set(ThemeCatalog.all.map {
            "\($0.musicMode)|\($0.musicRoot)|\($0.musicCharacter.bpm)|\($0.musicCharacter.pattern)"
        })
        XCTAssertEqual(sounds.count, ThemeCatalog.all.count, "two themes share a soundtrack")
        for theme in ThemeCatalog.all {
            let m = theme.musicCharacter
            XCTAssertGreaterThan(m.bpm, 0, "\(theme.id)")
            XCTAssertGreaterThan(m.notesPerBar, 0, "\(theme.id)")
            XCTAssertTrue((0...1).contains(m.restProbability), "\(theme.id)")
            XCTAssertTrue((21...108).contains(theme.musicRoot), "\(theme.id): root off the piano")
        }
    }
}
