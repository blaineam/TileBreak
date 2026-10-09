import XCTest

final class PauseTests: TilebreakUITestCase {

    private func resumeNearlyClear() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
    }

    func testPauseCoversTheBoardAndResumeReturnsToIt() {
        resumeNearlyClear()
        pause()
        for id in ["pause.resume", "pause.howTo", "pause.restart", "pause.quit"] {
            XCTAssertTrue(button(id).exists, id)
        }
        // The board takes no input while paused.
        tap(tile: tile(1))
        XCTAssertEqual(tile(1).value as? String, "free")

        button("pause.resume").tap()
        waitForGone(text("pause.title"))
        tapTile(1)
        waitForValue(tile(1), "free, selected")
    }

    func testHowToPlayFromPauseComesBackToPause() {
        resumeNearlyClear()
        pause()
        button("pause.howTo").tap()
        waitForLabel(text("tutorial.title"), "Welcome to Tilebreak")
        button("tutorial.next").tap()
        waitForLabel(text("tutorial.title"), "Tap to match")
        button("tutorial.skip").tap()
        waitFor(text("pause.title"))
        XCTAssertEqual(hudLeft, 4, "the tutorial never touches the real board")
    }

    func testRestartDealsAFreshBoardOnTheSameLayout() {
        resumeNearlyClear()
        pause()
        button("pause.restart").tap()
        waitForGone(text("pause.title"))
        waitForLabel(hud("left"), "24")
        waitForLabel(hud("score"), "0")
        waitForLabel(hud("combo"), "—")
        XCTAssertEqual(tiles.count, 24)
    }

    func testQuitSavesTheGameAndResumeRestoresIt() {
        resumeNearlyClear()
        tapTile(1)
        tapTile(2)
        waitForLabel(hud("left"), "2")
        let score = hud("score").label

        pause()
        button("pause.quit").tap()
        waitFor(button("home.resume"))
        XCTAssertTrue(button("home.newGame").exists)

        button("home.resume").tap()
        waitForGame(left: 2)
        waitForLabel(hud("score"), score)
        XCTAssertFalse(tile(1).exists)
        XCTAssertTrue(tile(3).exists)
        XCTAssertTrue(tile(4).exists)
    }
}
