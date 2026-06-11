# Changelog

All notable changes to Tilebreak are documented here.

## [1.2.0] — Unreleased

OS 26 adoption pass.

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
