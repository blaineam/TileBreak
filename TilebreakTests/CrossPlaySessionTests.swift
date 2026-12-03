import XCTest
@testable import Tilebreak

/// The play session against the web `net.js` protocol: wire shapes, host-ordered
/// co-op with hash verification and resync, race progress, late joiners.
@MainActor
final class CrossPlaySessionTests: XCTestCase {

    /// Two (or more) sessions joined by an in-memory relay: broadcasts reach everyone else,
    /// directed sends reach one peer. Delivery is queued to avoid re-entrancy.
    @MainActor
    final class Hub {
        var sessions: [Int: CrossPlaySession] = [:]
        var queue: [(from: Int, to: Int?, msg: TilebreakMsg)] = []
        var log: [TilebreakMsg] = []
        var dropApplies = false

        func add(id: Int, host: Int, clock: @escaping () -> UInt64) -> CrossPlaySession {
            let s = CrossPlaySession(send: { [unowned self] m, to in
                self.log.append(m)
                if self.dropApplies, case .apply = m { return }
                self.queue.append((id, to, m))
            }, now: clock)
            sessions[id] = s
            for (_, o) in sessions { o.setIdentity(me: o.meId == -1 ? id : o.meId, host: host) }
            s.setIdentity(me: id, host: host)
            return s
        }

        func pump() {
            while !queue.isEmpty {
                let e = queue.removeFirst()
                for (id, s) in sessions where id != e.from && (e.to == nil || e.to == id) {
                    // Real transport: JSON round trip, exactly what the relay forwards.
                    let data = try! JSONEncoder().encode(e.msg)
                    let m = try! JSONDecoder().decode(TilebreakMsg.self, from: data)
                    s.onMessage(from: e.from, m)
                }
            }
        }
    }

    private var ms: UInt64 = 0
    private func tick(_ d: UInt64 = 700) -> UInt64 { ms += d; return ms }

    private func pair(_ s: CrossPlaySession) -> (Int, Int) {
        let g = s.game!
        let p = SeededSolver.availablePairs(g.board, g.rules).first!
        return (p.0.tile.id, p.1.tile.id)
    }

    // MARK: wire

    func test_decodesMessagesTheWebClientSends() throws {
        func dec(_ s: String) throws -> TilebreakMsg { try JSONDecoder().decode(TilebreakMsg.self, from: Data(s.utf8)) }
        XCTAssertEqual(try dec(#"{"k":"tb-start","seed":"18446744073709551615","layout":"turtle","rules":"american","mode":"coop"}"#),
                       .start(.init(seed: "18446744073709551615", layout: "turtle", rules: "american", mode: "coop")))
        XCTAssertEqual(try dec(#"{"k":"tb-try","op":"match","a":3,"b":9}"#), .tryOp(op: "match", id: nil, a: 3, b: 9))
        XCTAssertEqual(try dec(#"{"k":"tb-apply","seq":4,"op":"shuffle","t":1500.0,"by":2,"h":"123"}"#),
                       .apply(seq: 4, op: "shuffle", a: nil, b: nil, t: 1500, by: 2, hash: "123"))
        XCTAssertEqual(try dec(#"{"k":"tb-prog","r":100,"s":2400,"m":22,"w":false,"d":false,"t":61000}"#),
                       .prog(.init(remaining: 100, score: 2400, matches: 22, won: false, deadlocked: false, time: 61000)))
        XCTAssertEqual(try dec(#"{"k":"tb-sync"}"#), .sync)
        XCTAssertEqual(try dec(#"{"k":"tri-start","seed":"1"}"#), .unknown("tri-start"))
        let st = try dec(#"{"k":"tb-state","seed":"5","layout":"ring","rules":"strict","mode":"coop","state":"{}","seq":7,"t":900,"counts":{"0":3,"2":1}}"#)
        guard case .state(let b) = st else { return XCTFail() }
        XCTAssertEqual(b.counts, ["0": 3, "2": 1]); XCTAssertEqual(b.seq, 7)
    }

    func test_encodesTheKeysTheWebClientReads() throws {
        func obj(_ m: TilebreakMsg) throws -> [String: Any] {
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(m)) as! [String: Any]
        }
        let a = try obj(.apply(seq: 1, op: "match", a: 4, b: 8, t: 900, by: 0, hash: "77"))
        XCTAssertEqual(a["k"] as? String, "tb-apply"); XCTAssertEqual(a["h"] as? String, "77")
        XCTAssertEqual(a["a"] as? Int, 4); XCTAssertEqual(a["by"] as? Int, 0)
        let h = try obj(.apply(seq: 2, op: "hint", a: nil, b: nil, t: 1, by: 1, hash: "1"))
        XCTAssertNil(h["a"])
        let p = try obj(.prog(.init(remaining: 3, score: 4, matches: 5, won: true, deadlocked: false, time: 6)))
        XCTAssertEqual(Set(p.keys), ["k", "r", "s", "m", "w", "d", "t"])
        let s = try obj(.start(.init(seed: "9", layout: "garden", rules: "american", mode: "race")))
        XCTAssertEqual(s["seed"] as? String, "9"); XCTAssertNil(s["state"])
    }

    func test_setupValidation() {
        XCTAssertNil(CrossPlaySetup(.init(seed: "-1", layout: "garden", rules: "american", mode: "coop")))
        XCTAssertNil(CrossPlaySetup(.init(seed: "1", layout: "nope", rules: "american", mode: "coop")))
        XCTAssertNil(CrossPlaySetup(.init(seed: "1", layout: "garden", rules: "x", mode: "coop")))
        XCTAssertNil(CrossPlaySetup(.init(seed: "1", layout: "garden", rules: "american", mode: "solo")))
        XCTAssertNotNil(CrossPlaySetup(.init(seed: "1", layout: "garden", rules: "american", mode: "race")))
    }

    // MARK: co-op

    func test_coop_hostAndGuestsStayBitIdentical() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        let g1 = hub.add(id: 1, host: 0, clock: { self.ms })
        let g2 = hub.add(id: 2, host: 0, clock: { self.ms })
        XCTAssertTrue(host.start(.init(seed: 4242, layout: .turtle, rules: .american, mode: .coop)))
        hub.pump()
        XCTAssertEqual(g1.game?.stateHash(), host.game?.stateHash())
        for i in 0..<12 {
            _ = tick()
            let (a, b) = pair(host)
            let mover = [host, g1, g2][i % 3]
            // taps land as a pair, the way the board sends them
            XCTAssertEqual(mover.tap(a), .selected)
            _ = mover.tap(b)
            hub.pump()
            XCTAssertEqual(g1.game?.stateHash(), host.game?.stateHash(), "move \(i)")
            XCTAssertEqual(g2.game?.stateJSON(), host.game?.stateJSON(), "move \(i)")
        }
        XCTAssertEqual(host.counts, [0: 4, 1: 4, 2: 4])
        XCTAssertEqual(g1.counts, host.counts)
        XCTAssertEqual(g1.desyncs + g2.desyncs, 0)
        // Shared tools replay too.
        _ = tick(); g1.act(.shuffle); hub.pump()
        _ = tick(); g2.act(.hint); hub.pump()
        _ = tick(); host.act(.undo); hub.pump()
        XCTAssertEqual(g1.game?.stateJSON(), host.game?.stateJSON())
        XCTAssertEqual(g2.game?.score, host.game?.score)
        XCTAssertEqual(g1.desyncs + g2.desyncs, 0)
    }

    func test_coop_droppedApplyTriggersResync() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        let guest = hub.add(id: 1, host: 0, clock: { self.ms })
        host.start(.init(seed: 7, layout: .garden, rules: .american, mode: .coop)); hub.pump()
        hub.dropApplies = true
        _ = tick(); let (a, b) = pair(host); _ = host.tap(a); _ = host.tap(b); hub.pump()
        XCTAssertNotEqual(guest.game?.stateHash(), host.game?.stateHash())
        hub.dropApplies = false
        _ = tick(); let (c, d) = pair(host); _ = host.tap(c); _ = host.tap(d)   // seq gap
        hub.pump()   // guest sees the gap, asks for sync, host answers with tb-state
        XCTAssertGreaterThanOrEqual(guest.desyncs, 1)
        XCTAssertEqual(guest.game?.stateJSON(), host.game?.stateJSON())
        // and keeps following afterwards
        _ = tick(); let (e, f) = pair(host); _ = host.tap(e); _ = host.tap(f); hub.pump()
        XCTAssertEqual(guest.game?.stateHash(), host.game?.stateHash())
    }

    func test_coop_lateJoinerGetsTheBoardAndFollows() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        host.start(.init(seed: 31337, layout: .ring, rules: .strict, mode: .coop)); hub.pump()
        for _ in 0..<5 { _ = tick(); let (a, b) = pair(host); _ = host.tap(a); _ = host.tap(b) }
        let late = hub.add(id: 3, host: 0, clock: { self.ms })
        host.peerJoined(3); hub.pump()
        XCTAssertEqual(late.game?.stateJSON(), host.game?.stateJSON())
        XCTAssertEqual(late.counts, host.counts)
        _ = tick(); let (a, b) = pair(host); _ = late.tap(a); _ = late.tap(b); hub.pump()
        XCTAssertEqual(late.game?.stateHash(), host.game?.stateHash())
        XCTAssertEqual(host.counts[3], 1)
    }

    func test_coop_hostMigration_newHostKeepsOrderingMoves() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        let guest = hub.add(id: 1, host: 0, clock: { self.ms })
        let other = hub.add(id: 2, host: 0, clock: { self.ms })
        host.start(.init(seed: 5, layout: .garden, rules: .american, mode: .coop)); hub.pump()
        _ = tick(); var (a, b) = pair(host); _ = host.tap(a); _ = host.tap(b); hub.pump()
        // host leaves; the relay promotes id 1
        hub.sessions[0] = nil
        guest.setIdentity(me: 1, host: 1); other.setIdentity(me: 2, host: 1)
        XCTAssertTrue(guest.isHost)
        _ = tick(); (a, b) = pair(guest); _ = other.tap(a); _ = other.tap(b); hub.pump()
        XCTAssertEqual(other.game?.stateHash(), guest.game?.stateHash())
        XCTAssertEqual(guest.counts[2], 1)
        XCTAssertEqual(other.desyncs, 0)
    }

    func test_coop_hostIgnoresInvalidTries() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        _ = hub.add(id: 1, host: 0, clock: { self.ms })
        host.start(.init(seed: 5, layout: .garden, rules: .american, mode: .coop)); hub.pump()
        let before = host.game!.stateJSON()
        host.onMessage(from: 1, .tryOp(op: "match", id: nil, a: 0, b: 0))
        host.onMessage(from: 1, .tryOp(op: "match", id: nil, a: 9999, b: 3))
        host.onMessage(from: 1, .tryOp(op: "bogus", id: nil, a: nil, b: nil))
        host.onMessage(from: 1, .tryOp(op: "undo", id: nil, a: nil, b: nil))   // nothing to undo
        XCTAssertEqual(host.game!.stateJSON(), before)
        XCTAssertTrue(hub.queue.isEmpty)
    }

    func test_onlyTheHostMayStartOrApply() throws {
        let hub = Hub()
        _ = hub.add(id: 0, host: 0, clock: { self.ms })
        let guest = hub.add(id: 1, host: 0, clock: { self.ms })
        // a start from a non-host peer is ignored
        guest.onMessage(from: 5, .start(.init(seed: "1", layout: "garden", rules: "american", mode: "coop")))
        XCTAssertNil(guest.game)
        guest.onMessage(from: 0, .start(.init(seed: "1", layout: "garden", rules: "american", mode: "coop")))
        XCTAssertNotNil(guest.game)
        let h = guest.game!.stateHash()
        guest.onMessage(from: 4, .apply(seq: 1, op: "shuffle", a: nil, b: nil, t: 0, by: 4, hash: "0"))
        XCTAssertEqual(guest.game!.stateHash(), h)
    }

    // MARK: race

    func test_race_identicalBoardsAndProgress() throws {
        let hub = Hub()
        let host = hub.add(id: 0, host: 0, clock: { self.ms })
        let guest = hub.add(id: 1, host: 0, clock: { self.ms })
        host.start(.init(seed: 9, layout: .pyramid, rules: .american, mode: .race)); hub.pump()
        XCTAssertEqual(host.game?.stateJSON(), guest.game?.stateJSON())
        _ = tick(); let (a, b) = pair(host)
        _ = host.tap(a); _ = host.tap(b); hub.pump()
        XCTAssertEqual(guest.progress[0]?.remaining, host.game!.remaining)
        XCTAssertEqual(guest.progress[0]?.matches, 1)
        // guests do not mirror each other's boards
        XCTAssertEqual(guest.game!.remaining, host.game!.remaining + 2)
        _ = tick(); guest.act(.hint); hub.pump()
        XCTAssertEqual(host.progress[1]?.score, 0)   // hint costs score but floors at 0
    }

    func test_race_standingsOrder() {
        let s = CrossPlaySession(send: { _, _ in })
        func p(_ r: Int, _ sc: Int, won: Bool = false, t: Int = 0) -> TilebreakMsg.Progress {
            .init(remaining: r, score: sc, matches: 0, won: won, deadlocked: false, time: t)
        }
        s.setIdentity(me: 9, host: 0)   // a start is only honoured from the known host
        s.onMessage(from: 0, .start(.init(seed: "1", layout: "garden", rules: "american", mode: "race")))
        s.onMessage(from: 1, .prog(p(50, 100)))
        s.onMessage(from: 2, .prog(p(50, 900)))
        s.onMessage(from: 3, .prog(p(0, 1, won: true, t: 90_000)))
        s.onMessage(from: 4, .prog(p(0, 1, won: true, t: 60_000)))
        XCTAssertEqual(s.standings().map(\.id), [4, 3, 2, 1])
    }

    func test_raceTapsNeverReachTheNetworkExceptProgress() {
        var sent: [TilebreakMsg] = []
        let s = CrossPlaySession(send: { m, _ in sent.append(m) })
        s.setIdentity(me: 0, host: 0)
        s.start(.init(seed: 3, layout: .garden, rules: .american, mode: .race))
        sent.removeAll()
        let (a, b) = pair(s)
        _ = s.tap(a); XCTAssertTrue(sent.isEmpty)       // a selection is local
        _ = s.tap(b)
        XCTAssertEqual(sent.count, 1)
        if case .prog(let p) = sent[0] { XCTAssertEqual(p.matches, 1) } else { XCTFail() }
    }

    func test_coopSelectionIsLocalUntilAPairCompletes() {
        var sent: [TilebreakMsg] = []
        let s = CrossPlaySession(send: { m, _ in sent.append(m) })
        s.setIdentity(me: 1, host: 0)   // a guest
        s.onMessage(from: 0, .start(.init(seed: "3", layout: "garden", rules: "american", mode: "coop")))
        let (a, b) = pair(s)
        XCTAssertEqual(s.tap(a), .selected); XCTAssertEqual(s.tap(a), .deselected)
        XCTAssertEqual(s.tap(a), .selected)
        _ = s.tap(b)
        XCTAssertEqual(sent, [.tryOp(op: "match", id: nil, a: a, b: b)])
        XCTAssertEqual(s.game!.matches, 0)   // nothing moves until the host applies it
    }
}
