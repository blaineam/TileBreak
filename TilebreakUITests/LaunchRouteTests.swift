import XCTest

/// Guards the screenshot rig's contract: `-TilebreakLaunchRoute <scene>`
/// lands straight on each screen (Tools/capture_screenshots.sh).
final class LaunchRouteTests: TilebreakUITestCase {

    func testEveryLaunchRouteLandsOnItsScreen() {
        launch(route: "home")
        waitFor(button("home.play"))
        app.terminate()

        launch(route: "game")
        waitForGame(left: 24)
        app.terminate()

        launch(route: "settings")
        waitFor(app.navigationBars["Settings"])
        app.terminate()

        launch(route: "scores")
        waitFor(app.navigationBars["High scores"])
        app.terminate()

        launch(route: "achievements")
        waitFor(app.navigationBars["Achievements"])
        app.terminate()

        launch(route: "tutorial")
        waitForLabel(text("tutorial.title"), "Welcome to Tilebreak")
    }
}
