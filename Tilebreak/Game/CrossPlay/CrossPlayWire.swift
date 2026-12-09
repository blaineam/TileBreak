import Foundation
import TetherKit

/// Wire format of a Tilebreak cross-play lobby. Matches
/// `Tether/web/public/tilebreak/net.js` message for message:
///
///     host → all   {k:"tb-start", seed:"<u64>", layout, rules, mode:"coop"|"race" [, state, seq, t, counts]}
///     guest → host {k:"tb-try", op:"match", a, b} | {k:"tb-try", op:"hint"|"shuffle"|"undo"|"rescue"}
///     host → all   {k:"tb-apply", seq, op, a?, b?, t, by, h:"<state hash>"}
///     guest → host {k:"tb-sync"}            host → one {k:"tb-state", …same body as tb-start}
///     race peers   {k:"tb-prog", r, s, m, w, d, t}
///
/// Seeds, state hashes and the state snapshot itself cross as strings (JSON
/// numbers lose u64 precision).
enum TilebreakMsg: GameMessage, Equatable {
    /// `tb-start` (asStart) and `tb-state` share one body.
    struct Body: Equatable, Sendable {
        var seed: String
        var layout: String
        var rules: String
        var mode: String
        var state: String?
        var seq: Int?
        var t: Int?
        var counts: [String: Int]?
    }

    struct Progress: Equatable, Sendable {
        var remaining: Int
        var score: Int
        var matches: Int
        var won: Bool
        var deadlocked: Bool
        var time: Int
    }

    case start(Body)
    case tryOp(op: String, id: Int?, a: Int?, b: Int?)
    case apply(seq: Int, op: String, a: Int?, b: Int?, t: Int, by: Int, hash: String)
    case sync
    case state(Body)
    case prog(Progress)
    /// A kind this build doesn't know (forward compatibility, or another game's traffic).
    case unknown(String)

    private enum K: String, CodingKey {
        case k, seed, layout, rules, mode, state, seq, t, counts
        case op, id, a, b, by, h
        case r, s, m, w, d
    }

    /// JS may hand numbers over as doubles (`1000` vs `1000.0`); accept either.
    private static func int(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int? {
        if let i = try? c.decodeIfPresent(Int.self, forKey: key) { return i }
        // `Int(d)` traps on NaN/inf/out-of-range, so a crafted 1e300 from a peer would crash us.
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return Int(exactly: d.rounded(.towardZero)) }
        return nil
    }

    /// A count or duration from a peer: 0 when missing, negative or absurd (so it is always safe to widen to `UInt64`).
    private static func nonNegative(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int {
        min(max(0, int(c, key) ?? 0), 1_000_000_000_000)
    }

    private static func body(_ c: KeyedDecodingContainer<K>) throws -> Body {
        Body(seed: try c.decode(String.self, forKey: .seed), layout: try c.decode(String.self, forKey: .layout),
             rules: try c.decode(String.self, forKey: .rules), mode: try c.decode(String.self, forKey: .mode),
             state: try c.decodeIfPresent(String.self, forKey: .state), seq: int(c, .seq), t: int(c, .t),
             counts: try? c.decodeIfPresent([String: Int].self, forKey: .counts))
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: K.self)
        switch try c.decode(String.self, forKey: .k) {
        case "tb-start": self = .start(try Self.body(c))
        case "tb-state": self = .state(try Self.body(c))
        case "tb-try":
            self = .tryOp(op: try c.decode(String.self, forKey: .op), id: Self.int(c, .id),
                          a: Self.int(c, .a), b: Self.int(c, .b))
        case "tb-apply":
            guard let seq = Self.int(c, .seq), let t = Self.int(c, .t), let by = Self.int(c, .by) else {
                throw DecodingError.dataCorruptedError(forKey: .seq, in: c, debugDescription: "tb-apply")
            }
            self = .apply(seq: seq, op: try c.decode(String.self, forKey: .op), a: Self.int(c, .a), b: Self.int(c, .b),
                          t: t, by: by, hash: try c.decode(String.self, forKey: .h))
        case "tb-sync": self = .sync
        case "tb-prog":
            // Peer-supplied: a negative time/count would trap the `UInt64(...)` formatting in the UI.
            self = .prog(Progress(remaining: Self.nonNegative(c, .r), score: Self.int(c, .s) ?? 0,
                                  matches: Self.nonNegative(c, .m), won: (try? c.decodeIfPresent(Bool.self, forKey: .w)) ?? false,
                                  deadlocked: (try? c.decodeIfPresent(Bool.self, forKey: .d)) ?? false,
                                  time: Self.nonNegative(c, .t)))
        case let other: self = .unknown(other)
        }
    }

    private static func encode(_ b: Body, kind: String, _ e: Encoder) throws {
        var c = e.container(keyedBy: K.self)
        try c.encode(kind, forKey: .k)
        try c.encode(b.seed, forKey: .seed); try c.encode(b.layout, forKey: .layout)
        try c.encode(b.rules, forKey: .rules); try c.encode(b.mode, forKey: .mode)
        try c.encodeIfPresent(b.state, forKey: .state); try c.encodeIfPresent(b.seq, forKey: .seq)
        try c.encodeIfPresent(b.t, forKey: .t); try c.encodeIfPresent(b.counts, forKey: .counts)
    }

    func encode(to e: Encoder) throws {
        switch self {
        case .start(let b): try Self.encode(b, kind: "tb-start", e)
        case .state(let b): try Self.encode(b, kind: "tb-state", e)
        case .tryOp(let op, let id, let a, let b):
            var c = e.container(keyedBy: K.self)
            try c.encode("tb-try", forKey: .k); try c.encode(op, forKey: .op)
            try c.encodeIfPresent(id, forKey: .id); try c.encodeIfPresent(a, forKey: .a); try c.encodeIfPresent(b, forKey: .b)
        case .apply(let seq, let op, let a, let b, let t, let by, let hash):
            var c = e.container(keyedBy: K.self)
            try c.encode("tb-apply", forKey: .k); try c.encode(seq, forKey: .seq); try c.encode(op, forKey: .op)
            try c.encodeIfPresent(a, forKey: .a); try c.encodeIfPresent(b, forKey: .b)
            try c.encode(t, forKey: .t); try c.encode(by, forKey: .by); try c.encode(hash, forKey: .h)
        case .sync:
            var c = e.container(keyedBy: K.self); try c.encode("tb-sync", forKey: .k)
        case .prog(let p):
            var c = e.container(keyedBy: K.self)
            try c.encode("tb-prog", forKey: .k); try c.encode(p.remaining, forKey: .r); try c.encode(p.score, forKey: .s)
            try c.encode(p.matches, forKey: .m); try c.encode(p.won, forKey: .w); try c.encode(p.deadlocked, forKey: .d)
            try c.encode(p.time, forKey: .t)
        case .unknown(let k):
            var c = e.container(keyedBy: K.self); try c.encode(k, forKey: .k)
        }
    }
}
