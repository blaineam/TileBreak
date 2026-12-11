import XCTest

final class SettingsTests: TilebreakUITestCase {

    private func openSettings() {
        launch(route: "settings")
        waitFor(app.navigationBars["Settings"])
    }

    /// Taps a Form toggle's switch itself (the row label doesn't toggle).
    private func flip(_ toggle: XCUIElement) {
        let inner = toggle.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
    }

    private func segment(_ picker: String, _ title: String) -> XCUIElement {
        app.segmentedControls[picker].buttons[title]
    }

    func testModeSegmentSwitchesTheLayoutChoices() {
        openSettings()
        waitFor(segment("settings.mode", "Arcade"))
        XCTAssertTrue(segment("settings.mode", "Arcade").isSelected)
        waitForLabel(text("settings.layoutCount"), "24 tiles")
        XCTAssertTrue(button("settings.layout").label.contains("Pebble"), button("settings.layout").label)

        segment("settings.mode", "Classic").tap()
        waitForSelected(segment("settings.mode", "Classic"))
        waitForLabel(text("settings.modeSubtitle"), "The full 144-tile board")
        waitForLabel(text("settings.layoutCount"), "144 tiles")
        XCTAssertTrue(button("settings.layout").label.contains("Garden"), button("settings.layout").label)
    }

    func testLayoutMenuSelectsAShapeAndRandom() {
        openSettings()
        waitFor(button("settings.layout")).tap()
        waitFor(app.buttons["Domino"]).tap()
        waitForLabel(text("settings.layoutCount"), "28 tiles")
        waitForLabel(text("settings.layoutNote"), "Switching starts a fresh game with the new shape.")

        button("settings.layout").tap()
        waitFor(app.buttons["Random"]).tap()
        waitForLabel(text("settings.layoutNote"), "A new shape is chosen each game.")
        XCTAssertTrue(text("settings.layoutCount").label.hasPrefix("24–"), text("settings.layoutCount").label)
    }

    func testMatchingRulesSegment() {
        openSettings()
        waitForLabel(text("settings.rulesSubtitle"), "Flowers ↔ flowers, seasons ↔ seasons")
        segment("settings.rules", "Strict").tap()
        waitForLabel(text("settings.rulesSubtitle"), "Identical tiles only")
        segment("settings.rules", "American").tap()
        waitForLabel(text("settings.rulesSubtitle"), "Flowers ↔ flowers, seasons ↔ seasons")
    }

    func testThemeSwatchesAndMenuSelectATheme() {
        openSettings()
        let ivory = waitFor(button("settings.theme.ivory"))
        XCTAssertTrue(ivory.isSelected)
        let swatches = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settings.theme.'"))
        XCTAssertGreaterThan(swatches.count, 2)
        let other = swatches.allElementsBoundByIndex.first { $0.identifier != "settings.theme.ivory" }!
        other.tap()
        waitForSelected(other)
        XCTAssertFalse(ivory.isSelected)
        XCTAssertTrue(button("settings.themePicker").label.contains(other.label),
                      "menu shows \(button("settings.themePicker").label), swatch \(other.label)")

        button("settings.themePicker").tap()
        // The menu's item, not the swatch that shares its label.
        let item = app.buttons.matching(NSPredicate(
            format: "label == 'Ivory' AND NOT (identifier BEGINSWITH 'settings.')")).firstMatch
        waitFor(item).tap()
        waitForSelected(ivory)
    }

    func testFaceSetSegmentChangesTheDescription() {
        openSettings()
        let picker = app.segmentedControls["settings.faceSet"]
        scrollTo(picker)
        let subtitle = text("settings.faceSetSubtitle").label
        let buttons = picker.buttons.allElementsBoundByIndex
        XCTAssertGreaterThan(buttons.count, 1)
        XCTAssertTrue(buttons[0].isSelected)
        buttons[1].tap()
        waitForSelected(buttons[1])
        XCTAssertNotEqual(text("settings.faceSetSubtitle").label, subtitle)
        buttons[0].tap()
        waitForLabel(text("settings.faceSetSubtitle"), subtitle)
    }

    func testFeedbackTogglesAndTestSound() {
        openSettings()
        let sfx = app.switches["settings.sfx"]
        scrollTo(sfx)
        XCTAssertEqual(sfx.value as? String, "0")
        XCTAssertFalse(button("settings.testSound").isEnabled, "no test sound while sound is off")

        flip(sfx)
        waitForValue(sfx, "1")
        XCTAssertTrue(button("settings.testSound").isEnabled)
        button("settings.testSound").tap()

        let haptics = app.switches["settings.haptics"]
        flip(haptics)
        waitForValue(haptics, "1")

        let music = app.switches["settings.music"]
        flip(music)
        waitForValue(music, "1")
        flip(music)
        waitForValue(music, "0")
    }

    func testPrivacyAndAboutRows() {
        openSettings()
        for label in ["No ads", "No tracking", "No accounts required", "Plays fully offline"] {
            let row = app.staticTexts[label]
            scrollTo(row)
        }
        let version = app.staticTexts["Version"]
        scrollTo(version)
        XCTAssertTrue(app.staticTexts["My Other Apps"].exists || app.buttons["My Other Apps"].exists)
    }

    func testSettingsChangeAppliesToTheNextGame() {
        launch()
        waitFor(button("home.settings")).tap()
        waitFor(segment("settings.mode", "Classic")).tap()
        waitForLabel(text("settings.layoutCount"), "144 tiles")
        goBack()
        waitFor(button("home.mode.classic"))
        waitForSelected(button("home.mode.classic"))
        button("home.play").tap()
        waitForGame(left: 144)
    }
}

// MARK: - Collection (optional one-time pack)

extension SettingsTests {
    /// Free app: a paid theme opens the sheet; the note says it is optional; nothing changes.
    func testPaidThemeOpensTheCollectionSheetWhenFree() {
        launch(route: "settings", extraArgs: ["-TilebreakUITestFree", "1"])
        waitFor(app.navigationBars["Settings"])
        waitFor(app.buttons["settings.theme.cyber"]).tap()
        waitFor(app.staticTexts["CollectionTitle"])
        XCTAssertTrue(app.staticTexts["CollectionSupportNote"].exists)
        XCTAssertTrue(app.staticTexts["CollectionSupportNote"].label.contains("completely optional"))
        XCTAssertTrue(app.buttons["CollectionRestoreButton"].exists)
        app.buttons["CollectionDoneButton"].tap()
        waitFor(app.navigationBars["Settings"])
    }

    func testFreeThemeNeverOpensTheSheetWhenFree() {
        launch(route: "settings", extraArgs: ["-TilebreakUITestFree", "1"])
        waitFor(app.navigationBars["Settings"])
        waitFor(app.buttons["settings.theme.jade"]).tap()
        XCTAssertFalse(app.staticTexts["CollectionTitle"].waitForExistence(timeout: 2))
    }

    func testHermeticModeRunsUnlocked() {
        launch(route: "settings")
        waitFor(app.navigationBars["Settings"])
        waitFor(app.buttons["settings.theme.cyber"]).tap()
        XCTAssertFalse(app.staticTexts["CollectionTitle"].waitForExistence(timeout: 2))
    }
}
