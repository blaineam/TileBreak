# Tilebreak

> Match. Combo. Clear.

A polished modern Mahjong solitaire for iPhone and iPad. Tap two matching free tiles to clear the board. Beat your time. Climb the leaderboard.

[**Download on the App Store →**](https://apps.apple.com/us/app/tile-break-mahjong/id6772609707)

<p align="center">
  <img src="screenshots/iphone-6.9/01-home-brand.png" width="220" alt="Home" />
  <img src="screenshots/iphone-6.9/02-garden-ivory-classic.png" width="220" alt="Garden + Classic" />
  <img src="screenshots/iphone-6.9/06-pyramid-cyber-animals.png" width="220" alt="Pyramid + Cyber + Animals" />
</p>

## What it is

A clean, ad-free, offline Mahjong solitaire that respects your time and your battery. Every board is **provably solvable** (generated via reverse-removal, not random shuffle), so the only thing between you and a clear is reading the stack.

- **2 modes** — Classic (the full 144-tile board) and **Arcade** (48-72 tiles on a tighter grid, so tiles render much larger). Scores, bests and achievements are tracked separately per mode
- **11 layouts** — Classic: Garden, Pyramid, Turtle, Cross, Diamond, Tower, Bricks. Arcade: Blossom, Lantern, Kite, Bridge
- **6 themes** — Ivory, Jade, Midnight, Cherry, Lantern, Cyber. Each ships with its own non-repetitive procedural soundtrack
- **4 face sets** — Classic Mahjong (procedural, not Unicode), Icons (SF Symbols), Garden (nature), Animals (full-color emoji). The SF Symbol sets render in full multicolor with a theme-aware contour so glyphs stay legible on every tile face
- **2 rule variants** — American (any flower matches any flower, any season any season) and Strict (exact identity only, with flowers/seasons removed from the pool to keep boards solvable)
- **Time + combo scoring** — fast clears multiply your score, missed taps break the streak
- **Tools** — Hint, Undo, Shuffle; each costs score so they're a real trade-off
- **Game Center** — 11 leaderboards and 19 achievements. Classic has its own score/time/combo boards; each Arcade layout has its own score and time boards, so a 48-tile Bridge clear never outranks a 144-tile Classic one. Plus native challenges to friends
- **Personal-best comparison** — the end screen shows your record next to each stat, *when* you set it, and highlights a new best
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
│   └── Services/        Music, sound FX, haptics, Game Center, settings
├── UI/
│   ├── Home/            TitleHero (animated tile cluster), home screen
│   ├── Game/            HUD, controls, pause / end / deadlock overlays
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

## Tooling

- `Tools/generate_icon.swift` — procedural app icon, regenerable
- `Tools/capture_screenshots.sh` — automated App Store screenshot capture across iPhone + iPad simulators with pinned 9:41 status bar
- `Tools/upload_to_asc.sh` — archive, sign, export, upload to App Store Connect via altool; auto-bumps `CURRENT_PROJECT_VERSION`
- `Tools/setup_game_center.sh` — legacy: created the original three leaderboards via ASC API. Superseded by `rocket gc Tilebreak`, which syncs everything in `AppStore/gamecenter.json` (leaderboards, achievements, challenges, artwork) idempotently
- `Tools/generate_gamecenter_art.swift` — generates the 512x512 Game Center artwork ASC requires per leaderboard and achievement

## License

© Blaine Miller. All rights reserved.
