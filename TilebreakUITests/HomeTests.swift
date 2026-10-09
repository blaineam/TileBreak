import XCTest

final class HomeTests: TilebreakUITestCase {

    func testFreshHomeShowsPlayAndNoResume() {
        launch()
        waitFor(button("home.play"))
        XCTAssertFalse(button("home.resume").exists)
        XCTAssertFalse(button("home.newGame").exists)
        XCTAssertEqual(text("home.footer").label, "No ads · No tracking · Plays offline")
        for id in ["home.scores", "home.goals", "home.howTo", "home.settings"] {
            XCTAssertTrue(button(id).isHittable, "\(id) should be tappable")
        }
    }

    func testModeSwitcherTogglesSelectionAndSubtitle() {
        launch()
        let arcade = waitFor(button("home.mode.arcade"))
        let classic = button("home.mode.classic")
        XCTAssertTrue(arcade.isSelected)
        XCTAssertFalse(classic.isSelected)
        waitForLabel(text("home.mode.subtitle"), "Fewer, bigger tiles")

        classic.tap()
        waitForSelected(classic)
        XCTAssertFalse(arcade.isSelected)
        waitForLabel(text("home.mode.subtitle"), "The full 144-tile board")

        arcade.tap()
        waitForSelected(arcade)
        waitForLabel(text("home.mode.subtitle"), "Fewer, bigger tiles")
    }

    func testModeSwitchDecidesTheBoardSize() {
        launch()
        waitFor(button("home.mode.classic")).tap()
        waitForSelected(button("home.mode.classic"))
        button("home.play").tap()
        // Classic's default layout is the 144-tile Garden.
        waitForGame(left: 144)
    }

    func testSavedGameShowsResumeAndNewGame() {
        launch(fixture: .savedGame)
        waitFor(button("home.resume"))
        XCTAssertTrue(button("home.newGame").exists)
        XCTAssertFalse(button("home.play").exists)

        button("home.resume").tap()
        waitForGame(left: 22)
        waitForLabel(hud("score"), "1150")
    }

    func testNewGameDiscardsTheSaveAndDealsAFreshBoard() {
        launch(fixture: .savedGame)
        waitFor(button("home.newGame")).tap()
        waitForGame(left: 24)
        waitForLabel(hud("score"), "0")
        // An untouched deal is not worth resuming, and the old save is gone.
        pause()
        button("pause.quit").tap()
        waitFor(button("home.play"))
        XCTAssertFalse(button("home.resume").exists)
    }

    func testCompactButtonsOpenEachScreenAndComeBack() {
        launch()
        waitFor(button("home.scores")).tap()
        waitFor(app.navigationBars["High scores"])
        goBack()
        waitForHome()

        button("home.goals").tap()
        waitFor(app.navigationBars["Achievements"])
        goBack()
        waitForHome()

        button("home.howTo").tap()
        waitForLabel(text("tutorial.title"), "Welcome to Tilebreak")
        button("tutorial.skip").tap()
        waitForHome()

        button("home.settings").tap()
        waitFor(app.navigationBars["Settings"])
        goBack()
        waitForHome()
    }
}
