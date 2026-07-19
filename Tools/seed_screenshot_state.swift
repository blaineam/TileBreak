// Generates high_scores.json + achievements.json for the App Store capture rig.
//
// The types below MIRROR the app's persisted shapes exactly (same property
// names, same declared types), so JSONEncoder emits byte-compatible output.
// This matters because Swift encodes dictionaries keyed by a String-raw-value
// enum as a FLAT ARRAY of alternating keys/values, not as a JSON object —
// hand-writing that shape is where a seed silently fails to decode.

import Foundation

enum LayoutID: String, Codable {
    case garden, pyramid, turtle, cross, diamond, tower, bricks
    case blossom, lantern, bridge, kite
    case pebble, domino, torii, chevron, ladder, arch
    case ring, plus, hourglass, steps, crown, mosaic
}

enum Mode: String, Codable { case classic, arcade }

struct Entry: Codable {
    let id: UUID
    let layoutId: LayoutID
    let score: Int
    let elapsedSeconds: Double
    let bestCombo: Int
    let matches: Int
    let mode: Mode
    let date: Date?
}

struct ScoreList: Codable {
    var byLayout: [LayoutID: [Entry]] = [:]
}

enum AchID: String, Codable {
    case firstClear, tenClears, fiftyClears
    case arcadeSprint, arcadeBlitz, classicSpeedrun
    case flawless, noUndoClassic, toolFreeStreak
    case combo8, combo12
    case everyArcadeLayout, everyClassicLayout, bothModes
    case score25k, arcadeScore15k
    case threeDayStreak, sevenDayStreak, comebackClear
}

struct Progress: Codable {
    var unlocked: [AchID: Date] = [:]
    var gamesFinished: [Mode: Int] = [:]
    var clears: [Mode: Int] = [:]
    var layoutsCleared: Set<LayoutID> = []
    var toolFreeStreak: Int = 0
    var dayStreak: Int = 0
    var lastPlayedDay: Date?
}

func daysAgo(_ n: Int) -> Date {
    Calendar.current.date(byAdding: .day, value: -n, to: Date())!
}

// MARK: - High scores

func e(_ layout: LayoutID, _ mode: Mode, _ score: Int, _ secs: Double,
       _ combo: Int, _ matches: Int, _ ago: Int) -> Entry {
    Entry(id: UUID(), layoutId: layout, score: score, elapsedSeconds: secs,
          bestCombo: combo, matches: matches, mode: mode, date: daysAgo(ago))
}

var scores = ScoreList()

// Classic — Garden is the layout the Classic scores shot lands on. A full
// table reads as a real player's history rather than a seeded stub.
scores.byLayout[.garden] = [
    e(.garden, .classic, 26_480, 512, 9, 72, 2),
    e(.garden, .classic, 24_150, 554, 8, 72, 6),
    e(.garden, .classic, 22_900, 602, 7, 72, 12),
    e(.garden, .classic, 21_340, 680, 6, 72, 19),
    e(.garden, .classic, 19_875, 725, 6, 72, 26),
    e(.garden, .classic, 18_220, 824, 5, 72, 33),
    e(.garden, .classic, 16_940, 902, 5, 72, 41),
]
scores.byLayout[.pyramid] = [
    e(.pyramid, .classic, 23_610, 588, 8, 72, 9),
    e(.pyramid, .classic, 20_450, 671, 6, 72, 21),
]
scores.byLayout[.turtle] = [
    e(.turtle, .classic, 22_180, 640, 7, 72, 15),
]

// Arcade — Blossom is the layout the Arcade scores shot lands on.
scores.byLayout[.blossom] = [
    e(.blossom, .arcade, 15_940, 228, 11, 36, 1),
    e(.blossom, .arcade, 14_610, 252, 9, 36, 4),
    e(.blossom, .arcade, 13_880, 275, 8, 36, 9),
    e(.blossom, .arcade, 12_450, 301, 7, 36, 15),
    e(.blossom, .arcade, 11_720, 326, 6, 36, 22),
    e(.blossom, .arcade, 10_980, 358, 6, 36, 30),
]
scores.byLayout[.torii] = [
    e(.torii, .arcade, 8_420, 141, 8, 15, 3),
    e(.torii, .arcade, 7_650, 166, 6, 15, 11),
]
scores.byLayout[.crown] = [
    e(.crown, .arcade, 13_120, 244, 9, 32, 7),
]
scores.byLayout[.pebble] = [
    e(.pebble, .arcade, 6_300, 96, 7, 12, 5),
]

// MARK: - Achievements

// 13 of 19: enough gold to look earned, enough locks that the gallery still
// shows what's left to chase (which is the screen's whole point).
let unlockedIDs: [(AchID, Int)] = [
    (.firstClear, 44), (.tenClears, 18), (.arcadeSprint, 9),
    (.classicSpeedrun, 12), (.flawless, 6), (.noUndoClassic, 15),
    (.combo8, 20), (.combo12, 1), (.bothModes, 30), (.score25k, 2),
    (.arcadeScore15k, 1), (.threeDayStreak, 4), (.comebackClear, 8),
]

var progress = Progress()
for (id, ago) in unlockedIDs { progress.unlocked[id] = daysAgo(ago) }
progress.gamesFinished = [.classic: 38, .arcade: 27]
progress.clears = [.classic: 21, .arcade: 19]
progress.layoutsCleared = [.garden, .pyramid, .turtle, .blossom, .torii, .crown, .pebble]
progress.toolFreeStreak = 3
progress.dayStreak = 4
progress.lastPlayedDay = Calendar.current.startOfDay(for: daysAgo(1))

// MARK: - Write

let out = CommandLine.arguments[1]
let enc = JSONEncoder()
try enc.encode(scores).write(to: URL(fileURLWithPath: out + "/high_scores.json"))
try enc.encode(progress).write(to: URL(fileURLWithPath: out + "/achievements.json"))
print("wrote high_scores.json + achievements.json to \(out)")
