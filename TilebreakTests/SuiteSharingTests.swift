import MillerSuite
import XCTest
@testable import Tilebreak

/// Tilebreak looks for a shared plan where the other Miller apps put it.
final class SuiteSharingTests: XCTestCase {
    func testTheAppNamesTheSharedPlaces() throws {
        let ids = try XCTUnwrap(SuiteSharing.identifiers, "Info.plist MillerSuiteIdentifier")
        XCTAssertEqual(ids.keychainGroup, "com.blainemiller.suite")
        XCTAssertEqual(ids.keychainService, "com.blainemiller.suite.entitlement")
        XCTAssertEqual(ids.legacyKeychainGroup, "com.blainemiller.suite.entitlement")
        XCTAssertEqual(ids.cloudContainer, "iCloud.com.blainemiller.suite")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: SuiteSharing.cloudInfoKey) as? Bool, true)
    }

    func testTheEntitlementsMatch() throws {
        let data = try Data(contentsOf: SourceFile.url("Tilebreak/Resources/Tilebreak.entitlements"))
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["keychain-access-groups"] as? [String],
                       ["$(AppIdentifierPrefix)$(CFBundleIdentifier)",
                        "$(AppIdentifierPrefix)com.blainemiller.suite",
                        "$(AppIdentifierPrefix)com.blainemiller.suite.entitlement"])
        XCTAssertEqual(plist["com.apple.developer.icloud-container-identifiers"] as? [String],
                       ["iCloud.com.blainemiller.suite"])
        XCTAssertEqual(plist["com.apple.developer.icloud-services"] as? [String], ["CloudKit"])
    }
}
