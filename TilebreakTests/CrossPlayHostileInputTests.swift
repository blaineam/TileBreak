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

    /// tb-prog from any peer: negative / absurd time, tile counts must clamp (UI widens them to UInt64).
    func testHostileProgressIsClamped() throws {
        let json = #"{"k":"tb-prog","r":-4,"s":-9,"m":-1,"w":true,"d":false,"t":-1}"#
        guard case .prog(let p) = try JSONDecoder().decode(TilebreakMsg.self, from: Data(json.utf8)) else {
            return XCTFail("not a prog")
        }
        XCTAssertEqual(p.time, 0); XCTAssertEqual(p.remaining, 0); XCTAssertEqual(p.matches, 0)
        let big = #"{"k":"tb-prog","r":1,"s":1,"m":1,"w":false,"d":false,"t":9000000000000000}"#
        guard case .prog(let q) = try JSONDecoder().decode(TilebreakMsg.self, from: Data(big.utf8)) else {
            return XCTFail("not a prog")
        }
        XCTAssertLessThanOrEqual(q.time, 1_000_000_000_000)
    }

    /// A snapshot whose history references a position the layout doesn't have is rejected untouched.
    func testRestoreRejectsOffLayoutHistoryPosition() throws {
        var g = try XCTUnwrap(SeededGame(seed: 7, layout: LayoutCatalog.layout(for: .garden), rules: .american))
        let before = g.stateJSON()
        let hist = #""history":[{"k":"match","first":[{"x":9999,"y":0,"z":0},{"id":1,"suit":"dots","rank":1}],"#
            + #""second":[{"x":0,"y":0,"z":0},{"id":2,"suit":"dots","rank":1}],"award":1}]"#
        let json = before.replacingOccurrences(of: #""history":[]"#, with: hist)
        XCTAssertNotEqual(json, before)
        XCTAssertFalse(g.restore(json: json))
        XCTAssertEqual(g.stateJSON(), before)
    }

    /// A damaged saved_game.json (huge / non-finite counters) must restore to sane values, not trap later.
    @MainActor func testRestoredSaveClampsHostileCounters() throws {
        let slots = LayoutCatalog.layout(for: .garden).positions
        let saved = SavedGame(layoutId: .garden, rulesRaw: MatchRules.american.rawValue, elapsedSeconds: 1e300,
                              score: Int.max, combo: Int.max, bestCombo: Int.max, matches: Int.min,
                              undosUsed: Int.max, hintsUsed: -1, shufflesUsed: 0,
                              tiles: [Tile(id: 1, suit: .dots, rank: 1).snapshot(at: slots[0]),
                                      Tile(id: 2, suit: .dots, rank: 1).snapshot(at: slots[1])])
        let g = try XCTUnwrap(GameState.restored(from: saved))
        XCTAssertLessThanOrEqual(g.elapsed, 360_001)
        XCTAssertLessThanOrEqual(g.score, 1_000_000_000_000)
        XCTAssertGreaterThanOrEqual(g.matches, 0)
    }
}
