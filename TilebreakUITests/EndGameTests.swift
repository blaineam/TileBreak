import XCTest

final class EndGameTests: TilebreakUITestCase {

    /// Resumes the two-pair fixture and clears it through real taps.
    private func clearNearlyClearBoard() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        tapTile(1)
        tapTile(2)
        waitForLabel(hud("left"), "2")
        tapTile(3)
        tapTile(4)
        waitForLabel(text("end.title"), "Cleared!")
    }

    func testClearingTheBoardShowsTheWinScreen() {
        clearNearlyClearBoard()
        XCTAssertEqual(hudLeft, 0)
        // First Pebble clear on an empty table: rank 1, and a first unlock.
        waitFor(element("end.highScoreBadge"))
        XCTAssertTrue(app.staticTexts["New best score!"].exists)
        XCTAssertEqual(text("end.score").label, hud("score").label)
        XCTAssertEqual(text("end.matches").label, "12 of 12")
        XCTAssertEqual(text("end.combo").label, "x4")
        XCTAssertTrue(app.staticTexts["Achievement unlocked"].exists
                      || app.staticTexts["Achievements unlocked"].exists)
        XCTAssertTrue(element("Achievement unlocked: First Light").exists)
        XCTAssertFalse(text("end.score.best").exists, "no previous best to compare with")
        XCTAssertTrue(button("end.playAgain").exists)
        XCTAssertTrue(button("end.home").exists)
        XCTAssertFalse(button("end.challenge").exists,
                       "Challenge needs Game Center, which UI-test mode never signs in to")
        XCTAssertFalse(button("control.pause").isEnabled)
    }

    func testTheWinIsRecordedInScoresAndGoals() {
        clearNearlyClearBoard()
        let score = text("end.score").label
        button("end.home").tap()
        // A cleared board is never offered for Resume.
        waitFor(button("home.play"))
        XCTAssertFalse(button("home.resume").exists)

        button("home.scores").tap()
        // The table formats with grouping ("6,609"); the end screen doesn't.
        let grouped = Int(score)!.formatted(.number.locale(Locale(identifier: "en_US")))
        waitForLabel(text("scores.row.1"), grouped)
        XCTAssertFalse(text("scores.row.2").exists)
        goBack()

        waitFor(button("home.goals")).tap()
        let progress = waitFor(element("achievements.progress"))
        XCTAssertFalse(progress.label.hasPrefix("0 of"), progress.label)
        XCTAssertTrue(progress.label.hasSuffix("of 19 achievements unlocked"), progress.label)
        XCTAssertTrue(element("achievement.firstClear").label.hasSuffix("Unlocked."))
    }

    func testPlayAgainDealsAFreshBoard() {
        clearNearlyClearBoard()
        button("end.playAgain").tap()
        waitForGone(text("end.title"))
        waitForLabel(hud("left"), "24")
        waitForLabel(hud("score"), "0")
        XCTAssertTrue(button("control.pause").isEnabled)
    }

    func testEndOverlayPreviewShowsPreviousBestsAndUnlocks() {
        launch(extraArgs: ["-TilebreakEndOverlayPreview"])
        waitForLabel(text("end.title"), "Cleared!")
        XCTAssertEqual(text("end.score").label, "18640")
        XCTAssertTrue(text("end.score.best").label.hasPrefix("new best · was 17920"),
                      text("end.score.best").label)
        XCTAssertTrue(text("end.time.best").label.hasPrefix("best 5:44"), text("end.time.best").label)
        XCTAssertTrue(text("end.combo.best").label.hasPrefix("best x11"), text("end.combo.best").label)
        XCTAssertEqual(text("end.time").label, "6:12")
        XCTAssertEqual(text("end.tools").label, "2H · 1U · 1S")
        XCTAssertTrue(app.staticTexts["Top 2"].exists)
        XCTAssertTrue(app.staticTexts["Achievements unlocked"].exists)
        XCTAssertTrue(element("Achievement unlocked: First Light").exists)
        XCTAssertFalse(button("end.challenge").exists)
    }

    func testEndOverlayPreviewLossVariant() {
        launch(extraArgs: ["-TilebreakEndOverlayPreview", "loss"])
        waitForLabel(text("end.title"), "No moves left")
        XCTAssertTrue(app.staticTexts["Try a shuffle next time."].exists)
        XCTAssertFalse(element("end.highScoreBadge").exists)
        XCTAssertFalse(app.staticTexts["Achievements unlocked"].exists)
        XCTAssertEqual(text("end.matches").label, "71 of 143")
        XCTAssertTrue(button("end.playAgain").exists)
    }
}
