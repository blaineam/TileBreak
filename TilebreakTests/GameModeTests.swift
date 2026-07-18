import XCTest
@testable import Tilebreak

/// Covers Arcade mode: the reduced-count layouts, the generator's
/// ability to deal a board of any size, and the per-mode score split.
@MainActor
final class GameModeTests: XCTestCase {

    // MARK: - Layout shape

    func test_arcadeLayoutsAreSmallerThanClassic() {
        let smallestClassic = LayoutCatalog.classicLayouts.map(\.tileCount).min() ?? 0
        XCTAssertEqual(smallestClassic, 144, "Classic layouts are all full sets")

        for layout in LayoutCatalog.arcadeLayouts {
            XCTAssertLessThan(layout.tileCount, smallestClassic,
                              "\(layout.displayName) should hold fewer tiles than Classic")
            XCTAssertGreaterThanOrEqual(layout.tileCount, 24,
                                        "\(layout.displayName) should still be a real board")
        }
    }

    /// The point of Arcade is bigger tiles, which comes from a smaller
    /// grid footprint — BoardScene sizes tiles to fit the layout bounds.
    func test_arcadeLayoutsHaveSmallerGridFootprint() {
        func footprint(_ layout: Layout) -> (cols: Int, rows: Int) {
            let b = layout.bounds
            return ((b.xRange.upperBound - b.xRange.lowerBound) / 2,
                    (b.yRange.upperBound - b.yRange.lowerBound) / 2)
        }
        let classicMaxCols = LayoutCatalog.classicLayouts.map { footprint($0).cols }.min() ?? 0

        for layout in LayoutCatalog.arcadeLayouts {
            let f = footprint(layout)
            XCTAssertLessThanOrEqual(f.cols, classicMaxCols,
                                     "\(layout.displayName) must not be wider than the narrowest Classic board")
            XCTAssertLessThanOrEqual(f.rows, 8, "\(layout.displayName) should stay short enough for a phone")
        }
    }

    func test_everyLayoutHasEvenTileCount() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertTrue(layout.tileCount.isMultiple(of: 2),
                          "\(layout.displayName) has an odd tile count (\(layout.tileCount))")
        }
    }

    func test_everyLayoutHasUniquePositions() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertEqual(Set(layout.positions).count, layout.positions.count,
                           "\(layout.displayName) has duplicate positions")
        }
    }

    func test_layoutIdsResolveToThemselvesAndCarryTheRightMode() {
        for layout in LayoutCatalog.allLayouts {
            XCTAssertEqual(LayoutCatalog.layout(for: layout.id).id, layout.id)
            XCTAssertEqual(LayoutCatalog.mode(for: layout.id), layout.mode,
                           "\(layout.displayName) mode lookup disagrees with the layout")
        }
    }

    func test_randomSelectorsStayInsideTheirMode() {
        for _ in 0..<40 {
            XCTAssertEqual(LayoutCatalog.layout(for: .random).mode, .classic)
            XCTAssertEqual(LayoutCatalog.layout(for: .arcadeRandom).mode, .arcade)
        }
    }

    func test_modeLayoutListsMatchTheCatalog() {
        XCTAssertEqual(Set(GameMode.classic.layouts.map(\.id)),
                       Set(LayoutCatalog.classicLayouts.map(\.id)))
        XCTAssertEqual(Set(GameMode.arcade.layouts.map(\.id)),
                       Set(LayoutCatalog.arcadeLayouts.map(\.id)))
        XCTAssertTrue(GameMode.arcade.layouts.count >= 2,
                      "Arcade ships at least a couple of distinct layouts")
    }

    // MARK: - Dealing a board of any size

    /// The real enabler: the generator deals to whatever a layout
    /// declares instead of assuming a 144-tile set.
    func test_everyLayoutGeneratesACompleteSolvableBoard() {
        for layout in LayoutCatalog.allLayouts {
            for rules in MatchRules.allCases {
                let board = SolvableGenerator.makeBoard(layout: layout, rules: rules)
                XCTAssertEqual(board.remainingCount, layout.tileCount,
                               "\(layout.displayName)/\(rules) dealt \(board.remainingCount) of \(layout.tileCount)")
                XCTAssertNotNil(Solver.suggestPair(in: board, rules: rules),
                                "\(layout.displayName)/\(rules) dealt a board with no opening move")
            }
        }
    }

    func test_gameStateReportsModeAndStartingTileCount() {
        let game = GameState(layout: LayoutCatalog.blossom, rules: .american)
        XCTAssertEqual(game.mode, .arcade)
        XCTAssertEqual(game.startingTileCount, LayoutCatalog.blossom.tileCount)
        XCTAssertEqual(game.remainingTiles, LayoutCatalog.blossom.tileCount)
    }

    // MARK: - Score separation

    func test_arcadeScoresDoNotPolluteClassicBests() {
        var list = HighScoreList()
        _ = list.insert(HighScoreEntry(layoutId: .garden, score: 5_000,
                                       elapsedSeconds: 400, bestCombo: 5, matches: 72))
        _ = list.insert(HighScoreEntry(layoutId: .blossom, score: 99_999,
                                       elapsedSeconds: 60, bestCombo: 12, matches: 36))

        XCTAssertEqual(list.bestEntry(for: .classic)?.score, 5_000,
                       "A huge Arcade score must not become the Classic best")
        XCTAssertEqual(list.bestEntry(for: .arcade)?.score, 99_999)
        XCTAssertEqual(list.gamesPlayed(in: .classic), 1)
        XCTAssertEqual(list.gamesPlayed(in: .arcade), 1)
    }

    func test_entryInfersModeFromLayout() {
        let classic = HighScoreEntry(layoutId: .turtle, score: 1, elapsedSeconds: 1,
                                     bestCombo: 1, matches: 1)
        let arcade = HighScoreEntry(layoutId: .lantern, score: 1, elapsedSeconds: 1,
                                    bestCombo: 1, matches: 1)
        XCTAssertEqual(classic.mode, .classic)
        XCTAssertEqual(arcade.mode, .arcade)
    }

    /// Records written before Arcade existed carry no mode field.
    func test_legacyEntryWithoutMode_decodesAsClassic() throws {
        let json = """
        {
          "id": "9F1D2C3B-0000-4000-8000-00000000000A",
          "layoutId": "turtle",
          "score": 4000,
          "elapsedSeconds": 300,
          "bestCombo": 5,
          "matches": 72
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(HighScoreEntry.self, from: json)
        XCTAssertEqual(decoded.mode, .classic)
    }

    func test_layoutsClearedTracksOnlyItsOwnMode() {
        var list = HighScoreList()
        _ = list.insert(HighScoreEntry(layoutId: .blossom, score: 10, elapsedSeconds: 10,
                                       bestCombo: 1, matches: 1))
        _ = list.insert(HighScoreEntry(layoutId: .bridge, score: 10, elapsedSeconds: 10,
                                       bestCombo: 1, matches: 1))

        XCTAssertEqual(list.layoutsCleared(in: .arcade), [.blossom, .bridge])
        XCTAssertTrue(list.layoutsCleared(in: .classic).isEmpty)
    }

    // MARK: - Settings

    func test_eachModeRemembersItsOwnLayout() {
        let settings = GameSettings()
        settings.mode = .classic
        settings.activeLayoutId = .turtle
        settings.mode = .arcade
        settings.activeLayoutId = .kite

        XCTAssertEqual(settings.layoutId, .turtle)
        XCTAssertEqual(settings.arcadeLayoutId, .kite)

        settings.mode = .classic
        XCTAssertEqual(settings.activeLayoutId, .turtle,
                       "Switching back must not clobber the Classic choice")
        XCTAssertEqual(settings.layout.mode, .classic)
    }
}
