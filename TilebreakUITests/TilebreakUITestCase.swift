import XCTest

/// Store fixtures the app writes into its temporary store under
/// `-UITestMode` (mirrors `UITestMode.Fixture` in the app).
enum Fixture: String {
    /// Fresh install: no saved game, no scores, no achievements.
    case empty
    /// High-score tables (Pebble: 7480 / 6300 / 5120) + 5 of 19 achievements.
    case scores
    /// A Pebble game in progress with 22 tiles left.
    case savedGame
    /// A Pebble game with two free pairs left: tiles 1+2 (dots 5) and
    /// 3+4 (bamboo 3).
    case nearlyClear
    /// A Garden game whose last pair is stacked — restores dead-ended.
    case deadEnd
}

/// Shared launch + query helpers. Every test launches a fresh app in
/// `-UITestMode`: a throwaway store and settings, Arcade on the 24-tile
/// Pebble board, sound/music/haptics off, no Game Center, no review prompt.
@MainActor
class TilebreakUITestCase: XCTestCase {
    var app: XCUIApplication!

    /// Generous because the shared CI Mac is often heavily loaded.
    let timeout: TimeInterval = 15

    override func setUp() async throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() async throws {
        app?.terminate()
        app = nil
        XCUIDevice.shared.orientation = .portrait
    }

    @discardableResult
    func launch(fixture: Fixture = .empty,
                tutorialSeen: Bool = true,
                route: String? = nil,
                settings: [String: String] = [:],
                extraArgs: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-UITestMode", "-UITestFixture", fixture.rawValue,
                    "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                    "-tilebreak.tutorialSeen", tutorialSeen ? "YES" : "NO"]
        for (key, value) in settings.sorted(by: { $0.key < $1.key }) {
            args += ["-tilebreak.\(key)", value]
        }
        if let route { args += ["-TilebreakLaunchRoute", route] }
        args += extraArgs
        app.launchArguments = args
        app.launch()
        self.app = app
        return app
    }

    // MARK: Queries

    func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id]
    }

    func button(_ id: String) -> XCUIElement { app.buttons[id] }
    func text(_ id: String) -> XCUIElement { app.staticTexts[id] }

    @discardableResult
    func waitFor(_ element: XCUIElement, timeout: TimeInterval? = nil,
                 file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        // Check once right away: waitForExistence's first poll comes ~1 s
        // in, which adds up to minutes over the suite.
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: timeout ?? self.timeout),
                      "\(element) never appeared", file: file, line: line)
        return element
    }

    func waitForGone(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        if !element.exists { return }
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: timeout), .completed,
                       "\(element) never went away", file: file, line: line)
    }

    /// Waits until `element.label` equals `label`.
    func waitForLabel(_ element: XCUIElement, _ label: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        if element.label == label { return }
        let match = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        let result = XCTWaiter.wait(for: [match], timeout: timeout)
        XCTAssertEqual(result, .completed,
                       "\(element.identifier) label is '\(element.label)', expected '\(label)'",
                       file: file, line: line)
    }

    /// Waits until `element.value` (as a string) equals `value`.
    func waitForValue(_ element: XCUIElement, _ value: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        if element.value as? String == value { return }
        let match = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: element)
        let result = XCTWaiter.wait(for: [match], timeout: timeout)
        XCTAssertEqual(result, .completed,
                       "\(element.identifier) value is '\(String(describing: element.value))', expected '\(value)'",
                       file: file, line: line)
    }

    func waitForSelected(_ element: XCUIElement, _ selected: Bool = true,
                         file: StaticString = #filePath, line: UInt = #line) {
        waitFor(element, file: file, line: line)
        if element.isSelected == selected { return }
        let match = expectation(for: NSPredicate(format: "isSelected == %@", NSNumber(value: selected)),
                                evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [match], timeout: timeout), .completed,
                       "\(element.identifier) isSelected != \(selected)", file: file, line: line)
    }

    // MARK: Navigation

    /// Taps the navigation bar's back button.
    func goBack(file: StaticString = #filePath, line: UInt = #line) {
        let back = app.navigationBars.buttons.element(boundBy: 0)
        waitFor(back, file: file, line: line).tap()
    }

    func waitForHome(file: StaticString = #filePath, line: UInt = #line) {
        waitFor(button("home.settings"), file: file, line: line)
    }

    // MARK: Game

    func hud(_ name: String) -> XCUIElement { text("hud.\(name)") }

    var hudLeft: Int { Int(hud("left").label) ?? -1 }
    var hudScore: Int { Int(hud("score").label) ?? -1 }

    /// Waits for the game screen with its board bridged.
    func waitForGame(left: Int? = nil, file: StaticString = #filePath, line: UInt = #line) {
        waitFor(hud("left"), file: file, line: line)
        if let left { waitForLabel(hud("left"), "\(left)", file: file, line: line) }
        waitFor(tiles.firstMatch, file: file, line: line)
    }

    /// Every bridged tile element.
    var tiles: XCUIElementQuery {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'tile.'"))
    }

    func tile(_ id: Int) -> XCUIElement { element("tile.\(id)") }

    /// Tiles whose bridged value contains `state` ("free", "hinted", "selected").
    func tiles(with state: String) -> XCUIElementQuery {
        tiles.matching(NSPredicate(format: "value CONTAINS %@", state))
    }

    /// Taps a tile through the real SpriteKit touch path (the bridge
    /// element itself takes no touches).
    func tap(tile element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func tapTile(_ id: Int, file: StaticString = #filePath, line: UInt = #line) {
        tap(tile: waitFor(tile(id), file: file, line: line))
    }

    /// American rules: any flower matches any flower, any season any
    /// season; everything else matches only its identical twin.
    func matchKey(_ tile: XCUIElement) -> String {
        let label = tile.label
        for group in ["flowers", "seasons"] where label.hasPrefix(group) { return group }
        return label
    }

    /// Two identifiers of hinted tiles after tapping Hint.
    func hintedPair(file: StaticString = #filePath, line: UInt = #line) -> (String, String) {
        let hinted = tiles(with: "hinted")
        if hinted.count == 2 {
            let ids = hinted.allElementsBoundByIndex.map(\.identifier)
            return (ids[0], ids[1])
        }
        let two = expectation(for: NSPredicate(format: "count == 2"), evaluatedWith: hinted)
        XCTAssertEqual(XCTWaiter.wait(for: [two], timeout: timeout), .completed,
                       "hint never highlighted two tiles", file: file, line: line)
        let ids = hinted.allElementsBoundByIndex.map(\.identifier)
        return (ids[0], ids[1])
    }

    func pause(file: StaticString = #filePath, line: UInt = #line) {
        waitFor(button("control.pause"), file: file, line: line).tap()
        waitFor(text("pause.title"), file: file, line: line)
    }
}
