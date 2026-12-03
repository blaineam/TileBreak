import XCTest
@testable import Tilebreak

/// Proves the cross-play engine reproduces, bit for bit, what the Rust core in
/// `Tether/crates/tilebreak-core` (and so the web guests) computes.
///
/// `Fixtures/tilebreak-golden.json` is a trimmed copy of that crate's golden
/// vectors (boards, solver answers, reshuffles, scripted games); regenerate it
/// from `Tether/tools/golden-tilebreak`. `Fixtures/crossplay-vectors.json` was
/// recorded from the WASM build the web page ships: the exact state JSON and
/// FNV hash after every scripted move, which is what lets an iOS host and a web
/// guest verify each other in shared-board co-op.
@MainActor
final class CrossPlayGoldenTests: XCTestCase {

    private func fixture(_ name: String, file: StaticString = #filePath) throws -> Any {
        let url = URL(fileURLWithPath: "\(file)").deletingLastPathComponent()
            .appendingPathComponent("Fixtures/\(name).json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url))
    }

    private func golden() throws -> [String: Any] { try XCTUnwrap(fixture("tilebreak-golden") as? [String: Any]) }
    private func layout(_ id: String) throws -> Layout {
        LayoutCatalog.layout(for: try XCTUnwrap(Layout.ID(rawValue: id)))
    }
    private func ids(_ b: Board) -> [Int] { b.tiles.sorted { canonicalLess($0.key, $1.key) }.map(\.value.id) }
    private func cells(_ b: Board) -> [[Int]] {
        b.tiles.sorted { canonicalLess($0.key, $1.key) }.map { [$0.key.x, $0.key.y, $0.key.z, $0.value.id] }
    }

    // MARK: RNG

    func test_rngMatchesGolden() throws {
        for v in try XCTUnwrap(golden()["rng"] as? [[String: Any]]) {
            let seed = try XCTUnwrap(UInt64(v["seed"] as! String))
            var r = SeededRNG(seed: seed)
            let expected = (v["u64"] as! [String]).map { UInt64($0)! }
            XCTAssertEqual((0..<expected.count).map { _ in r.next() }, expected, "seed \(seed)")
        }
        for v in try XCTUnwrap(golden()["shuffles"] as? [[String: Any]]) {
            var r = SeededRNG(seed: UInt64(v["seed"] as! String)!)
            var a = Array(0..<(v["n"] as! Int))
            SeededGen.shuffle(&a, &r)
            XCTAssertEqual(a, v["result"] as! [Int])
        }
    }

    // MARK: boards / solver

    func test_everyGoldenBoardIsReproduced() throws {
        let boards = try XCTUnwrap(golden()["boards"] as? [[String: Any]])
        XCTAssertEqual(boards.count, 552)
        for b in boards {
            let rules = try XCTUnwrap(MatchRules(rawValue: b["rules"] as! String))
            let lay = try layout(b["layout"] as! String)
            var r = SeededRNG(seed: UInt64(b["seed"] as! String)!)
            let made = SeededGen.makeBoard(lay, rules, &r)
            XCTAssertEqual(made != nil, b["ok"] as! Bool)
            if let made {
                XCTAssertEqual(ids(made), b["ids"] as! [Int], "\(lay.id) \(rules) seed \(b["seed"]!)")
            }
        }
    }

    func test_solverAnswersMatchGolden() throws {
        for v in try XCTUnwrap(golden()["solver"] as? [[String: Any]]) {
            let rules = MatchRules(rawValue: v["rules"] as! String)!
            var r = SeededRNG(seed: UInt64(v["seed"] as! String)!)
            let board = try XCTUnwrap(SeededGen.makeBoard(try layout(v["layout"] as! String), rules, &r))
            XCTAssertEqual(SeededSolver.freeSorted(board).map(\.tile.id), v["free"] as! [Int])
            XCTAssertEqual(SeededSolver.availablePairs(board, rules).count, v["pairs"] as! Int)
            XCTAssertEqual(SeededSolver.isDeadlocked(board, rules), v["deadlocked"] as! Bool)
            let sug = SeededSolver.suggest(board, rules).map { [$0.0.tile.id, $0.1.tile.id] }
            XCTAssertEqual(sug, v["suggest"] as? [Int], "\(v["layout"]!) \(v["seed"]!)")
        }
    }

    func test_reshufflesMatchGolden() throws {
        for v in try XCTUnwrap(golden()["reshuffles"] as? [[String: Any]]) {
            let rules = MatchRules(rawValue: v["rules"] as! String)!
            var r = SeededRNG(seed: UInt64(v["seed"] as! String)!)
            var board = try XCTUnwrap(SeededGen.makeBoard(try layout(v["layout"] as! String), rules, &r))
            for id in v["removed"] as! [Int] { board.remove(tileId: id) }
            let ok = SeededGen.reshuffle(&board, rules, &r)
            XCTAssertEqual(ok, v["ok"] as! Bool)
            XCTAssertEqual(cells(board), v["cells"] as! [[Int]], "\(v["layout"]!) \(v["seed"]!)")
        }
    }

    /// The deal is a pure function of (seed, layout, rules): that is the property
    /// the solo game's global-RNG generator can never give.
    func test_sameSeedSameBoard_differentSeedDifferentBoard() throws {
        let lay = LayoutCatalog.turtle
        let a = try XCTUnwrap(SeededGame(seed: 99, layout: lay, rules: .american))
        let b = try XCTUnwrap(SeededGame(seed: 99, layout: lay, rules: .american))
        let c = try XCTUnwrap(SeededGame(seed: 100, layout: lay, rules: .american))
        XCTAssertEqual(a.stateJSON(), b.stateJSON())
        XCTAssertNotEqual(a.stateJSON(), c.stateJSON())
    }

    // MARK: scripted games

    func test_scriptedGamesReplayIdentically() throws {
        let games = try XCTUnwrap(golden()["games"] as? [[String: Any]])
        XCTAssertGreaterThan(games.count, 30)
        var steps = 0
        for gm in games {
            let rules = MatchRules(rawValue: gm["rules"] as! String)!
            var g = try XCTUnwrap(SeededGame(seed: UInt64(gm["seed"] as! String)!, layout: try layout(gm["layout"] as! String), rules: rules))
            XCTAssertEqual(ids(g.board), gm["initial"] as! [Int])
            for s in gm["steps"] as! [[String: Any]] {
                steps += 1
                let now = UInt64(s["now"] as! Int)
                let op = s["op"] as! String
                var result: String
                switch op {
                case "tap":
                    switch g.tap(s["id"] as! Int, at: now) {
                    case .ignored: result = "ignored"
                    case .selected: result = "selected"
                    case .deselected: result = "deselected"
                    case .invalid: result = "invalid"
                    case .matched: result = "matched"
                    }
                case "hint": result = g.hint() ? "ok" : "fail"
                case "shuffle": result = g.shuffle() ? "ok" : "fail"
                case "rescue": result = g.rescue() ? "ok" : "fail"
                default: result = g.undo() ? "ok" : "fail"
                }
                let ctx = "\(gm["layout"]!) seed \(gm["seed"]!) step \(steps) \(op)"
                XCTAssertEqual(result, s["result"] as! String, ctx)
                XCTAssertEqual(g.score, s["score"] as! Int, ctx)
                XCTAssertEqual(g.combo, s["combo"] as! Int, ctx)
                XCTAssertEqual(g.matches, s["matches"] as! Int, ctx)
                XCTAssertEqual(g.remaining, s["remaining"] as! Int, ctx)
                XCTAssertEqual(g.didWin, s["win"] as! Bool, ctx)
                XCTAssertEqual(g.didDeadlock, s["deadlock"] as! Bool, ctx)
                if let b = s["board"] as? [[Int]] { XCTAssertEqual(cells(g.board), b, ctx) }
            }
            XCTAssertEqual(cells(g.board), gm["finalBoard"] as! [[Int]])
        }
        XCTAssertGreaterThan(steps, 3000)
    }

    // MARK: state JSON + hash vs the shipped WASM

    func test_stateJSONAndHashMatchTheWebBuildAfterEveryMove() throws {
        let cases = try XCTUnwrap(fixture("crossplay-vectors") as? [[String: Any]])
        var checked = 0, full = 0
        for c in cases {
            let rules = MatchRules(rawValue: c["rules"] as! String)!
            var g = try XCTUnwrap(SeededGame(seed: UInt64(c["seed"] as! String)!, layout: try layout(c["layout"] as! String), rules: rules))
            for o in c["ops"] as! [[String: Any]] {
                let op = o["op"] as! String
                let t = UInt64((o["t"] as? Int) ?? 0)
                switch op {
                case "init": break
                case "tap": _ = g.tap(o["id"] as! Int, at: t)
                case "match": XCTAssertEqual(g.tryMatch(o["a"] as! Int, o["b"] as! Int, at: t), o["res"] as? Bool)
                case "hint": XCTAssertEqual(g.hint(), o["res"] as? Bool)
                case "shuffle": XCTAssertEqual(g.shuffle(), o["res"] as? Bool)
                case "rescue": XCTAssertEqual(g.rescue(), o["res"] as? Bool)
                case "undo": XCTAssertEqual(g.undo(), o["res"] as? Bool)
                default: XCTFail(op)
                }
                XCTAssertEqual(g.stateHash(), o["hash"] as? String, "\(c["layout"]!) \(op)")
                if let st = o["state"] as? String {
                    XCTAssertEqual(g.stateJSON(), st, "\(c["layout"]!) \(op)")
                    // A snapshot from the web restores to the same bytes (late joiner / resync).
                    var r = try XCTUnwrap(SeededGame(seed: 1, layout: LayoutCatalog.garden, rules: .strict))
                    XCTAssertTrue(r.restore(json: st))
                    XCTAssertEqual(r.stateJSON(), st)
                    XCTAssertEqual(r.stateHash(), g.stateHash())
                    full += 1
                }
                checked += 1
            }
            XCTAssertEqual(g.stateJSON(), c["final"] as? String)
        }
        XCTAssertGreaterThan(checked, 300)
        XCTAssertGreaterThan(full, 15)   // fixture carries 19 full web snapshots
    }

    func test_restoreRejectsGarbage() throws {
        var g = try XCTUnwrap(SeededGame(seed: 5, layout: LayoutCatalog.garden, rules: .american))
        let before = g.stateJSON()
        XCTAssertFalse(g.restore(json: "{"))
        XCTAssertFalse(g.restore(json: "{\"layout\":\"nope\"}"))
        XCTAssertFalse(g.restore(json: before.replacingOccurrences(of: "\"x\":0,\"y\":0,\"z\":0", with: "\"x\":1,\"y\":1,\"z\":9")))
        XCTAssertEqual(g.stateJSON(), before)
    }
}
