import Foundation

/// Persisted achievement progress.
///
/// Local-only. Tilebreak has Game Center *leaderboards*, but no Game
/// Center achievements: those require achievement definitions to be
/// created in App Store Connect first, and reporting a `GKAchievement`
/// with an identifier that ASC doesn't know about fails silently. Adding
/// the definitions is an ASC-side task, so the unlock state lives on
/// device and `GameCenterService` is untouched. See docs/ACHIEVEMENTS.md
/// for what wiring these to Game Center would involve.
struct AchievementProgress: Codable, Sendable {
    /// Unlock timestamps, keyed by achievement.
    private(set) var unlocked: [Achievement.ID: Date] = [:]

    /// Finished games per mode (won or not).
    private(set) var gamesFinished: [GameMode: Int] = [:]
    /// Cleared games per mode.
    private(set) var clears: [GameMode: Int] = [:]
    /// Every layout cleared at least once.
    private(set) var layoutsCleared: Set<Layout.ID> = []
    /// Consecutive clears with no tools used.
    private(set) var toolFreeStreak: Int = 0
    /// Consecutive calendar days with at least one finished game.
    private(set) var dayStreak: Int = 0
    /// Day of the most recent finished game, for streak arithmetic.
    private(set) var lastPlayedDay: Date?

    init() {}

    func isUnlocked(_ id: Achievement.ID) -> Bool { unlocked[id] != nil }
    func unlockDate(_ id: Achievement.ID) -> Date? { unlocked[id] }

    var unlockedCount: Int { unlocked.count }

    /// Folds a finished game into the record and returns the
    /// achievements newly unlocked by it (already-unlocked ones are
    /// never returned twice, so the UI can announce only what's new).
    mutating func record(_ result: GameResult,
                         calendar: Calendar = .current) -> [Achievement] {
        gamesFinished[result.mode, default: 0] += 1
        if result.won {
            clears[result.mode, default: 0] += 1
            layoutsCleared.insert(result.layoutId)
            toolFreeStreak = result.usedNoTools ? toolFreeStreak + 1 : 0
        } else {
            // A board you couldn't finish breaks a "no tools" run.
            toolFreeStreak = 0
        }
        updateDayStreak(finishedAt: result.finishedAt, calendar: calendar)

        let context = AchievementContext(
            result: result,
            gamesFinished: gamesFinished,
            clears: clears,
            layoutsCleared: layoutsCleared,
            dayStreak: dayStreak,
            toolFreeStreak: toolFreeStreak
        )

        var newlyUnlocked: [Achievement] = []
        for achievement in AchievementCatalog.all
        where !isUnlocked(achievement.id) && achievement.isSatisfied(context) {
            unlocked[achievement.id] = result.finishedAt
            newlyUnlocked.append(achievement)
        }
        return newlyUnlocked
    }

    /// Day streak counts consecutive calendar days with at least one
    /// finished game. Same day = no change; next day = extend; a gap
    /// resets to 1. Going backwards (clock changed, or a stale result)
    /// leaves the streak alone rather than corrupting it.
    private mutating func updateDayStreak(finishedAt: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: finishedAt)
        guard let last = lastPlayedDay else {
            dayStreak = 1
            lastPlayedDay = today
            return
        }
        let lastDay = calendar.startOfDay(for: last)
        guard today > lastDay else { return }   // same day, or older
        let gap = calendar.dateComponents([.day], from: lastDay, to: today).day ?? 0
        dayStreak = gap == 1 ? dayStreak + 1 : 1
        lastPlayedDay = today
    }
}

extension PersistenceStore {
    private static var achievementsFile: String { "achievements.json" }

    static func loadAchievements() -> AchievementProgress {
        let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(achievementsFile)
        guard let data = try? Data(contentsOf: url),
              let progress = try? JSONDecoder().decode(AchievementProgress.self, from: data)
        else { return AchievementProgress() }
        return progress
    }

    static func saveAchievements(_ progress: AchievementProgress) {
        let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(achievementsFile)
        if let data = try? JSONEncoder().encode(progress) {
            try? data.write(to: url, options: [.atomic])
        }
    }
}
