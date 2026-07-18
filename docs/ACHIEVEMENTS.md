# Achievements

19 achievements, tracked locally on device.

## How they are defined

`Tilebreak/Game/Model/Achievement.swift` holds the catalog. Each entry
is a title, a detail string shown whether locked or unlocked, an SF
Symbol, an optional `GameMode`, and a predicate:

```swift
let isSatisfied: @Sendable (AchievementContext) -> Bool
```

`AchievementContext` is the only thing a predicate can see. It carries
the `GameResult` that just finished plus the running totals kept by
`AchievementProgress` — clears per mode, layouts cleared, day streak,
tool-free streak.

That narrowness is deliberate. A predicate can only be written in terms
of values the game actually produces, which makes it structurally hard
to define an achievement that nothing can ever unlock.
`AchievementTests.test_everyAchievementIsAttainable` drives a synthetic
career through `AchievementProgress.record` and fails if any achievement
is still locked at the end, so an unreachable goal breaks the build.

## How they are stored

`AchievementProgress` (in `Tilebreak/Persistence/AchievementStore.swift`)
is a `Codable` struct written to `achievements.json` in the app's
Documents directory, alongside `high_scores.json` and `saved_game.json`.

It records unlock timestamps plus the cumulative counters the rules
need. Unlock dates are surfaced in the gallery ("Unlocked Jun 3, 2026").

One wrinkle when inspecting the file by hand: `unlocked`,
`gamesFinished` and `clears` are dictionaries keyed by String-raw enums,
and Swift does not give such keys `CodingKeyRepresentable`
automatically. They therefore serialise as flat alternating
`[key, value, key, value]` JSON **arrays**, not objects. This is
functional and round-trip tested, but it does surprise you the first
time you open the file.

## How they are unlocked

`GameView` calls `recordAchievements()` when a game ends — on a win, and
also when the player confirms a dead end. Losses matter: games-played
and day-streak counters would be wrong without them, and a tool-free run
should break when a board beats you. A `didRecordResult` flag keeps a
single finished game from being recorded twice.

`AchievementProgress.record` folds the result in and returns only the
achievements newly unlocked, so the end-of-game overlay announces each
one exactly once.

## Game Center

These are **local only**.

Tilebreak uses Game Center for leaderboards (`GameCenterService`), but
Game Center *achievements* are a separate feature that requires
achievement definitions to be created in App Store Connect first.
Reporting a `GKAchievement` whose identifier ASC does not recognise
fails silently — the call succeeds and nothing appears — so wiring the
code up before the definitions exist would look like it worked while
doing nothing.

To add Game Center achievements later:

1. Create an achievement definition in App Store Connect for each
   `Achievement.ID`, reusing the raw values as identifiers.
2. Add them to `AppStore/gamecenter.json` alongside the leaderboards.
3. Report from `AchievementProgress.record`'s return value — each
   unlocked achievement maps to a `GKAchievement` with
   `percentComplete = 100`, submitted via `GKAchievement.report`.
4. Keep the local store as the source of truth so unlocks still work
   offline and for players who never sign in.

Step 1 is the gating item and is not a code change.

## Adding an achievement

1. Add a case to `Achievement.ID`.
2. Add a catalog entry with a predicate over `AchievementContext`.
3. If the predicate needs state the context does not expose yet, add it
   to `AchievementContext` *and* to `AchievementProgress` — a rule can
   only depend on something the store actually tracks.
4. `test_everyAchievementIsAttainable` will fail until the synthetic
   career in that test exercises the new rule. That failure is the
   feature: it forces you to demonstrate the achievement is reachable.
