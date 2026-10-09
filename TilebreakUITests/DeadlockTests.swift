import XCTest

final class DeadlockTests: TilebreakUITestCase {

    /// Resumes the Garden save whose last pair is stacked on itself.
    private func resumeDeadEnd() {
        launch(fixture: .deadEnd)
        waitFor(button("home.resume")).tap()
        waitForLabel(text("deadlock.title"), "No moves left")
        waitForLabel(hud("left"), "2")
    }

    func testARestoredDeadEndOffersTheRescue() {
        resumeDeadEnd()
        XCTAssertTrue(button("deadlock.shuffle").exists)
        XCTAssertTrue(button("deadlock.endGame").exists)
        XCTAssertTrue(text("deadlock.message").label.contains("Costs 120 points"))
        XCTAssertFalse(button("control.hint").isEnabled)
        XCTAssertFalse(button("control.pause").isEnabled)
    }

    func testShuffleRescueRelocatesThePairAndTheBoardCanBeCleared() {
        resumeDeadEnd()
        waitForLabel(hud("score"), "12500")
        button("deadlock.shuffle").tap()
        waitForGone(text("deadlock.title"))
        waitForLabel(hud("score"), "12380")
        XCTAssertEqual(hudLeft, 2)
        waitForValue(tile(1), "free")
        waitForValue(tile(2), "free")
        tapTile(1)
        tapTile(2)
        waitForLabel(text("end.title"), "Cleared!")
        XCTAssertEqual(text("end.tools").label, "0H · 0U · 1S")
    }

    func testEndGameShowsTheLossScreenAndClearsTheSave() {
        resumeDeadEnd()
        button("deadlock.endGame").tap()
        waitForLabel(text("end.title"), "No moves left")
        XCTAssertFalse(text("deadlock.title").exists)
        XCTAssertFalse(element("end.highScoreBadge").exists)
        button("end.home").tap()
        waitFor(button("home.play"))
        XCTAssertFalse(button("home.resume").exists)
    }

    func testDeadEndDebugPreviewLaunchHook() {
        launch(extraArgs: ["-TilebreakDeadEndDebugPreview"])
        waitForLabel(text("deadlock.title"), "No moves left")
        button("deadlock.shuffle").tap()
        waitForGone(text("deadlock.title"))
        waitForValue(tile(1), "free")
    }
}
