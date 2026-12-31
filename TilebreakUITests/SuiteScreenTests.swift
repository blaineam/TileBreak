import StoreKitTest
import XCTest

/// The paywall against local StoreKit products (Tilebreak.storekit), as a new
/// free player meets it. The full-screen shots double as review screenshots.
final class SuiteScreenTests: TilebreakUITestCase {
    private var session: SKTestSession!
    private let base = "com.blainemiller.Tilebreak."
    private let packs = ["zen", "ocean", "cosmos", "forest", "castle", "neon",
                         "desert", "arctic", "carnival", "pirate", "dino", "pixel"]

    override func setUp() async throws {
        try await super.setUp()
        session = try SKTestSession(configurationFileNamed: "Tilebreak")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
    }

    override func tearDown() async throws {
        session?.clearTransactions()
        session = nil
        try await super.tearDown()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchFree(route: String? = nil, settings: [String: String] = [:]) {
        launch(route: route, settings: settings, extraArgs: ["-UITestAccess", "free"])
    }

    /// Scrolls the page until `element` can be tapped, clear of the buying panel pinned to the bottom of a phone's
    /// screen: a tile whose top edge peeks out counts as hittable, but a tap on its middle would land on the panel.
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<14 where !(element.exists && element.isHittable && !isUnderPanel(element)) { app.swipeUp(velocity: .slow) }
        return waitFor(element)
    }

    private func isUnderPanel(_ element: XCUIElement) -> Bool {
        let buy = button("SuiteShowcaseBuy")
        guard buy.exists else { return false }
        let bar = buy.frame, frame = element.frame
        // On a wide screen the panel is a column beside the page.
        guard frame.minX < bar.maxX, bar.minX < frame.maxX else { return false }
        let offer = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'SuiteOffer.'")).firstMatch
        let top = min(bar.minY, offer.exists ? offer.frame.minY : bar.minY)
        return frame.midY > top - 12
    }

    /// Reveals a pack and selects it. A tap that lands while the page is still
    /// coasting only stops it, so tap again until the tile reads as selected.
    private func choose(_ pack: String) {
        let tile = reveal(element("SuitePack.\(base)pack.\(pack)"))
        for _ in 0..<3 where !tile.isSelected {
            tile.tap()
            _ = XCTWaiter.wait(for: [expectation(for: NSPredicate(format: "isSelected == true"),
                                                 evaluatedWith: tile)], timeout: 3)
        }
        XCTAssertTrue(tile.isSelected, pack)
    }

    private func openPaywall() {
        waitForHome()
        waitFor(button("SuitePlansButton"), timeout: 30).tap()
        waitFor(text("SuiteShowcaseHeadline"))
    }

    private func waitForPrice(_ price: String) {
        let buy = waitFor(button("SuiteShowcaseBuy"), timeout: 30)
        let priced = expectation(for: NSPredicate(format: "label CONTAINS %@", price), evaluatedWith: buy)
        wait(for: [priced], timeout: 30)
    }

    /// The two free themes are the only ones a player who has bought nothing
    /// sees the gem tile in; the shots are for checking it against each.
    func testHomeShowsTheGemInEveryFreeTheme() {
        for theme in ["ivory", "jade"] {
            launchFree(settings: ["theme": theme])
            waitForHome()
            waitFor(button("SuitePlansButton"), timeout: 30)
            shot("home-gem-\(theme)")
            app.terminate()
        }
    }

    func testPaywallShowsEveryPurchaseAndPlan() {
        launchFree()
        openPaywall()
        waitForPrice("4.99")
        XCTAssertTrue(element("SuiteOffer.\(base)fullgame").exists)
        XCTAssertTrue(element("SuiteOffer.\(base)collection").label.contains("14.99"))
        XCTAssertTrue(button("SuiteShowcaseRestore").exists)
        XCTAssertTrue(app.links["SuiteShowcaseTerms"].exists && app.links["SuiteShowcasePrivacy"].exists)
        XCTAssertTrue(button("SuiteRedeemOfferCode").exists)
        shot("\(base)fullgame")

        element("SuiteOffer.\(base)collection").tap()
        waitForPrice("14.99")
        shot("\(base)collection")

        print("PROBE early", element("SuiteBundle.playerWon").exists); for pack in packs.prefix(2) {
            choose(pack)
            waitForPrice("1.99")
            shot("\(base)pack.\(pack)")
        }

        for i in 0..<20 { print("PROBE \(i)", element("SuiteBundle.playerWon").exists, element("SuiteBundle.ultimate").exists); app.swipeUp(); sleep(2) }
        print("PROBE TREE", app.debugDescription)
        reveal(element("SuiteBundle.playerWon")).tap()
        for (id, price) in [("playerwon.monthly", "5.99"), ("playerwon.yearly", "49.99")] {
            let plan = element("SuiteOffer.\(base)suite.\(id)")
            XCTAssertTrue(plan.waitForExistence(timeout: 30), id)
            XCTAssertTrue(plan.label.contains(price), "\(id): \(plan.label)")
            plan.tap()
            XCTAssertTrue(text("SuiteRenewalLine").label.contains(price), text("SuiteRenewalLine").label)
            shot("\(base)suite.\(id)")
        }
        XCTAssertTrue(text("SuiteRenewalLine").label.contains("7"), "the trial is stated beside the price")
        button("SuiteShowcaseBack").tap()
        waitForPrice("4.99")

        reveal(element("SuiteBundle.ultimate")).tap()
        for (id, price) in [("ultimate.monthly", "17.99"), ("ultimate.yearly", "149.99"), ("ultimate.lifetime", "499.99")] {
            let plan = element("SuiteOffer.\(base)suite.\(id)")
            XCTAssertTrue(plan.waitForExistence(timeout: 30), id)
            XCTAssertTrue(plan.label.contains(price), "\(id): \(plan.label)")
            plan.tap()
            shot("\(base)suite.\(id)")
        }
    }

    func testBuyingTheFullGameOpensItAndOnePackOfChoice() {
        launchFree()
        openPaywall()
        waitForPrice("4.99")
        button("SuiteShowcaseBuy").tap()
        waitFor(element("SuiteShowcaseFreePickNote"), timeout: 30)
        choose("zen")
        waitFor(button("SuiteShowcaseFreePick")).tap()
        waitFor(app.buttons["SuiteShowcaseFreePickConfirm"].firstMatch).tap()
        waitForGone(element("SuiteShowcaseFreePickNote"))
        button("SuiteShowcaseClose").tap()
        waitForHome()
        shot("home-gem-owned")
        button("home.settings").tap()
        waitFor(button("settings.theme.pack.zen"))
        XCTAssertFalse(element("settings.theme.pack.ocean").exists)
        button("settings.theme.cyber").tap()
        waitForSelected(button("settings.theme.cyber"))
    }

    func testBuyingOnePackLeavesTheRestLocked() {
        launchFree()
        openPaywall()
        choose("arctic")
        waitForPrice("1.99")
        button("SuiteShowcaseBuy").tap()
        waitFor(element("SuiteOffer.\(base)fullgame"), timeout: 30)
        button("SuiteShowcaseClose").tap()
        button("home.settings").tap()
        waitFor(button("settings.theme.pack.arctic"))
        XCTAssertEqual(button("settings.theme.cyber").value as? String, "Locked")
    }

    func testBuyingTheCollectionOpensEverything() {
        launchFree()
        openPaywall()
        waitForPrice("4.99")
        element("SuiteOffer.\(base)collection").tap()
        waitForPrice("14.99")
        button("SuiteShowcaseBuy").tap()
        // The collection closes the paywall by itself.
        waitForGone(text("SuiteShowcaseHeadline"))
        waitForHome()
        button("home.settings").tap()
        waitFor(button("settings.theme.pack.zen"))
        XCTAssertTrue(element("settings.theme.pack.pixel").exists)
        XCTAssertNotEqual(button("settings.theme.cyber").value as? String, "Locked")
    }

    /// Purchases made before this install are there on launch, and restore
    /// keeps them without saying nothing was found.
    func testEarlierPurchasesComeBack() async throws {
        _ = try await session.buyProduct(identifier: "\(base)fullgame")
        _ = try await session.buyProduct(identifier: "\(base)pack.ocean")
        launchFree()
        waitForHome()
        let packs = waitFor(button("SuitePlansButton"))
        packs.tap()
        waitFor(button("SuiteShowcaseRestore"), timeout: 30).tap()
        XCTAssertFalse(app.staticTexts["No earlier purchase was found for this Apple Account."]
            .waitForExistence(timeout: 5))
        button("SuiteShowcaseClose").tap()
        button("home.settings").tap()
        waitFor(button("settings.theme.pack.ocean"))
        XCTAssertFalse(element("settings.theme.pack.zen").exists)
    }

    func testLockedThingsOpenThePaywallAndStayUnchosen() {
        launchFree(route: "settings")
        waitFor(app.navigationBars["Settings"])
        let cyber = waitFor(button("settings.theme.cyber"))
        cyber.tap()
        waitFor(text("SuiteShowcaseHeadline"))
        button("SuiteShowcaseClose").tap()
        waitFor(button("settings.theme.ivory"))
        XCTAssertTrue(button("settings.theme.ivory").isSelected)
        XCTAssertFalse(cyber.isSelected)

        button("settings.layout").tap()
        waitFor(app.buttons["Domino"]).tap()
        waitFor(text("SuiteShowcaseHeadline"))
        button("SuiteShowcaseClose").tap()
        XCTAssertFalse(waitFor(button("settings.layout")).label.contains("Domino"))

        let faces = app.segmentedControls["settings.faceSet"]
        reveal(faces.buttons["🔒 Animals"]).tap()
        waitFor(text("SuiteShowcaseHeadline"))
        button("SuiteShowcaseClose").tap()
        XCTAssertTrue(faces.buttons["Classic"].isSelected)
    }

    func testFreePlayerPlaysTheFreeBoards() {
        // A paid board saved as the choice plays the free Arcade board instead.
        launchFree(settings: ["arcadeLayout": "pebble"])
        waitForHome()
        button("home.play").tap()
        waitForGame(left: 72)
    }
}
