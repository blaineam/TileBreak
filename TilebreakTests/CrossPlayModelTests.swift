import XCTest
import TetherKit
@testable import Tilebreak

/// In-process stand-in for the relay (same wire protocol as the Durable Object):
/// welcome/join/leave/rename/msg with host = lowest id.
final class MockRelay: Transport, @unchecked Sendable {
    final class Conn: TransportConnection, @unchecked Sendable {
        let incoming: AsyncStream<String>
        let cont: AsyncStream<String>.Continuation
        let id: Int
        weak var room: MockRelay?
        init(id: Int, room: MockRelay) {
            self.id = id; self.room = room
            var c: AsyncStream<String>.Continuation!
            incoming = AsyncStream(bufferingPolicy: .unbounded) { c = $0 }
            cont = c
        }
        func send(_ text: String) async throws { room?.receive(text, from: self) }
        func ping() async throws {}
        func close() { room?.drop(self) }
    }

    private let lock = NSLock()
    private(set) var conns: [Conn] = []
    private var names: [Int: String] = [:]
    var frames: [[String: Any]] = []

    func open(_ endpoint: URL) async throws -> TransportConnection { openSync(endpoint) }

    private func openSync(_ endpoint: URL) -> TransportConnection {
        lock.lock(); defer { lock.unlock() }
        var id = 0
        while conns.contains(where: { $0.id == id }) { id += 1 }
        let c = Conn(id: id, room: self)
        let q = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)?.queryItems
        names[id] = q?.first { $0.name == "name" }?.value ?? "Player \(id + 1)"
        let peers = (conns.map(\.id) + [id]).sorted().map { ["id": $0, "name": names[$0]!] as [String: Any] }
        let host = (conns.map(\.id) + [id]).min()!
        c.cont.yield(Self.enc(["t": "welcome", "id": id, "host": host, "peers": peers]))
        for o in conns { o.cont.yield(Self.enc(["t": "join", "peer": ["id": id, "name": names[id]!]])) }
        conns.append(c)
        return c
    }

    func drop(_ c: Conn) {
        lock.lock(); defer { lock.unlock() }
        guard conns.contains(where: { $0 === c }) else { return }
        conns.removeAll { $0 === c }
        c.cont.finish()
        let host: Any = conns.map(\.id).min() ?? NSNull()
        for o in conns { o.cont.yield(Self.enc(["t": "leave", "id": c.id, "host": host])) }
    }

    func receive(_ text: String, from c: Conn) {
        lock.lock(); defer { lock.unlock() }
        guard let o = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else { return }
        frames.append(o)
        switch o["t"] as? String {
        case "name":
            guard let n = o["name"] as? String else { return }
            names[c.id] = n
            for p in conns { p.cont.yield(Self.enc(["t": "rename", "id": c.id, "name": n])) }
        case "msg":
            let out = Self.enc(["t": "msg", "from": c.id, "data": o["data"] as Any])
            for p in conns where p !== c && (o["to"] as? Int).map({ $0 == p.id }) ?? true { p.cont.yield(out) }
        default: break
        }
    }

    static func enc(_ o: [String: Any]) -> String {
        String(data: try! JSONSerialization.data(withJSONObject: o, options: .fragmentsAllowed), encoding: .utf8)!
    }
}

/// `CrossPlayModel` end to end over the mock relay: lobby signals → session calls,
/// host start / play again, outbox ordering, reconnect, leave, name handling.
@MainActor
final class CrossPlayModelTests: XCTestCase {
    private let base = URL(string: "https://relay.test")!
    private var relay: MockRelay!
    private var defaults: UserDefaults!

    override func setUp() {
        relay = MockRelay()
        defaults = UserDefaults(suiteName: "crossplay-model-tests-\(UUID().uuidString)")!
    }

    private func makeModel(_ name: String) -> CrossPlayModel {
        let lobby = Lobby(baseURL: base, displayName: name, transport: relay, pingInterval: 3600, invitePath: "/tilebreak/")
        return CrossPlayModel(baseURL: base, lobby: lobby, settings: GameSettings(defaults: defaults, access: { .full }), defaults: defaults)
    }

    private func until(_ what: String = "", timeout: TimeInterval = 5, _ cond: () -> Bool,
                       file: StaticString = #filePath, line: UInt = #line) async {
        let end = Date().addingTimeInterval(timeout)
        while !cond() && Date() < end { try? await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(cond(), "timed out: \(what)", file: file, line: line)
    }

    /// Host + guest in one lobby, listeners running, identities propagated like the view's onChange handlers.
    private func connectedPair() async -> (CrossPlayModel, CrossPlayModel) {
        let h = makeModel("Host"), g = makeModel("Guest")
        h.begin(); g.begin()
        let hostJoined = await h.lobby.join(code: "ABCD")
        XCTAssertTrue(hostJoined)
        h.identityChanged(); h.rosterChanged()
        let guestJoined = await g.lobby.join(code: "ABCD")
        XCTAssertTrue(guestJoined)
        await until("host sees guest") { h.lobby.peers.count == 2 && g.lobby.hostId != nil }
        h.rosterChanged(); g.identityChanged(); g.rosterChanged()
        return (h, g)
    }

    // MARK: pure helpers

    func test_cleanName_trimsTruncatesAndDefaults() {
        XCTAssertEqual(CrossPlayModel.cleanName("  Ada  "), "Ada")
        XCTAssertEqual(CrossPlayModel.cleanName(String(repeating: "x", count: 40)).count, 16)
        XCTAssertFalse(CrossPlayModel.cleanName("   ").isEmpty)
    }

    func test_relayURL_prefersInfoPlistElseDefault() {
        XCTAssertEqual(CrossPlayModel.relayURL(bundle: Bundle(for: CrossPlayModelTests.self)), CrossPlayModel.defaultRelay)
        XCTAssertEqual(CrossPlayModel.relayURL(), URL(string: Bundle.main.object(forInfoDictionaryKey: "TetherRelayURL") as? String ?? "") ?? CrossPlayModel.defaultRelay)
    }

    func test_defaultInit_usesSavedNameAndSettings() {
        defaults.set("Saved", forKey: CrossPlayModel.nameKey)
        let m = CrossPlayModel(lobby: nil, settings: GameSettings(defaults: defaults, access: { .full }), defaults: defaults)
        XCTAssertEqual(m.lobby.displayName, "Saved")
        XCTAssertEqual(m.lobby.invitePath, "/tilebreak/")
        XCTAssertEqual(m.phase, .lobby)
        XCTAssertTrue(m.layoutChoices.contains(m.layoutChoice) || m.layoutChoice == m.gameMode.randomLayoutId)
    }

    func test_selectMode_resetsLayoutChoiceWhenNotInPicker() {
        let m = makeModel("A")
        for mode in GameMode.allCases {
            m.selectMode(mode)
            XCTAssertEqual(m.gameMode, mode)
            XCTAssertTrue(mode.pickerOrder.contains(m.layoutChoice))
        }
    }

    func test_saveName_persistsAndRenamesOffline() {
        let m = makeModel("A")
        m.saveName("  Bob  ", defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: CrossPlayModel.nameKey), "Bob")
        XCTAssertEqual(m.lobby.displayName, "Bob")
        m.saveName("   ", defaults: defaults)
        XCTAssertEqual(defaults.string(forKey: CrossPlayModel.nameKey), "")
        XCTAssertFalse(m.lobby.displayName.isEmpty)
    }

    func test_nameFor_fallsBackToPlayerNumber() async {
        let m = makeModel("Me")
        m.begin()
        _ = await m.lobby.join(code: "ABCD")
        await until("welcome") { m.lobby.myId != nil }
        XCTAssertEqual(m.name(for: m.lobby.myId!), "Me")
        XCTAssertTrue(m.name(for: 7).contains("8"))
    }

    // MARK: host actions

    func test_hostStart_requiresConnectedHost() {
        let m = makeModel("A")
        m.hostStart()
        XCTAssertNil(m.session.game)
        XCTAssertEqual(m.phase, .lobby)
        m.playAgain()
        XCTAssertNil(m.session.game)
    }

    func test_begin_isIdempotent() async {
        let m = makeModel("A")
        m.begin(); m.begin()
        await m.leave()
        XCTAssertEqual(m.phase, .lobby)
    }

    func test_freeHostOnlyStartsBoardsTheyHave() async {
        let lobby = Lobby(baseURL: base, displayName: "Free", transport: relay, pingInterval: 3600, invitePath: "/tilebreak/")
        let m = CrossPlayModel(baseURL: base, lobby: lobby,
                               settings: GameSettings(defaults: defaults, access: { .free }), defaults: defaults)
        m.begin()
        _ = await m.lobby.join(code: "ABCD")
        await until("welcome") { m.lobby.myId != nil && m.lobby.hostId != nil }
        m.identityChanged()
        m.selectMode(.arcade)
        for choice in [Layout.ID.arcadeRandom, .kite] {
            m.layoutChoice = choice
            m.hostStart()
            XCTAssertEqual(m.session.setup?.layout, .blossom, choice.rawValue)
        }
        m.selectMode(.classic)
        m.layoutChoice = .pyramid
        m.hostStart()
        XCTAssertTrue([Layout.ID.garden, .turtle].contains(m.session.setup?.layout ?? .random))
        await m.leave()
    }

    // MARK: end to end over the mock relay

    func test_coop_hostStartReachesGuestAndSharedPlayConverges() async {
        let (h, g) = await connectedPair()
        XCTAssertTrue(h.lobby.isHost)
        XCTAssertFalse(g.lobby.isHost)
        h.mode = .coop
        h.layoutChoice = .garden
        var events: [CrossPlaySession.Event] = []
        g.playEvent = { events.append($0) }
        h.hostStart()
        XCTAssertFalse(h.startFailed)
        XCTAssertEqual(h.phase, .playing)
        await until("guest started") { g.phase == .playing && g.session.game != nil }
        XCTAssertEqual(g.session.game?.stateJSON(), h.session.game?.stateJSON())
        XCTAssertTrue(events.contains(.start))

        // Guest plays a pair (host-authoritative round trip).
        let game = g.session.game!
        let p = SeededSolver.availablePairs(game.board, game.rules).first!
        _ = g.session.tap(p.0.tile.id)
        _ = g.session.tap(p.1.tile.id)
        await until("host applied") { h.session.game?.matches == 1 }
        await until("guest converged") { g.session.game?.stateHash() == h.session.game?.stateHash() }

        // Play again: fresh seed, same settings.
        let before = h.session.game?.stateJSON()
        h.playAgain()
        await until("round 2") { g.session.game?.stateJSON() == h.session.game?.stateJSON() && h.session.game?.stateJSON() != before }

        // Back to lobby, then leave.
        h.backToLobby()
        XCTAssertEqual(h.phase, .lobby)
        await g.leave()
        XCTAssertEqual(g.phase, .lobby)
        XCTAssertNil(g.lobby.myId)
    }

    func test_race_progressFlowsAndIdentityChangeResendsProgress() async {
        let (h, g) = await connectedPair()
        h.mode = .race
        h.layoutChoice = .pyramid
        h.hostStart()
        await until("guest started") { g.session.game != nil }
        XCTAssertEqual(g.session.mode, .race)
        let game = h.session.game!
        let p = SeededSolver.availablePairs(game.board, game.rules).first!
        _ = h.session.tap(p.0.tile.id)
        _ = h.session.tap(p.1.tile.id)
        await until("guest sees host progress") { g.session.progress[h.lobby.myId!]?.matches == 1 }
        h.identityChanged()   // race: re-announces progress
        await until("standings") { !g.session.standings().isEmpty }
    }

    func test_lateJoinerGetsCurrentStateViaPeerJoined() async {
        let h = makeModel("Host")
        h.begin()
        _ = await h.lobby.join(code: "ABCD")
        await until("host welcomed") { h.lobby.isHost }
        h.identityChanged(); h.rosterChanged()
        h.mode = .coop; h.layoutChoice = .garden
        h.hostStart()
        XCTAssertNotNil(h.session.game)
        let late = makeModel("Late")
        late.begin()
        _ = await late.lobby.join(code: "ABCD")
        await until("host sees late") { h.lobby.peers.count == 2 && late.lobby.hostId != nil }
        late.identityChanged(); late.rosterChanged()   // the guest knows who the host is before the deal arrives
        h.rosterChanged()
        await until("late joiner dealt in") { late.session.game != nil }
        XCTAssertEqual(late.session.game?.stateJSON(), h.session.game?.stateJSON())
    }

    func test_hostMigration_guestBecomesHostAndCanStart() async {
        let (h, g) = await connectedPair()
        await h.leave()
        await until("migrated") { g.lobby.isHost }
        g.identityChanged(); g.rosterChanged()
        g.mode = .coop; g.layoutChoice = .garden
        g.hostStart()
        XCTAssertFalse(g.startFailed)
        XCTAssertEqual(g.phase, .playing)
    }

    func test_connectionChanged_whenConnectedRequestsResync() async {
        let (h, g) = await connectedPair()
        h.mode = .coop; h.layoutChoice = .garden
        h.hostStart()
        await until("guest started") { g.session.game != nil }
        g.connectionChanged()       // sends tb-sync, host answers with tb-state
        await until("sync frame") { self.relay.frames.contains { ($0["data"] as? [String: Any])?["k"] as? String == "tb-sync" } }
        let offline = makeModel("Off")
        offline.connectionChanged() // not connected: no-op
    }

    func test_saveName_whileConnectedRenamesOnRelay() async {
        let (h, g) = await connectedPair()
        g.saveName("Renamed", defaults: defaults)
        await until("rename visible to host") { h.lobby.peers.contains { $0.name == "Renamed" } }
    }

    func test_playerDefaults_isOnlineStartsTrue() {
        XCTAssertTrue(makeModel("A").isOnline)
    }
}
