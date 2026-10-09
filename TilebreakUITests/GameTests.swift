import XCTest

final class GameTests: TilebreakUITestCase {

    func testHUDStartsAtTheDealtBoard() {
        launch()
        waitFor(button("home.play")).tap()
        waitForGame(left: 24)
        XCTAssertEqual(hud("score").label, "0")
        XCTAssertEqual(hud("combo").label, "—")
        XCTAssertNotNil(hud("time").label.range(of: #"^\d+:\d\d$"#, options: .regularExpression),
                        hud("time").label)
        XCTAssertEqual(tiles.count, 24)
        XCTAssertGreaterThan(tiles(with: "free").count, 1)
        XCTAssertTrue(tiles(with: "blocked").count > 0)
        XCTAssertFalse(button("control.undo").isEnabled, "nothing to undo yet")
        XCTAssertTrue(button("control.hint").isEnabled)
        XCTAssertTrue(button("control.shuffle").isEnabled)
    }

    func testHintThenMatchingTheHintedPairRemovesTwoTiles() {
        launch()
        waitFor(button("home.play")).tap()
        waitForGame(left: 24)

        button("control.hint").tap()
        let (a, b) = hintedPair()
        XCTAssertEqual(matchKey(element(a)), matchKey(element(b)), "a hint must be a matching pair")
        XCTAssertTrue((element(a).value as? String ?? "").hasPrefix("free"))

        tap(tile: element(a))
        waitForValue(element(a), "free, selected")
        tap(tile: element(b))
        waitForLabel(hud("left"), "22")
        waitForGone(element(a))
        XCTAssertFalse(element(b).exists)
        XCTAssertGreaterThan(hudScore, 0)
        XCTAssertEqual(hud("combo").label, "x1")
        XCTAssertTrue(button("control.undo").isEnabled)
    }

    func testTappingTheSameTileTwiceDeselectsIt() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        tapTile(1)
        waitForValue(tile(1), "free, selected")
        tapTile(1)
        waitForValue(tile(1), "free")
        XCTAssertEqual(hudLeft, 4)
    }

    func testANonMatchingPairRemovesNothingAndMovesTheSelection() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        XCTAssertEqual(tile(1).label, "dots 5")
        XCTAssertEqual(tile(3).label, "bamboo 3")

        tapTile(1)
        waitForValue(tile(1), "free, selected")
        tapTile(3)
        waitForValue(tile(3), "free, selected")
        waitForValue(tile(1), "free")
        XCTAssertEqual(hudLeft, 4)
        XCTAssertEqual(hudScore, 4200)
    }

    func testUndoPutsAMatchBack() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        XCTAssertFalse(button("control.undo").isEnabled)

        tapTile(1)
        tapTile(2)
        waitForLabel(hud("left"), "2")
        XCTAssertGreaterThan(hudScore, 4200)

        button("control.undo").tap()
        waitForLabel(hud("left"), "4")
        waitFor(tile(1))
        waitFor(tile(2))
        // The match's award is refunded and the undo itself costs 250.
        waitForLabel(hud("score"), "3950")
        waitForLabel(hud("combo"), "—")
        XCTAssertFalse(button("control.undo").isEnabled)

        // The restored pair is really back on the board: it can be matched
        // again, and the game can still be cleared.
        waitForValue(tile(1), "free")
        tapTile(1)
        waitForValue(tile(1), "free, selected")
        tapTile(2)
        waitForLabel(hud("left"), "2")
        tapTile(3)
        tapTile(4)
        waitForLabel(text("end.title"), "Cleared!")
    }

    func testHintCostsThirtyAndHighlightsAFreePair() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        button("control.hint").tap()
        let (a, b) = hintedPair()
        XCTAssertEqual(matchKey(element(a)), matchKey(element(b)))
        waitForLabel(hud("score"), "4170")
        // Any tap clears the hint highlight.
        tap(tile: element(a))
        waitForValue(element(a), "free, selected")
        XCTAssertEqual(tiles(with: "hinted").count, 0)
    }

    func testShuffleKeepsEveryTileAndCostsAHundredTwenty() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        button("control.shuffle").tap()
        waitForLabel(hud("score"), "4080")
        XCTAssertEqual(hudLeft, 4)
        waitFor(tile(1))
        XCTAssertEqual(tiles.count, 4)
        // Shuffling relaid the tiles; they still form two playable pairs.
        button("control.hint").tap()
        let (a, b) = hintedPair()
        tap(tile: element(a))
        tap(tile: element(b))
        waitForLabel(hud("left"), "2")
    }
}
