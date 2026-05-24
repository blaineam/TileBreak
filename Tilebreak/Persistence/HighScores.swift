import Foundation

struct HighScoreEntry: Codable, Sendable, Hashable, Identifiable {
    let id: UUID
    let layoutId: Layout.ID
    let score: Int
    let elapsedSeconds: Double
    let bestCombo: Int
    let matches: Int
    let date: Date

    init(id: UUID = UUID(), layoutId: Layout.ID, score: Int,
         elapsedSeconds: Double, bestCombo: Int, matches: Int, date: Date = Date()) {
        self.id = id
        self.layoutId = layoutId
        self.score = score
        self.elapsedSeconds = elapsedSeconds
        self.bestCombo = bestCombo
        self.matches = matches
        self.date = date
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
        entries(for: layout).first?.score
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
