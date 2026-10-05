import XCTest
@testable import Tilebreak

/// Day-streak arithmetic at the edges: clocks that go backwards, DST
/// transitions and gaps.
@MainActor
final class AchievementStreakEdgeTests: XCTestCase {

    private func result(at date: Date, won: Bool = true, tools: Bool = false) -> GameResult {
        GameResult(mode: .classic, layoutId: .garden, won: won, score: 1_000,
                   elapsedSeconds: 600, bestCombo: 2, matches: 72,
                   undosUsed: tools ? 1 : 0, hintsUsed: 0, shufflesUsed: 0,
                   startingTileCount: 144, finishedAt: date)
    }

    private func calendar(_ tz: String) throws -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(identifier: tz))
        return cal
    }

    private func date(_ cal: Calendar, _ y: Int, _ m: Int, _ d: Int,
                      _ h: Int, _ min: Int = 0) throws -> Date {
        try XCTUnwrap(cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min)))
    }

    func test_aResultFromAnEarlierDay_leavesTheStreakAlone() throws {
        let cal = try calendar("UTC")
        var p = AchievementProgress()
        _ = p.record(result(at: try date(cal, 2026, 5, 10, 12)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 5, 11, 12)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 2)
        let last = p.lastPlayedDay

        // Device clock wound back a week.
        _ = p.record(result(at: try date(cal, 2026, 5, 4, 12)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 2)
        XCTAssertEqual(p.lastPlayedDay, last)

        // And the streak carries on from the real latest day.
        _ = p.record(result(at: try date(cal, 2026, 5, 12, 9)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 3)
    }

    func test_severalGamesInOneDay_countOnce() throws {
        let cal = try calendar("UTC")
        var p = AchievementProgress()
        for hour in [0, 8, 23] {
            _ = p.record(result(at: try date(cal, 2026, 5, 10, hour, 30)), calendar: cal)
        }
        XCTAssertEqual(p.dayStreak, 1)
        XCTAssertEqual(p.gamesFinished[.classic], 3)
    }

    func test_aMissedDay_resetsTheStreakToOne() throws {
        let cal = try calendar("UTC")
        var p = AchievementProgress()
        _ = p.record(result(at: try date(cal, 2026, 5, 10, 12)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 5, 11, 12)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 5, 13, 12)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 1)
    }

    /// Spring forward: the local day of the transition is only 23 hours
    /// long. Late on the 7th and late on the 8th are consecutive days.
    func test_springForward_isStillConsecutiveDays() throws {
        let cal = try calendar("America/New_York")
        var p = AchievementProgress()
        _ = p.record(result(at: try date(cal, 2026, 3, 7, 23, 30)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 3, 8, 23, 15)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 3, 9, 0, 10)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 3)
    }

    /// Fall back: the local day is 25 hours long. Just after midnight on
    /// the 31st and just before midnight on 1 Nov are still one day apart,
    /// even though ~48 real hours separate them.
    func test_fallBack_isStillConsecutiveDays() throws {
        let cal = try calendar("America/New_York")
        var p = AchievementProgress()
        _ = p.record(result(at: try date(cal, 2026, 10, 31, 0, 5)), calendar: cal)
        _ = p.record(result(at: try date(cal, 2026, 11, 1, 23, 55)), calendar: cal)
        XCTAssertEqual(p.dayStreak, 2)
    }

    func test_aDeadEnd_stillCountsTowardTheDayStreak_butBreaksToolFreeRuns() throws {
        let cal = try calendar("UTC")
        var p = AchievementProgress()
        _ = p.record(result(at: try date(cal, 2026, 5, 10, 12)), calendar: cal)
        XCTAssertEqual(p.toolFreeStreak, 1)
        _ = p.record(result(at: try date(cal, 2026, 5, 11, 12), won: false), calendar: cal)
        XCTAssertEqual(p.dayStreak, 2)
        XCTAssertEqual(p.toolFreeStreak, 0)
        XCTAssertEqual(p.clears[.classic], 1)
        XCTAssertEqual(p.gamesFinished[.classic], 2)
    }
}
