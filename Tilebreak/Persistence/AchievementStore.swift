import Foundation

/// Persisted achievement progress — the source of truth for what's
/// unlocked.
///
/// These unlocks are also mirrored to Game Center (the definitions now
/// exist in App Store Connect; see `AppStore/gamecenter.json` and
/// ``GameCenterID``). The direction matters: this record is written
/// first and drives the UI, and `GameCenterService` pushes the same
/// facts outward afterwards. A player who declines Game Center, is
/// offline, or is signed out keeps the full achievement experience —
/// only the online profile goes unupdated, and it's backfilled the next
/// time they authenticate.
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

    #if DEBUG
    /// Debug-only fixture seam (UI-test mode): a record with exactly these
    /// unlocks and nothing else. Compiled out of Release.
    init(debugUnlocked: [Achievement.ID: Date]) {
        self.unlocked = debugUnlocked
    }
    #endif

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
        let url = url(for: achievementsFile)
        guard let data = try? Data(contentsOf: url),
              let progress = try? JSONDecoder().decode(AchievementProgress.self, from: data)
        else { return AchievementProgress() }
        return progress
    }

    static func saveAchievements(_ progress: AchievementProgress) {
        let url = url(for: achievementsFile)
        if let data = try? JSONEncoder().encode(progress) {
            try? data.write(to: url, options: [.atomic])
        }
    }
}
