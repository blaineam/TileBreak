import Foundation

/// Tiny JSON-on-disk persistence. SwiftData is overkill for two small
/// records; this keeps the dependency surface minimal and the data files
/// easy to inspect on device.
enum PersistenceStore {
    private static let savedGameFile = "saved_game.json"
    private static let highScoresFile = "high_scores.json"

    /// Test seam: when set, every JSON file lives here instead of the
    /// app's Documents directory. Always nil in the shipping app.
    nonisolated(unsafe) static var directoryOverride: URL?

    private static var documentsDir: URL {
        directoryOverride
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static func url(for name: String) -> URL {
        documentsDir.appendingPathComponent(name)
    }

    // MARK: - Saved game

    static func loadSavedGame() -> SavedGame? {
        let url = url(for: savedGameFile)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SavedGame.self, from: data)
    }

    static func saveGame(_ snapshot: SavedGame) {
        let url = url(for: savedGameFile)
        do {
            let data = try JSONEncoder().encode(snapshot)
            try data.write(to: url, options: [.atomic])
        } catch {
            // Persistence is best-effort; never crash on disk errors.
        }
    }

    static func clearSavedGame() {
        let url = url(for: savedGameFile)
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - High scores

    static func loadHighScores() -> HighScoreList {
        let url = url(for: highScoresFile)
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode(HighScoreList.self, from: data)
        else { return HighScoreList() }
        return list
    }

    static func saveHighScores(_ list: HighScoreList) {
        let url = url(for: highScoresFile)
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: url, options: [.atomic])
        }
    }
}
