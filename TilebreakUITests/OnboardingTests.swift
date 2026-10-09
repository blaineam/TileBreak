import XCTest

final class OnboardingTests: TilebreakUITestCase {

    private let titles = [
        "Welcome to Tilebreak", "Tap to match", "Only free tiles",
        "Build combos", "Flowers and seasons", "Tools cost score",
    ]

    func testFirstPlayRoutesThroughTheTutorialThenStartsTheGame() {
        launch(tutorialSeen: false)
        waitFor(button("home.play")).tap()

        for (index, title) in titles.enumerated() {
            waitForLabel(text("tutorial.title"), title)
            let next = button("tutorial.next")
            if index == titles.count - 1 {
                XCTAssertTrue(next.label.contains("Start playing"), next.label)
            } else {
                XCTAssertTrue(next.label.contains("Next"), next.label)
            }
            next.tap()
        }
        waitForGame(left: 24)

        // Seen once: the next Play goes straight to the board.
        pause()
        button("pause.quit").tap()
        waitFor(button("home.play")).tap()
        waitForGame(left: 24)
        XCTAssertFalse(text("tutorial.title").exists)
    }

    func testSkippingTheFirstRunTutorialStillStartsTheGame() {
        launch(tutorialSeen: false)
        waitFor(button("home.play")).tap()
        waitFor(button("tutorial.skip")).tap()
        waitForGame(left: 24)
    }

    func testHowToCanBeSkippedBackToHome() {
        launch()
        waitFor(button("home.howTo")).tap()
        waitForLabel(text("tutorial.title"), titles[0])
        button("tutorial.next").tap()
        waitForLabel(text("tutorial.title"), titles[1])
        button("tutorial.skip").tap()
        waitForHome()
        XCTAssertTrue(button("home.play").exists)
    }

    func testSettingsShowTutorialReturnsToSettings() {
        launch(route: "settings")
        let show = button("settings.showTutorial")
        scrollTo(show)
        show.tap()
        waitForLabel(text("tutorial.title"), titles[0])
        button("tutorial.skip").tap()
        waitFor(app.navigationBars["Settings"])
    }
}

extension TilebreakUITestCase {
    /// Scrolls the first scroll view / table until `element` is hittable.
    func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let container = app.collectionViews.firstMatch.exists
            ? app.collectionViews.firstMatch : app.scrollViews.firstMatch
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            container.swipeUp()
        }
        XCTAssertTrue(element.isHittable, "\(element) not reachable by scrolling",
                      file: file, line: line)
    }

    func scrollUpTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let container = app.collectionViews.firstMatch.exists
            ? app.collectionViews.firstMatch : app.scrollViews.firstMatch
        for _ in 0..<12 where !(element.exists && element.isHittable) {
            container.swipeDown()
        }
        XCTAssertTrue(element.isHittable, "\(element) not reachable by scrolling",
                      file: file, line: line)
    }
}
