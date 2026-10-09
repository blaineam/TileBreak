import XCTest

final class AchievementsTests: TilebreakUITestCase {

    func testNothingUnlockedOnAFreshInstall() {
        launch(route: "achievements")
        waitForLabel(element("achievements.progress"), "0 of 19 achievements unlocked")
        XCTAssertTrue(element("achievement.firstClear").label.hasSuffix("Locked."))
    }

    func testProgressHeaderAndRowStates() {
        launch(fixture: .scores, route: "achievements")
        waitForLabel(element("achievements.progress"), "5 of 19 achievements unlocked")
        for id in ["firstClear", "arcadeSprint", "combo8"] {
            let row = element("achievement.\(id)")
            XCTAssertTrue(row.label.hasSuffix("Unlocked."), "\(id): \(row.label)")
        }
        let locked = element("achievement.fiftyClears")
        XCTAssertTrue(locked.label.hasSuffix("Locked."), locked.label)
        XCTAssertTrue(element("achievement.firstClear").label.hasPrefix("First Light."))
        // Locked rows still describe their goal.
        XCTAssertGreaterThan(locked.label.count, "Devoted. Locked.".count)
        // Every catalog entry is listed (scrolling to the last one).
        let last = element("achievement.comebackClear")
        scrollTo(last)
    }
}
