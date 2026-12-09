import XCTest
@testable import Tilebreak

/// Crafted peer input must never trap the app (security audit 2026-12).
final class CrossPlayHostileInputTests: XCTestCase {
    func testHugeDoubleInWireMessageDoesNotCrash() throws {
        let json = #"{"k":"tb-try","op":"match","a":1e300,"b":-1e300}"#
        let m = try JSONDecoder().decode(TilebreakMsg.self, from: Data(json.utf8))
        XCTAssertEqual(m, .tryOp(op: "match", id: nil, a: nil, b: nil))
    }

    func testIntegralDoubleStillAccepted() throws {
        let json = #"{"k":"tb-try","op":"match","a":3.0,"b":4}"#
        let m = try JSONDecoder().decode(TilebreakMsg.self, from: Data(json.utf8))
        XCTAssertEqual(m, .tryOp(op: "match", id: nil, a: 3, b: 4))
    }

    func testRestoreWithNegativeLastMatchMsDoesNotCrash() throws {
        var g = try XCTUnwrap(SeededGame(seed: 7, layout: LayoutCatalog.layout(for: .garden), rules: .american))
        let json = g.stateJSON().replacingOccurrences(of: "\"last_match_ms\":0", with: "\"last_match_ms\":-5")
        XCTAssertTrue(g.restore(json: json))
    }
}
