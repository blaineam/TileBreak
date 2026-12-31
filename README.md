# Tilebreak

> Match. Combo. Clear.

A polished modern Mahjong solitaire for iPhone and iPad. Tap two matching free tiles to clear the board. Beat your time. Climb the leaderboard.

[**Download on the App Store →**](https://apps.apple.com/us/app/tile-break-mahjong/id6772609707)

<p align="center">
  <img src="screenshots/iphone-6.9/09-home-modes.png" width="220" alt="Home, with Classic and Arcade modes" />
  <img src="screenshots/iphone-6.9/02-classic-garden.png" width="220" alt="Classic mode: the Garden layout" />
  <img src="screenshots/iphone-6.9/01-arcade-blossom.png" width="220" alt="Arcade mode: the Blossom layout" />
</p>

## What it is

A clean, ad-free, offline Mahjong solitaire that respects your time and your battery. Every board is **provably solvable** (generated via reverse-removal, not random shuffle), so the only thing between you and a clear is reading the stack.

- **2 modes** — Classic (the full 144-tile board) and **Arcade** (24-84 tiles on a grid at most 6 columns wide, so tiles render much larger). Scores, bests and achievements are tracked separately per mode
- **23 layouts** — Classic: Garden, Pyramid, Turtle, Cross, Diamond, Tower, Bricks. Arcade: Pebble, Domino, Ladder, Torii, Chevron, Arch, Plus, Ring, Hourglass, Bridge, Kite, Steps, Lantern, Crown, Blossom, Mosaic
  - Arcade's constraint is the **grid footprint, not the tile count**: `BoardMetricsTests` asserts every Arcade layout renders tiles at least as large as the roomiest Classic layout on a small iPhone, a large iPhone and an iPad. Seven columns already fails that test, which is why the budget is six
- **6 themes** — Ivory, Jade, Midnight, Cherry, Lantern, Cyber. Each ships with its own non-repetitive procedural soundtrack
- **4 face sets** — Classic Mahjong (procedural, not Unicode), Icons (SF Symbols), Garden (nature), Animals (full-color emoji). The SF Symbol sets render in full multicolor with a theme-aware contour so glyphs stay legible on every tile face
- **2 rule variants** — American (any flower matches any flower, any season any season) and Strict (exact identity only, with flowers/seasons removed from the pool to keep boards solvable)
- **9 languages** — English plus Simplified Chinese, Japanese, German, French, Spanish, Korean, Brazilian Portuguese and Italian. Every player-facing string — HUD, tools, end screen, achievements, tutorial, and the names of every layout, theme, face set and rule variant — lives in the String Catalog with all eight translations (complete since 1.5.3). Model-level names use `String(localized:)` and shared button components take `LocalizedStringKey`, so a new literal is extracted and flagged by `levi audit Tilebreak --deep` instead of silently shipping English
- **Time + combo scoring** — fast clears multiply your score, missed taps break the streak
- **Tools** — Hint, Undo, Shuffle; each costs score so they're a real trade-off. Shuffle re-deals in place when it can and **relocates** the remaining tiles when their positions have no solution left (a pair buried under itself, say), so a board can always be played to a clear and the game never ends itself with tiles still on it
- **Game Center** — 6 leaderboards and 19 achievements. Classic keeps its original score/time/combo boards. Arcade has three: best score, fastest clear, and layouts cleared. Arcade's score and time are **size-adjusted to a 72-tile reference**, so a 24-tile Pebble clear and an 84-tile Mosaic clear are directly comparable on one board and the layout stops being the thing the board measures. Plus native challenges to friends
- **Personal-best comparison** — the end screen shows your record next to each stat, *when* you set it, and highlights a new best
- **Play with friends** — invite-by-link cross-play via [TetherKit](../Tether/swift/TetherKit): host a lobby, share the link or QR, and friends join from iOS or any browser (Android included). Co-op (one shared board, host-ordered moves) or Race (identical seeded boards). The engine path is `Game/CrossPlay/` (`SeededGame` is a clock-free transcription of the Rust core's `Game`, verified against its golden vectors); UI is `UI/CrossPlay/`. Needs the Tether repo checked out next to this one (`project.yml` references it as a local package) and a network; solo play is unchanged and still offline. Friend games never touch Game Center or the local score tables
- **19 achievements** — speed, precision, combo, exploration and persistence goals, with a gallery showing what's still locked. Tracked locally and mirrored to Game Center, so they work offline and for players who never sign in

## Built with

- **SwiftUI** for the chrome (home, settings, tutorial, overlays)
- **SpriteKit** for the board itself (60 fps, fast hit-testing on stacked tiles)
- **AVAudioEngine** for the procedural music engine with sample-accurate scheduling
- **GameKit** for Game Center auth, leaderboards, and challenges
- **CoreGraphics** for the procedural Classic tile renderer and the app icon
- **Swift 6** with strict concurrency, iOS 26 target

No third-party dependencies, no ads, no tracking. Plays offline.

## Project structure

```
Tilebreak/
├── App/                 SwiftUI app entry + root navigation
├── Game/
│   ├── Model/           Board, Tile, Layout, Position, TileSet, GameState
│   ├── Rules/           MatchRules, Solver, SolvableGenerator
│   ├── Scene/           BoardScene (SpriteKit), TileNode, ParticleEffects
│   ├── Scoring/         ScoreEngine — combo, time bonus, tool penalties
│   ├── CrossPlay/       Seeded engine, wire format and session for Play with friends
│   └── Services/        Music, sound FX, haptics, Game Center, settings
├── UI/
│   ├── Home/            TitleHero (animated tile cluster), home screen
│   ├── Game/            HUD, controls, pause / end / deadlock overlays
│   ├── CrossPlay/       Play with friends: lobby wrapper and shared-board play view
│   ├── Settings/        Theme / face / layout / rules pickers
│   ├── Components/      Shared TileSideShape (used by every SwiftUI tile preview)
│   └── Onboarding/      First-launch tutorial
├── Themes/              Theme + face-set catalogs, ClassicTileRenderer
├── Persistence/         Codable saved game + high score store
└── Resources/           Info.plist, entitlements, asset catalog
```

## Building locally

```bash
# Generate the Xcode project (xcodegen reads project.yml)
brew install xcodegen
xcodegen generate

# Open in Xcode and run
open Tilebreak.xcodeproj
```

iOS 26+, Xcode 26+, paid developer account for device deploy (GameKit + iCloud entitlements).

## Testing

`TilebreakTests` (XCTest, hosted in the app) covers the game
logic end to end: full clears under both rule sets, every tool and its
penalty, deadlock and rescue, disk persistence of saves, scores and
achievements, settings, face sets and the Classic renderer, the
SpriteKit board's hit-testing, and the translation catalog. Every
generated layout is proven clearable by a search solver in
`TilebreakTests/TestSupport.swift`.

`TilebreakUITests` (XCUITest) drives every screen on iPhone and iPad:
home, first-run tutorial, the board (select, invalid pair, match, hint,
undo, shuffle), pause, the dead-end rescue, win and loss screens, settings,
high scores, achievements, the screenshot rig's launch routes, and iPad
rotation mid-game. It launches the app with `-UITestMode`, a Debug-only
mode (`Tilebreak/App/UITestMode.swift`) that uses a temporary store seeded
from a fixture (`-UITestFixture empty|scores|savedGame|nearlyClear|deadEnd`),
throwaway settings (Arcade / Pebble, sound off), no Game Center and no
review prompt. SpriteKit tiles are exposed to XCUITest by a Debug-only
accessibility layer (`tile.<id>`, value `free`/`blocked` + `selected`/
`hinted`); taps land on the real board. None of it exists in Release.

```bash
# Unit suite (iPhone), iPad suite, and the app-logic coverage ratchet
node ../_shared/soren/soren.mjs run Tilebreak ios ipad coverage

# UI suites (iPhone, iPad)
node ../_shared/soren/soren.mjs run Tilebreak ui ui-ipad

# The ratchet on its own (fails below MIN_COVERAGE; reuses a booted iPhone simulator)
./scripts/coverage-check.sh
```

GitHub runs lint, build, unit, qa and e2e on its Macs (`.github/pipeline.json`). The same stages by hand on a Mac:
`node ../_shared/ci/pipeline/pipeline.mjs run [stage] [--full | --skip-tests]`.

## Tooling

- `Tools/generate_icon.swift` — procedural app icon, regenerable
- `Tools/capture_screenshots.sh` — automated App Store screenshot capture across iPhone + iPad simulators with pinned 9:41 status bar
- `Tools/upload_to_asc.sh` — archive, sign, export, upload to App Store Connect via altool; auto-bumps `CURRENT_PROJECT_VERSION`
- `Tools/setup_game_center.sh` — legacy: created the original three leaderboards via ASC API. Superseded by `rocket gc Tilebreak`, which syncs everything in `AppStore/gamecenter.json` (leaderboards, achievements, challenges, artwork) idempotently
- `Tools/generate_gamecenter_art.swift` — generates the 512x512 Game Center artwork ASC requires per leaderboard and achievement

## License

Tilebreak is free software under the [GNU AGPL, version 3 or later](LICENSE). Copyright (C) Blaine Miller.
The name, icon and artwork are not part of that license: see [TRADEMARKS.md](TRADEMARKS.md).
Third-party parts keep their own licenses: see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
Outside contributions need the [contributor agreement](CLA.md).
