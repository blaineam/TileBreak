import XCTest
@testable import Tilebreak

/// `GameSettings` persistence against an isolated UserDefaults suite.
///
/// `musicEnabled` and `themeId` are only ever *read* here (their raw
/// values are written straight into the suite): assigning them drives
/// `MusicEngine`, which the unit suite has no business starting.
@MainActor
final class GameSettingsTests: XCTestCase {

    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        try await super.setUp()
        suiteName = "GameSettingsTests-\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        try await super.tearDown()
    }

    func test_firstRunDefaults() {
        let s = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(s.rules, .american)
        XCTAssertTrue(s.hapticsEnabled)
        XCTAssertTrue(s.musicEnabled)
        XCTAssertTrue(s.sfxEnabled)
        XCTAssertEqual(s.themeId, .ivory)
        XCTAssertEqual(s.theme.id, .ivory)
        XCTAssertEqual(s.mode, .classic)
        XCTAssertEqual(s.layoutId, .garden)
        XCTAssertEqual(s.arcadeLayoutId, .arcadeRandom)
        XCTAssertEqual(s.faceSetId, .classic)
        XCTAssertEqual(s.faceSet.id, .classic)
        XCTAssertFalse(s.hasSeenTutorial)
        XCTAssertEqual(s.layout.id, .garden)
    }

    func test_everyChoiceSurvivesARelaunch() {
        let s = GameSettings(defaults: defaults, access: { .full })
        s.rules = .strict
        s.hapticsEnabled = false
        s.sfxEnabled = false
        s.mode = .arcade
        s.layoutId = .turtle
        s.arcadeLayoutId = .kite
        s.faceSetId = .animals
        s.hasSeenTutorial = true
        defaults.set(false, forKey: "tilebreak.music")
        defaults.set(Theme.ID.midnight.rawValue, forKey: "tilebreak.theme")

        let again = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(again.rules, .strict)
        XCTAssertFalse(again.hapticsEnabled)
        XCTAssertFalse(again.sfxEnabled)
        XCTAssertFalse(again.musicEnabled)
        XCTAssertEqual(again.themeId, .midnight)
        XCTAssertEqual(again.mode, .arcade)
        XCTAssertEqual(again.layoutId, .turtle)
        XCTAssertEqual(again.arcadeLayoutId, .kite)
        XCTAssertEqual(again.faceSetId, .animals)
        XCTAssertTrue(again.hasSeenTutorial)
        XCTAssertEqual(again.layout.id, .kite, "Arcade mode starts Arcade's layout")
    }

    func test_garbageStoredValues_fallBackToDefaults() {
        for key in ["tilebreak.rules", "tilebreak.theme", "tilebreak.layout",
                    "tilebreak.arcadeLayout", "tilebreak.mode", "tilebreak.faceSet"] {
            defaults.set("🙃 not-a-case", forKey: key)
        }
        let s = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(s.rules, .american)
        XCTAssertEqual(s.themeId, .ivory)
        XCTAssertEqual(s.layoutId, .garden)
        XCTAssertEqual(s.arcadeLayoutId, .arcadeRandom)
        XCTAssertEqual(s.mode, .classic)
        XCTAssertEqual(s.faceSetId, .classic)
    }

    func test_aLayoutIdInTheWrongModesSlot_isSanitized() {
        defaults.set(Layout.ID.blossom.rawValue, forKey: "tilebreak.layout")       // Arcade in Classic
        defaults.set(Layout.ID.turtle.rawValue, forKey: "tilebreak.arcadeLayout")  // Classic in Arcade
        let s = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(s.layoutId, .garden)
        XCTAssertEqual(s.arcadeLayoutId, .arcadeRandom)
        XCTAssertEqual(s.layout.mode, .classic)
    }

    func test_randomSelectorsAreValidInTheirOwnSlots() {
        defaults.set(Layout.ID.random.rawValue, forKey: "tilebreak.layout")
        defaults.set(Layout.ID.arcadeRandom.rawValue, forKey: "tilebreak.arcadeLayout")
        let s = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(s.layoutId, .random)
        XCTAssertEqual(s.arcadeLayoutId, .arcadeRandom)
        XCTAssertEqual(s.layout.mode, .classic, "Random resolves to a concrete Classic layout")
        s.mode = .arcade
        XCTAssertEqual(s.layout.mode, .arcade)
        XCTAssertNotEqual(s.layout.id, .arcadeRandom)
    }

    func test_activeLayoutId_readsAndWritesTheActiveModesSlot() {
        let s = GameSettings(defaults: defaults, access: { .full })
        s.activeLayoutId = .pyramid
        XCTAssertEqual(s.layoutId, .pyramid)
        XCTAssertEqual(s.arcadeLayoutId, .arcadeRandom, "Arcade's choice is untouched")

        s.mode = .arcade
        XCTAssertEqual(s.activeLayoutId, .arcadeRandom)
        s.activeLayoutId = .torii
        XCTAssertEqual(s.arcadeLayoutId, .torii)
        XCTAssertEqual(s.layoutId, .pyramid, "Classic's choice is untouched")

        let again = GameSettings(defaults: defaults, access: { .full })
        XCTAssertEqual(again.mode, .arcade)
        XCTAssertEqual(again.activeLayoutId, .torii)
        again.mode = .classic
        XCTAssertEqual(again.activeLayoutId, .pyramid)
    }

    func test_settingsDoNotLeakIntoStandardDefaults() {
        let s = GameSettings(defaults: defaults, access: { .full })
        s.faceSetId = .garden
        XCTAssertEqual(defaults.string(forKey: "tilebreak.faceSet"), "garden")
        // A fresh suite still reads the default — nothing global was touched.
        let other = UserDefaults(suiteName: suiteName + "-other")!
        defer { other.removePersistentDomain(forName: suiteName + "-other") }
        XCTAssertEqual(GameSettings(defaults: other, access: { .full }).faceSetId, .classic)
    }
}
