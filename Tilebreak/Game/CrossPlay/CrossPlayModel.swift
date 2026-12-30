import Foundation
import Network
import Observation
import TetherKit

/// Owns the TetherKit `Lobby`, the typed `tb-*` channel and the play
/// `CrossPlaySession`, and turns lobby signals (roster, host migration,
/// reconnects) into session calls. Everything here is additive: Game Center
/// leaderboards, achievements and saved games are never touched.
@MainActor @Observable
final class CrossPlayModel {
    enum Phase: Equatable { case lobby, playing }

    let lobby: Lobby
    private(set) var session: CrossPlaySession!
    private(set) var phase: Phase = .lobby
    private(set) var isOnline = true

    // Host options for the next game.
    var mode: CrossPlayMode = .coop
    var gameMode: GameMode
    var layoutChoice: Layout.ID
    /// The host may only start boards they have; guests play any of them.
    @ObservationIgnored let access: @MainActor () -> GameAccess
    var rules: MatchRules
    /// Set when Start could not deal the chosen layout.
    private(set) var startFailed = false

    /// The play view's hook for scene updates (set while it is on screen).
    @ObservationIgnored var playEvent: ((CrossPlaySession.Event) -> Void)?
    @ObservationIgnored private var channel: GameChannel<TilebreakMsg>?
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var outbox: Task<Void, Never>?
    @ObservationIgnored private var outCont: AsyncStream<(TilebreakMsg, Int?)>.Continuation?
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var knownPeers: Set<Int> = []

    /// The public relay + web guest client (`Info.plist` key `TetherRelayURL`).
    static let defaultRelay = URL(string: "https://tether-relay.wemiller.workers.dev")!
    static let nameKey = "tilebreak.friends.name"

    static func relayURL(bundle: Bundle = .main) -> URL {
        (bundle.object(forInfoDictionaryKey: "TetherRelayURL") as? String).flatMap(URL.init(string:)) ?? defaultRelay
    }

    /// Web guests truncate names to 16 characters; match that, and never go empty.
    static func cleanName(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? String(localized: "Player") : String(t.prefix(16))
    }

    init(baseURL: URL = CrossPlayModel.relayURL(), lobby: Lobby? = nil, settings: GameSettings = .shared,
         defaults: UserDefaults = .standard) {
        let saved = defaults.string(forKey: Self.nameKey) ?? ""
        self.lobby = lobby ?? Lobby(baseURL: baseURL, displayName: Self.cleanName(saved), invitePath: "/tilebreak/")
        access = settings.access
        gameMode = settings.mode
        layoutChoice = settings.mode.randomLayoutId
        rules = settings.rules
        session = CrossPlaySession(send: { [weak self] m, to in self?.outCont?.yield((m, to)) })
        monitor.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            Task { @MainActor in self?.isOnline = ok }
        }
        monitor.start(queue: DispatchQueue(label: "crossplay.path"))
        session.onEvent = { [weak self] e in
            if e == .start { self?.phase = .playing }
            self?.playEvent?(e)
        }
    }

    deinit { monitor.cancel(); listener?.cancel(); outbox?.cancel() }

    // MARK: lifecycle

    /// Start listening for lobby traffic. Idempotent.
    func begin() {
        guard listener == nil else { return }
        let ch = lobby.channel(TilebreakMsg.self)
        channel = ch
        // One ordered pipe out: `tb-apply` sequence numbers must reach peers in order.
        let (stream, cont) = AsyncStream<(TilebreakMsg, Int?)>.makeStream()
        outCont = cont
        outbox = Task { [weak self] in
            for await (m, to) in stream {
                guard let self, let ch = self.channel else { break }
                try? await ch.send(m, to: to)
            }
        }
        listener = Task { @MainActor [weak self] in
            for await m in ch.incoming { self?.session.onMessage(from: m.from, m.message) }
        }
    }

    func leave() async {
        listener?.cancel(); listener = nil
        outbox?.cancel(); outbox = nil; outCont?.finish(); outCont = nil
        channel = nil
        session.reset()
        phase = .lobby
        knownPeers = []
        await lobby.leave()
    }

    /// Back to the lobby screen (after a game) without dropping the connection.
    func backToLobby() { session.reset(); phase = .lobby }

    func saveName(_ raw: String, defaults: UserDefaults = .standard) {
        let n = Self.cleanName(raw)
        defaults.set(raw.trimmingCharacters(in: .whitespaces).isEmpty ? "" : n, forKey: Self.nameKey)
        if lobby.isConnected { Task { await lobby.rename(n) } } else { lobby.displayName = n }
    }

    // MARK: host actions

    var layoutChoices: [Layout.ID] { gameMode.pickerOrder }

    func selectMode(_ m: GameMode) {
        gameMode = m
        if !m.pickerOrder.contains(layoutChoice) { layoutChoice = m.randomLayoutId }
    }

    /// Host taps Start (or Play again): pick a seed, tell everyone, begin locally.
    func hostStart() {
        guard lobby.isHost, lobby.isConnected else { return }
        let layout: Layout.ID
        switch layoutChoice {
        case .random, .arcadeRandom: layout = randomBoard(gameMode)
        default: layout = access().allows(layoutChoice) ? layoutChoice : randomBoard(gameMode)
        }
        startFailed = !startWithFreshSeed(layout: layout, rules: rules, mode: mode)
    }

    /// Host: another round with the same settings and a fresh seed.
    func playAgain() {
        guard let s = session.setup, lobby.isHost else { return }
        // A player who became host can't restart a board they don't have.
        let layout = access().allows(s.layout) ? s.layout : randomBoard(gameMode)
        _ = startWithFreshSeed(layout: layout, rules: s.rules, mode: s.mode)
    }

    private func randomBoard(_ mode: GameMode) -> Layout.ID {
        access().randomPool(mode).randomElement()?.id ?? .garden
    }

    /// The seeded dealer gives up after 8 walks (every device has to agree on
    /// that number), and about one seed in 500 runs out on the tallest pack
    /// boards. Nothing is sent until a seed deals, so just try another.
    private func startWithFreshSeed(layout: Layout.ID, rules: MatchRules, mode: CrossPlayMode) -> Bool {
        for _ in 0..<16 {
            let seed = UInt64.random(in: 1...UInt64.max)
            if session.start(CrossPlaySetup(seed: seed, layout: layout, rules: rules, mode: mode)) { return true }
        }
        return false
    }

    // MARK: lobby signals (called by the view's onChange handlers)

    func identityChanged() {
        session.setIdentity(me: lobby.myId, host: lobby.hostId)
        if session.mode == .race { session.resendProgress() }
    }

    func rosterChanged() {
        session.setIdentity(me: lobby.myId, host: lobby.hostId)
        let now = Set(lobby.peers.map(\.id))
        for id in now.subtracting(knownPeers) where id != lobby.myId { session.peerJoined(id) }
        knownPeers = now
    }

    func connectionChanged() { if lobby.isConnected { session.reconnected() } }

    // MARK: derived

    func name(for id: Int) -> String {
        lobby.peers.first { $0.id == id }?.name ?? String(localized: "Player \(id + 1)")
    }
}
