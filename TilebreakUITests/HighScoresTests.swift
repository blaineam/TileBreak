import XCTest

final class HighScoresTests: TilebreakUITestCase {

    func testEmptyStateWhenNothingIsRecorded() {
        launch(route: "scores")
        waitFor(app.navigationBars["High scores"])
        waitFor(text("scores.empty"))
        XCTAssertEqual(text("scores.empty").label, "No scores yet")
        XCTAssertFalse(text("scores.row.1").exists)
    }

    func testRowsAreRankedByScoreForTheActiveLayout() {
        launch(fixture: .scores, route: "scores")
        // Opens on the player's mode and layout: Arcade / Pebble.
        XCTAssertTrue(waitFor(app.segmentedControls["scores.mode"].buttons["Arcade"]).isSelected)
        XCTAssertTrue(button("scores.layout").label.contains("Pebble"), button("scores.layout").label)
        waitForLabel(text("scores.row.1"), "7,480")
        XCTAssertEqual(text("scores.row.2").label, "6,300")
        XCTAssertEqual(text("scores.row.3").label, "5,120")
        XCTAssertFalse(text("scores.row.4").exists)
        XCTAssertFalse(text("scores.empty").exists)
    }

    func testSwitchingModeAndLayoutSwitchesTables() {
        launch(fixture: .scores, route: "scores")
        waitFor(app.segmentedControls["scores.mode"].buttons["Classic"]).tap()
        // Classic lands on its first layout, Garden.
        waitForLabel(text("scores.row.1"), "26,480")
        XCTAssertEqual(text("scores.row.2").label, "22,900")
        XCTAssertTrue(button("scores.layout").label.contains("Garden"), button("scores.layout").label)

        button("scores.layout").tap()
        waitFor(app.buttons["Pyramid"]).tap()
        waitFor(text("scores.empty"))

        app.segmentedControls["scores.mode"].buttons["Arcade"].tap()
        button("scores.layout").tap()
        waitFor(app.buttons["Blossom"]).tap()
        waitForLabel(text("scores.row.1"), "15,940")
    }
}
