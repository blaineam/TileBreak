import XCTest
import UIKit

/// iPad only: the iPhone app is portrait-only, the iPad app rotates.
final class IPadTests: TilebreakUITestCase {

    override func setUp() async throws {
        try await super.setUp()
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "iPad-only (rotation)")
    }

    func testGameSurvivesRotationAndStaysPlayable() {
        launch(fixture: .nearlyClear)
        waitFor(button("home.resume")).tap()
        waitForGame(left: 4)
        tapTile(1)
        waitForValue(tile(1), "free, selected")
        let portraitFrame = tile(1).frame

        XCUIDevice.shared.orientation = .landscapeLeft
        // The board rebuilds for the new size: the tile moves, and the
        // selection and the HUD survive the rebuild.
        let moved = expectation(for: NSPredicate { [tile = tile(1)] _, _ in
            MainActor.assumeIsolated { tile.exists && tile.frame != portraitFrame }
        }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: timeout), .completed)
        waitForValue(tile(1), "free, selected")
        XCTAssertEqual(hudLeft, 4)
        XCTAssertGreaterThan(app.windows.firstMatch.frame.width, app.windows.firstMatch.frame.height)

        tapTile(2)
        waitForLabel(hud("left"), "2")

        XCUIDevice.shared.orientation = .portrait
        waitForLabel(hud("left"), "2")
        tapTile(3)
        tapTile(4)
        waitForLabel(text("end.title"), "Cleared!")
    }

    func testHomeAndSettingsWorkInLandscape() {
        XCUIDevice.shared.orientation = .landscapeRight
        launch()
        waitForHome()
        for id in ["home.play", "home.scores", "home.goals", "home.howTo", "home.settings"] {
            XCTAssertTrue(button(id).isHittable, "\(id) not hittable in landscape")
        }
        button("home.settings").tap()
        let classic = app.segmentedControls["settings.mode"].buttons["Classic"]
        waitFor(classic).tap()
        waitForLabel(text("settings.layoutCount"), "144 tiles")
        goBack()
        waitForSelected(button("home.mode.classic"))
    }
}
