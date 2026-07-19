# Achievements

19 achievements, tracked locally on device and mirrored to Game Center.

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

Unlocks are **mirrored to Game Center**, with the local record staying
the source of truth.

The definitions now exist in App Store Connect — all 19, created from
`AppStore/gamecenter.json` by `rocket gc Tilebreak`. That was the gating
item, because `GKAchievement.report` fails *silently* on an identifier
ASC does not recognise: the call succeeds and nothing appears, so code
wired up ahead of the definitions would look like it worked while doing
nothing.

How it hangs together:

- `GameCenterID.achievement(_:)` maps each `Achievement.ID` to its
  vendor identifier (`tilebreak.achievement.<snake_case>`) through an
  exhaustive `switch`, so adding a case without an identifier is a
  compile error.
- `GameView.recordAchievements()` writes the local record first, then
  hands the newly-unlocked list to
  `GameCenterService.report(unlocked:)`. Every Tilebreak achievement is
  all-or-nothing, so `percentComplete` is always 100 — a partially
  complete `GKAchievement` would be a second, competing source of truth.
- `GameCenterService.syncAchievements(from:)` runs on every successful
  authentication and re-reports everything already unlocked. This is
  what covers the player who unlocked things *before* signing in, or who
  signs in on a new device; re-reporting is a no-op on Apple's side.

Declining Game Center costs nothing but the online profile. Nothing in
`AchievementProgress` consults `GameCenterService`, and the gallery,
unlock banner and unlock dates are all driven from the local store.

### Guarding against silent drift

Because a wrong identifier is indistinguishable from a working
integration at runtime, `GameCenterIDTests` diffs the identifiers in
`GameCenterID` against `AppStore/gamecenter.json` in both directions and
fails on any mismatch. It also checks that ASC's player-facing name and
description match the in-app title and detail, and that total
achievement points stay inside Apple's 1000-point budget (currently
910). This guard is verified to work: injecting a one-character typo
into a single identifier turns the suite red and names the drifted ID.

## Adding an achievement

1. Add a case to `Achievement.ID`.
2. Add a catalog entry with a predicate over `AchievementContext`.
3. If the predicate needs state the context does not expose yet, add it
   to `AchievementContext` *and* to `AchievementProgress` — a rule can
   only depend on something the store actually tracks.
4. `test_everyAchievementIsAttainable` will fail until the synthetic
   career in that test exercises the new rule. That failure is the
   feature: it forces you to demonstrate the achievement is reachable.
