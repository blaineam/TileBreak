import Foundation

struct HighScoreEntry: Codable, Sendable, Hashable, Identifiable {
    let id: UUID
    let layoutId: Layout.ID
    let score: Int
    let elapsedSeconds: Double
    let bestCombo: Int
    let matches: Int
    /// Which mode produced this score. Legacy records decode as
    /// `.classic`, which is correct — Arcade did not exist when they
    /// were written.
    let mode: GameMode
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
         elapsedSeconds: Double, bestCombo: Int, matches: Int,
         mode: GameMode? = nil, date: Date? = Date()) {
        self.id = id
        self.layoutId = layoutId
        self.score = score
        self.elapsedSeconds = elapsedSeconds
        self.bestCombo = bestCombo
        self.matches = matches
        self.mode = mode ?? LayoutCatalog.mode(for: layoutId)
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
        // Records written before Arcade existed carry no mode; infer it
        // from the layout, which is unambiguous because layout IDs are
        // unique across modes.
        mode = try c.decodeIfPresent(GameMode.self, forKey: .mode)
            ?? LayoutCatalog.mode(for: layoutId)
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

    // MARK: - Per-mode

    /// Every entry recorded in a mode, best score first. Modes are kept
    /// apart so a 48-tile Arcade clear never outranks a 144-tile Classic
    /// one in the same table.
    func entries(for mode: GameMode) -> [HighScoreEntry] {
        mode.layouts
            .flatMap { entries(for: $0.id) }
            .sorted { $0.score > $1.score }
    }

    func bestEntry(for mode: GameMode) -> HighScoreEntry? {
        entries(for: mode).first
    }

    /// Total completed games in a mode.
    func gamesPlayed(in mode: GameMode) -> Int {
        entries(for: mode).count
    }

    /// Distinct layouts of a mode the player has cleared at least once.
    func layoutsCleared(in mode: GameMode) -> Set<Layout.ID> {
        Set(mode.layouts.map(\.id).filter { !entries(for: $0).isEmpty })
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
