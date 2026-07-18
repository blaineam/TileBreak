import Foundation

struct HighScoreEntry: Codable, Sendable, Hashable, Identifiable {
    let id: UUID
    let layoutId: Layout.ID
    let score: Int
    let elapsedSeconds: Double
    let bestCombo: Int
    let matches: Int
    /// When this score was set.
    ///
    /// Optional purely for decode resilience. Every entry this app has
    /// ever written carries a date (the field has been present and
    /// non-optional since the initial commit), so in practice no stored
    /// record is dateless — but decoding leniently means a truncated or
    /// hand-edited file degrades to "date unknown" instead of throwing
    /// away the player's entire high-score table. A nil date is rendered
    /// honestly as "previously"; it is never backfilled with a guess.
    let date: Date?

    init(id: UUID = UUID(), layoutId: Layout.ID, score: Int,
         elapsedSeconds: Double, bestCombo: Int, matches: Int, date: Date? = Date()) {
        self.id = id
        self.layoutId = layoutId
        self.score = score
        self.elapsedSeconds = elapsedSeconds
        self.bestCombo = bestCombo
        self.matches = matches
        self.date = date
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        layoutId = try c.decode(Layout.ID.self, forKey: .layoutId)
        score = try c.decode(Int.self, forKey: .score)
        elapsedSeconds = try c.decode(Double.self, forKey: .elapsedSeconds)
        bestCombo = try c.decode(Int.self, forKey: .bestCombo)
        matches = try c.decode(Int.self, forKey: .matches)
        date = try c.decodeIfPresent(Date.self, forKey: .date)
    }

    /// Locale-aware, e.g. "3 Jun 2026" / "Jun 3, 2026". Nil when the
    /// record predates dating (see `date`).
    var formattedDate: String? {
        date?.formatted(date: .abbreviated, time: .omitted)
    }

    /// Human phrasing for the end screen: a date when we have one, an
    /// honest "previously" when we don't.
    var whenDescription: String {
        formattedDate ?? "previously"
    }
}

/// Per-layout top-10 ledger.
struct HighScoreList: Codable, Sendable {
    private var byLayout: [Layout.ID: [HighScoreEntry]] = [:]
    static let maxPerLayout = 10

    func entries(for layout: Layout.ID) -> [HighScoreEntry] {
        (byLayout[layout] ?? []).sorted { $0.score > $1.score }
    }

    func bestScore(for layout: Layout.ID) -> Int? {
        bestEntry(for: layout)?.score
    }

    /// Top entry for a layout — carries the date the best was set, which
    /// the end-of-game screen shows alongside the comparison.
    func bestEntry(for layout: Layout.ID) -> HighScoreEntry? {
        entries(for: layout).first
    }

    /// Fastest clear for a layout. Ranked separately from score because
    /// a high-scoring game and a fast game are rarely the same game.
    func bestTimeEntry(for layout: Layout.ID) -> HighScoreEntry? {
        entries(for: layout).min { $0.elapsedSeconds < $1.elapsedSeconds }
    }

    /// Highest combo reached on a layout.
    func bestComboEntry(for layout: Layout.ID) -> HighScoreEntry? {
        entries(for: layout).max { $0.bestCombo < $1.bestCombo }
    }

    /// Inserts an entry, keeping only the top ``maxPerLayout`` per layout.
    /// Returns the entry's rank (1-based) if it made the cut, else nil.
    mutating func insert(_ entry: HighScoreEntry) -> Int? {
        var list = entries(for: entry.layoutId)
        list.append(entry)
        list.sort { $0.score > $1.score }
        if list.count > Self.maxPerLayout {
            list = Array(list.prefix(Self.maxPerLayout))
        }
        byLayout[entry.layoutId] = list
        guard let rank = list.firstIndex(of: entry) else { return nil }
        return rank + 1
    }
}
