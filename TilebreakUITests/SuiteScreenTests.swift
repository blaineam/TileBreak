import StoreKitTest
import XCTest

/// The plans screen and the pack store against local StoreKit products
/// (Tilebreak.storekit). The full-screen shots double as review screenshots.
final class SuiteScreenTests: TilebreakUITestCase {
    private var session: SKTestSession!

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

    /// Scrolls up until `element` can be tapped.
    private func reveal(_ element: XCUIElement) -> XCUIElement {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        return waitFor(element)
    }

    func testSuiteScreenShowsAllPlans() {
        // The free pick is already used, so the pack shows its price.
        launch(settings: ["freePackClaim": "zen"])
        waitForHome()
        waitFor(button("home.packs"), timeout: 30).tap()
        waitFor(text("CollectionTitle"))

        reveal(button("CollectionCard.arctic")).tap()
        let buy = button("CollectionBuy.arctic")
        for _ in 0..<8 where !(buy.exists && buy.isHittable) { app.swipeDown() }
        waitFor(buy)
        let priced = expectation(for: NSPredicate(format: "label CONTAINS '1.99'"), evaluatedWith: buy)
        wait(for: [priced], timeout: 30)
        shot("pack-screen")

        reveal(button("CollectionPlansButton")).tap()
        waitFor(text("SuiteTitle"))
        let base = "SuitePlan.com.blainemiller.Tilebreak.suite."
        for (id, price) in [("playerwon.monthly", "5.99"), ("playerwon.yearly", "49.99"),
                            ("ultimate.monthly", "17.99"), ("ultimate.yearly", "149.99"),
                            ("ultimate.lifetime", "499.99")] {
            let plan = element(base + id)
            XCTAssertTrue(plan.waitForExistence(timeout: 30), id)
            XCTAssertTrue(plan.label.contains(price), "\(id): \(plan.label)")
        }
        XCTAssertTrue(text("SuiteRenewalLine").label.contains("7"), "the trial is stated beside the price")
        XCTAssertTrue(button("SuiteRestoreButton").exists)
        XCTAssertTrue(button("SuiteRedeemOfferCode").exists)
        XCTAssertTrue(app.links["SuiteTermsLink"].exists && app.links["SuitePrivacyLink"].exists)
        shot("plans-screen")

        element(base + "ultimate.lifetime").tap()
        waitForGone(text("SuiteRenewalLine"))
        shot("plans-screen-lifetime")
    }
}
