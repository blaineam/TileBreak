# Changelog

All notable changes to Tilebreak are documented here.

## [1.3.0] - 2026-07-18

Variety pass: a new mode, Game Center achievements and per-mode
leaderboards, and a timer correctness fix.

### Added
- **Arcade mode** — four layouts at 48-72 tiles (Blossom 72, Lantern 60,
  Kite 52, Bridge 48) on grids no wider than 6 columns, so tiles render
  considerably larger than Classic's 144. Selectable from the home screen
  or Settings. Scores, bests and achievements are tracked separately per
  mode, and each mode remembers its own layout choice.
- **Tile count is now a layout parameter.** `Layout` carries `tileCount`
  and `mode`, and `SolvableGenerator` deals to whatever a layout declares
  instead of requiring exactly 144. A new board is now a handful of
  numbers via the new `LayoutCatalog.stack(_:)` builder.
- **Achievements** — 19 achievements across speed, precision, combos,
  exploration, score and persistence, with a gallery showing locked
  goals and unlock dates. Unlocks are stored locally and **mirrored to
  Game Center**; the local record stays the source of truth, so a player
  who declines Game Center keeps the full experience and their profile
  is backfilled the next time they sign in. See `docs/ACHIEVEMENTS.md`.
- **Per-mode Game Center leaderboards.** Classic keeps the three
  original boards (best score, fastest clear, best combo) — every entry
  already on them is a Classic score, so history carries over intact.
  Each **Arcade layout gets its own** score and time boards: Arcade
  layouts run 48-72 tiles, so a shared board would rank Bridge (48)
  above everything else permanently. Eleven boards in total; Arcade and
  Classic scores can no longer mix.
- **Leaderboard routing is unit-tested.** Which boards a finished game
  reports to — and the rule that a *time* is only ever posted for a win,
  since a board that deadlocked at 40 seconds is not a 40-second clear —
  now lives in `GameCenterID` and is covered by tests, rather than being
  an incidental consequence of where the submit call happened to sit.
- **`Tools/generate_gamecenter_art.swift`** — generates the 512x512
  artwork ASC requires per leaderboard and achievement, reusing each
  achievement's own SF Symbol so Game Center and the in-app list match.
- **Previous-best dates on the game-over screen** — stat rows now read
  "best 12,340 · Jun 3, 2026", and "new best · was 12,340 (Jun 3, 2026)"
  when beaten.
- **`docs/VARIETY.md`** — proposals for further replayability (daily
  seeded challenges, rotating modifiers, unlockable sets, procedural
  layouts, progression), each with an effort estimate and a
  recommendation. A menu, not a commitment.

### Fixed
- **"Challenge a friend" no longer posts Arcade scores to the Classic
  leaderboard.** The button appeared after any win and submitted through
  a Classic-only path, so an Arcade clear wrote a 48-72 tile score onto
  the 144-tile Classic board — invisibly and permanently. The challenge
  definition is backed by the Classic Best Score board, so the button is
  now offered only after a Classic win, and all submission is routed by
  mode. A regression test asserts no Arcade result can address a Classic
  board by any route.

- **The game clock no longer counts time spent away from the game.**
  Backgrounding a game at 0:04 and returning a minute later showed 1:04
  with the Paused overlay up the whole time. Two causes: `isPaused`'s
  `didSet` re-stamped the pause start on every assignment (and iOS
  delivers `.inactive` on the way *into* the foreground as well as out
  of it, so returning banked the whole background interval as play
  time), and elapsed time was derived from a single start date so any
  unobserved wall-clock gap leaked in. Elapsed is now an explicit
  accumulated model with idempotent transitions, and pausing is driven
  by `willResignActiveNotification` rather than `scenePhase` alone —
  `scenePhase` can arrive up to ~30s late, and never fires at all on a
  background launch. Navigating away now stops the clock too.
- **The speed bonus is no longer eroded by paused time** — match timing
  is measured in elapsed game time rather than wall clock.

### Changed
- The game-over screen's best-comparison now comes from the local
  high-score ledger rather than Game Center. Game Center's leaderboard
  fetch returns a score with no date, so it cannot answer "when"; local
  records have carried a date since the initial commit and work offline.
  Game Center submission, leaderboards and challenges are unchanged.

## [1.2.0] — Unreleased

OS 26 adoption pass.

### Added
- **Code-coverage gate**: `scripts/coverage-check.sh` (wired into local CI
  via `.local-ci.conf` `PREBUILD_CMD`) regenerates the project with
  xcodegen, runs the hermetic TilebreakTests suite with coverage, and
  fails the pipeline if app-logic line coverage drops below 75% (measured
  77.1-77.2%; ratchet -- raise as coverage grows, never lower). UI view
  bodies, SpriteKit scene nodes, theme renderers, and device-framework
  service wrappers are explicitly excluded; Game/Model, Game/Rules,
  Game/Scoring, and Persistence all count. Skips cleanly when no iOS
  simulator runtime is available.
- **GameState + ScoreEngine tests**: 6 hermetic tests covering the full
  tap/select/match/score state machine, combo breaks on invalid pairs,
  undo restore + penalties, hint highlighting + cost, snapshot/restore
  roundtrip, and the ScoreEngine multiplier/award math (GameState 0% ->
  73%, ScoreEngine 0% -> 100%; app-logic 55.6% -> 77.1%).

### Changed
- **Game Center dashboard/leaderboards now use `GKAccessPoint.trigger`** —
  the iOS 26 replacement for the deprecated `GKGameCenterViewController` +
  `GKGameCenterControllerDelegate` (the system now owns presentation and
  dismissal). Same sheets, no deprecated API.
- **Score challenges migrated to the iOS 26 Challenges system.** The
  deprecated `challengeComposeController` flow (submit → wait → reload
  entry → compose) is replaced by `GKChallengeDefinition` + the system
  challenge-creation sheet (`GKAccessPoint.trigger(challengeDefinitionID:)`).
  The "Beat My Score" definition (`tilebreak.challenge.best_score`, backed
  by the Best Score leaderboard, repeatable) is configured in App Store
  Connect — synced from the new `AppStore/gamecenter.json` via
  `rocket gc Tilebreak` — and goes live with this version's submission.
  If no definition is available at runtime, the app falls back to the
  friends-scope Best Score leaderboard. This was the last GameKit
  deprecation; the build is now warning-free.
- New `AppStore/gamecenter.json` captures the full Game Center config
  (3 leaderboards + the challenge) so `rocket gc` manages it idempotently
  (previously leaderboards only, via `Tools/setup_game_center.sh`).
- Removed an unnecessary `nonisolated(unsafe)` on `ClassicTileRenderer`'s
  `NSLock` (it is `Sendable`); clears a Swift 6 concurrency warning.

### Notes
- **PermissionKit not needed: no custom communication surface.** Tilebreak
  is single-player; Game Center surfaces are the system dashboard and the
  system challenge sheet. There is no in-app chat or custom invite UI.
- **Liquid Glass**: no `UIDesignRequiresCompatibility` opt-out has ever
  been set; the app adopts the system appearance as built with the 26 SDK.
- **Age rating**: content audit (solitaire layouts, themes, face sets) found
  nothing age-sensitive — no Declared Age Range gate required.

## [1.1.0] — 2026-06-10 (build 22)

### Changed
- **iPad free resizing** (build 22). Dropped `UIRequiresFullScreen` so the
  window resizes freely in Split View / Stage Manager / iPadOS 26 windowing.
- **Home screen scrolls in short windows.** Small resizable windows can be
  shorter than the home screen's fixed content — it now falls back to
  scrolling (`ViewThatFits`) instead of clipping.
- **Tutorial sizes by window, not device.** The How-to illustrations and
  mini tiles previously picked their iPad sizes from the device idiom, so a
  small iPadOS window still got 110×142pt tiles that overflowed its edges.
  They now key off the horizontal size class (compact windows get the
  iPhone-tuned sizes).
- **Title hero adapts to the window.** The tile cluster previously sized by
  device idiom with a fixed >600pt glow frame, pushing the whole home column
  past the edges of small iPadOS windows (Scores/Settings buttons cut off).
  It now scales with available width (aspect-fit, capped at the idiom ideal)
  and shrinks further in the compact scrolling layout, so the full home
  column — hero, Play, secondary buttons, footer — fits the smallest window.
- **Icons & Garden face sets now render in full color.** SF Symbol faces previously collapsed to a single flat tint per tile (effectively monochrome). They now use the symbols' intrinsic multicolor variants, and apply the per-suit color via `.automatic`-mode tinting so the many non-multicolor symbols (geometric shapes, tools, arrows) still pick up their suit color instead of collapsing to one flat color.
- Symbol faces are baked with a theme-aware contour outline — dark on light themes (Ivory, Jade, Cherry, Lantern), light on dark themes (Midnight, Cyber) — so pale multicolor glyphs (clouds, moon, snowflake) stay legible on every tile face.
- The Settings face-set picker preview now follows the selected theme — its tile face, bevel, and stroke use the active theme's colors instead of fixed cream — and renders glyphs through the same code path as the board (shared `TileNode` rendering), so the preview accurately reflects what you'll see in-game.
