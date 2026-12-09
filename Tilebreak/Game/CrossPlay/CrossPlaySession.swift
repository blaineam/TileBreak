import Foundation
import Observation

/// How a lobby plays one board.
enum CrossPlayMode: String, Sendable, CaseIterable, Identifiable {
    /// One shared board; the host orders every move.
    case coop
    /// Everyone plays an identical board of their own and races to clear it.
    case race
    var id: String { rawValue }
}

/// A validated game description (what `tb-start` carries).
struct CrossPlaySetup: Equatable, Sendable {
    var seed: UInt64
    var layout: Layout.ID
    var rules: MatchRules
    var mode: CrossPlayMode

    init(seed: UInt64, layout: Layout.ID, rules: MatchRules, mode: CrossPlayMode) {
        self.seed = seed; self.layout = layout; self.rules = rules; self.mode = mode
    }

    /// nil when anything doesn't parse, so a crafted message can't wedge a match.
    init?(_ b: TilebreakMsg.Body) {
        guard let seed = UInt64(b.seed), let layout = Layout.ID(rawValue: b.layout),
              let rules = MatchRules(rawValue: b.rules), let mode = CrossPlayMode(rawValue: b.mode) else { return nil }
        self.init(seed: seed, layout: layout, rules: rules, mode: mode)
    }
}

/// One local action. Mirrors `Session.act` in `net.js`.
enum CrossPlayAction: Equatable, Sendable {
    case tap(Int)
    case match(Int, Int)
    case hint, shuffle, undo, rescue
}

/// The Tilebreak play session over a Tether lobby: a port of
/// `web/public/tilebreak/net.js` so iOS and browser peers interoperate.
///
/// - race: every peer plays its own `SeededGame` from the same (seed, layout, rules)
///   (so boards and shuffles are identical) and broadcasts progress.
/// - coop: one shared board. Only the host mutates it first; guests send `tb-try`,
///   the host validates and applies in arrival order and broadcasts `tb-apply` with
///   its timestamp and the resulting state hash; guests replay it and ask for a full
///   `tb-state` resync if their hash ever disagrees.
///
/// No networking in here: the owner feeds it `onMessage` and supplies `send`.
@MainActor @Observable
final class CrossPlaySession {
    enum Event: Equatable {
        case start
        case local(CrossPlayAction, ok: Bool)
        case apply(by: Int, op: String, a: Int?, b: Int?)
        case resync
        case progress(from: Int)
    }

    private(set) var game: SeededGame?
    private(set) var setup: CrossPlaySetup?
    private(set) var counts: [Int: Int] = [:]
    private(set) var progress: [Int: TilebreakMsg.Progress] = [:]
    /// Bumps on every change to anything the UI shows.
    private(set) var revision = 0
    /// This player's tentative first tile in co-op (selection stays local until a pair is complete).
    private(set) var coopSelection: Int?
    private(set) var desyncs = 0
    private(set) var resyncs = 0
    private(set) var meId = -1
    private(set) var hostId = -1

    @ObservationIgnored var onEvent: (Event) -> Void = { _ in }
    @ObservationIgnored private let send: (TilebreakMsg, Int?) -> Void
    @ObservationIgnored private let now: () -> UInt64
    @ObservationIgnored private var t0: UInt64 = 0
    @ObservationIgnored private var seq = 0

    init(send: @escaping (TilebreakMsg, Int?) -> Void,
         now: @escaping () -> UInt64 = { DispatchTime.now().uptimeNanoseconds / 1_000_000 }) {
        self.send = send; self.now = now
    }

    var isHost: Bool { meId >= 0 && meId == hostId }
    var mode: CrossPlayMode? { setup?.mode }
    func elapsedMs() -> UInt64 { let n = now(); return n > t0 ? n - t0 : 0 }

    func setIdentity(me: Int?, host: Int?) { meId = me ?? -1; hostId = host ?? -1 }

    func reset() { game = nil; setup = nil; counts = [:]; progress = [:]; coopSelection = nil; seq = 0; bump() }

    private func bump() { revision &+= 1 }

    // MARK: starting

    /// Host: begin a game and tell everyone. False if the layout couldn't be dealt.
    @discardableResult
    func start(_ s: CrossPlaySetup) -> Bool {
        guard begin(s, state: nil, seq: 0, t: 0, counts: [:]) else { return false }
        send(.start(Self.body(for: s, state: nil, seq: nil, t: nil, counts: nil)), nil)
        return true
    }

    private static func body(for s: CrossPlaySetup, state: String?, seq: Int?, t: Int?, counts: [Int: Int]?) -> TilebreakMsg.Body {
        TilebreakMsg.Body(seed: String(s.seed), layout: s.layout.rawValue, rules: s.rules.rawValue, mode: s.mode.rawValue,
                          state: state, seq: seq, t: t,
                          counts: counts.map { Dictionary(uniqueKeysWithValues: $0.map { (String($0.key), $0.value) }) })
    }

    private func begin(_ s: CrossPlaySetup, state: String?, seq: Int, t: Int, counts: [Int: Int]) -> Bool {
        guard var g = SeededGame(seed: s.seed, layout: LayoutCatalog.layout(for: s.layout), rules: s.rules) else { return false }
        var needSync = false
        if let state, !g.restore(json: state) { needSync = true }
        game = g; setup = s
        t0 = now() &- UInt64(max(0, t))
        self.seq = seq; self.counts = counts; progress = [:]; coopSelection = nil
        bump(); onEvent(.start)
        if needSync { requestSync() }
        return true
    }

    // MARK: local input

    /// A board tap. Race plays it directly; co-op keeps the selection local and
    /// only sends completed pairs.
    func tap(_ id: Int) -> TapOutcome {
        guard let g = game, let mode = setup?.mode else { return .ignored }
        if mode == .race {
            var gg = g
            let out = gg.tap(id, at: elapsedMs())
            game = gg
            if case .matched = out { sendProgress() }
            bump()
            return out
        }
        // co-op
        guard let placed = g.board.tiles.first(where: { $0.value.id == id }), g.board.isFree(at: placed.key), !g.isOver else {
            return .ignored
        }
        guard let first = coopSelection else { coopSelection = id; return .selected }
        if first == id { coopSelection = nil; return .deselected }
        if g.canMatch(first, id) {
            coopSelection = nil
            _ = act(.match(first, id))
            return .ignored   // the move lands (and animates) when the host's apply arrives
        }
        coopSelection = id
        return .invalid
    }

    /// Everything but a tap (and co-op pairs). Returns whether it was accepted / sent.
    @discardableResult
    func act(_ a: CrossPlayAction) -> Bool {
        guard game != nil, let mode = setup?.mode else { return false }
        if mode == .coop {
            if isHost { return hostApply(a, by: meId) }
            switch a {
            case .match(let x, let y): send(.tryOp(op: "match", id: nil, a: x, b: y), hostId)
            case .tap(let id): send(.tryOp(op: "tap", id: id, a: nil, b: nil), hostId)
            case .hint: send(.tryOp(op: "hint", id: nil, a: nil, b: nil), hostId)
            case .shuffle: send(.tryOp(op: "shuffle", id: nil, a: nil, b: nil), hostId)
            case .undo: send(.tryOp(op: "undo", id: nil, a: nil, b: nil), hostId)
            case .rescue: send(.tryOp(op: "rescue", id: nil, a: nil, b: nil), hostId)
            }
            return true
        }
        let ok = exec(a, at: elapsedMs())
        sendProgress()
        bump(); onEvent(.local(a, ok: ok))
        return ok
    }

    private func exec(_ a: CrossPlayAction, at t: UInt64) -> Bool {
        guard var g = game else { return false }
        let ok: Bool
        switch a {
        case .tap(let id):
            if case .ignored = g.tap(id, at: t) { ok = false } else { ok = true }
        case .match(let x, let y): ok = g.tryMatch(x, y, at: t)
        case .hint: ok = g.hint()
        case .shuffle: ok = g.shuffle()
        case .undo: ok = g.undo()
        case .rescue: ok = g.rescue()
        }
        game = g
        return ok
    }

    private static func opName(_ a: CrossPlayAction) -> String {
        switch a {
        case .tap: "tap"
        case .match: "match"
        case .hint: "hint"
        case .shuffle: "shuffle"
        case .undo: "undo"
        case .rescue: "rescue"
        }
    }

    private func hostApply(_ a: CrossPlayAction, by: Int) -> Bool {
        let t = elapsedMs()
        guard exec(a, at: t), let g = game else { return false }
        seq += 1
        var pa: Int?, pb: Int?
        if case .match(let x, let y) = a { pa = x; pb = y; counts[by, default: 0] += 1 }
        selectionResets(after: Self.opName(a))
        send(.apply(seq: seq, op: Self.opName(a), a: pa, b: pb, t: Int(t), by: by, hash: g.stateHash()), nil)
        bump(); onEvent(.apply(by: by, op: Self.opName(a), a: pa, b: pb))
        return true
    }

    private func sendProgress() {
        guard let g = game, setup?.mode == .race else { return }
        let p = TilebreakMsg.Progress(remaining: g.remaining, score: g.score, matches: g.matches,
                                      won: g.didWin, deadlocked: g.didDeadlock, time: Int(elapsedMs()))
        progress[meId] = p
        send(.prog(p), nil)
    }

    /// Re-announce our race progress (after a reconnect or id change).
    func resendProgress() { if game != nil { sendProgress(); bump() } }

    // MARK: sync

    private func requestSync() { resyncs += 1; if !isHost { send(.sync, hostId) } }

    /// A peer joined: the host brings late joiners up to date.
    func peerJoined(_ id: Int) {
        if isHost, game != nil { sendState(to: id, asStart: true) }
    }

    private func sendState(to id: Int, asStart: Bool) {
        guard let g = game, let s = setup else { return }
        let body = Self.body(for: s, state: g.stateJSON(), seq: seq, t: Int(elapsedMs()), counts: counts)
        send(asStart ? .start(body) : .state(body), id)
    }

    // MARK: incoming

    func onMessage(from: Int, _ m: TilebreakMsg) {
        switch m {
        case .start(let b):
            guard from == hostId, let s = CrossPlaySetup(b) else { return }
            _ = begin(s, state: b.state, seq: b.seq ?? 0, t: b.t ?? 0,
                      counts: Self.intKeyed(b.counts))
        case .tryOp(let op, let id, let a, let b):
            guard isHost, setup?.mode == .coop, game != nil else { return }
            let act: CrossPlayAction?
            switch op {
            case "match": act = (a != nil && b != nil) ? .match(a!, b!) : nil
            // No "tap": a tb-apply can't carry the tile id, so guests could never replay it and
            // every spammed tap would force a full resync on every peer.
            case "hint": act = .hint
            case "shuffle": act = .shuffle
            case "undo": act = .undo
            case "rescue": act = .rescue
            default: act = nil
            }
            if let act { _ = hostApply(act, by: from) }
        case .apply(let n, let op, let a, let b, let t, let by, let hash):
            guard from == hostId, setup?.mode == .coop, game != nil else { return }
            if n <= seq { return }
            if n != seq + 1 { desyncs += 1; requestSync(); return }
            let act: CrossPlayAction?
            switch op {
            case "match": act = (a != nil && b != nil) ? .match(a!, b!) : nil
            case "hint": act = .hint
            case "shuffle": act = .shuffle
            case "undo": act = .undo
            case "rescue": act = .rescue
            default: act = nil
            }
            guard let act, exec(act, at: UInt64(max(0, t))), game?.stateHash() == hash else {
                desyncs += 1; requestSync(); return
            }
            seq = n
            if op == "match" { counts[by, default: 0] += 1 }
            selectionResets(after: op)
            if let sel = coopSelection, !isFreeTile(sel) { coopSelection = nil }
            bump(); onEvent(.apply(by: by, op: op, a: a, b: b))
        case .sync:
            if isHost, game != nil { sendState(to: from, asStart: false) }
        case .state(let b):
            guard from == hostId, game != nil, let st = b.state else { return }
            if var g = game, g.restore(json: st) {
                game = g; seq = b.seq ?? 0; counts = Self.intKeyed(b.counts)
                t0 = now() &- UInt64(max(0, b.t ?? 0))
            }
            if let sel = coopSelection, !isFreeTile(sel) { coopSelection = nil }
            bump(); onEvent(.resync)
        case .prog(let p):
            guard setup?.mode == .race else { return }
            progress[from] = p
            bump(); onEvent(.progress(from: from))
        case .unknown: break
        }
    }

    /// A re-deal or undo invalidates any half-made pair.
    private func selectionResets(after op: String) {
        if op == "shuffle" || op == "rescue" || op == "undo" { coopSelection = nil }
    }

    /// The connection came back: catch up on whatever we missed.
    func reconnected() {
        guard game != nil else { return }
        if setup?.mode == .coop { requestSync() } else { sendProgress(); bump() }
    }

    private func isFreeTile(_ id: Int) -> Bool {
        guard let g = game, let p = g.board.tiles.first(where: { $0.value.id == id }) else { return false }
        return g.board.isFree(at: p.key)
    }

    private static func intKeyed(_ d: [String: Int]?) -> [Int: Int] {
        var out: [Int: Int] = [:]
        for (k, v) in d ?? [:] { if let i = Int(k) { out[i] = v } }
        return out
    }

    // MARK: standings

    struct Row: Identifiable, Equatable {
        var id: Int
        var progress: TilebreakMsg.Progress
    }

    /// Race standings: finishers by time, then everyone else by tiles left, then score.
    func standings() -> [Row] {
        progress.map { Row(id: $0.key, progress: $0.value) }.sorted { a, b in
            let x = a.progress, y = b.progress
            if x.won != y.won { return x.won }
            if x.won { return x.time != y.time ? x.time < y.time : a.id < b.id }
            if x.remaining != y.remaining { return x.remaining < y.remaining }
            if x.score != y.score { return x.score > y.score }
            return a.id < b.id
        }
    }
}
