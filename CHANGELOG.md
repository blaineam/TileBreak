# Changelog

All notable changes to Tilebreak are documented here.

## 1.7.1 (48)

### Security

- Refunded Suite plans and Ultimate Lifetime purchases stop unlocking, and purchases are checked more strictly (Apple's own signing marks are required).
- The app ships Apple's privacy manifest.

## [1.7.1] - Unreleased

### Changed
- **Tilebreak is free to play** (build 47 on). Free: the Turtle, Garden and
  Blossom boards, the Ivory and Jade themes, the Classic and Icons tile sets,
  both rule variants. "Random" picks only from boards you have.
- **Full game, $4.99 once** (new purchase `com.blainemiller.Tilebreak.fullgame`):
  the other 20 boards, 4 themes and 2 tile sets, plus one layout pack you
  choose. This replaces the free pack pick for everyone. Packs stay $1.99; the
  Complete Collection ($14.99), Player Won and Ultimate include everything.
- **Anyone who bought Tilebreak before it was free keeps everything**: every
  board, theme, tile set and pack, including packs added later.
- **A Player Won or Ultimate plan is shared the standard way** (keychain groups
  and iCloud), so one bought in another game, on this device or another, opens
  Tilebreak too.
- Fixed: with two plans, the one that ends later could hide the one that covers
  this game.
- **A gem button on the home screen** for packs and plans, there at once and small once
  something is owned. The plans screen no longer waits forever on the App Store.
- **One picture-led paywall** replaces the pack store and the plans screen.
  Locked boards, themes and tile sets open it. Pack music preview and
  "Use this theme" left with the old store.
- The optional-support note now ends "the app keeps working either way", in all nine languages.

### Added
- **Player Won and Ultimate plans.** The pack store now leads to a plans screen:
  Player Won monthly and yearly, Ultimate monthly and yearly, and Ultimate
  Lifetime. An active plan unlocks every layout pack; so does one bought in
  another Miller Suite game. Packs and the Complete Collection are still one-time
  purchases, and everything already in Tilebreak stays included.
- **Layout Packs on the home screen**, shown once the App Store has returned
  products or when you already own something. Never shown during play.
- Redeem offer code in the pack store and on the plans screen.
- The free pack pick now syncs through iCloud key-value storage (the
  entitlement was missing).

### Changed
- The optional-support note in the pack store is the shared wording.
- Desert Oasis, Carnival and Pirate Cove use terracotta, pink and coral accents
  in place of amber and gold.

## [1.7.0] - Unreleased

### Added
- **Six more layout packs, 36 new boards.** Desert Oasis, Arctic Aurora,
  Carnival, Pirate Cove, Dinosaur Valley and Pixel Arcade, each with three
  Arcade and three Classic boards, its own table theme and its own music. That
  makes 12 packs and 72 boards. The Complete Collection covers them at no extra
  cost, as promised, and the free pick can be any of the 12.
- The new boards are sculpted instead of grown from one outline: islands (Ice
  Shelf, Platformer), courtyards (Oasis Town), long winding rows (Caravan),
  waves and half-step rows (Aurora Ribbon, Dunes) and single-thickness walls
  (Maze). Within each pack they run from easiest to hardest.
- `Tools/packs/verify.py` deals every pack board under both rule sets, plays it
  to the end and measures how hard it is.
- `CollectionAccess.includedSlugs`: put a pack's slug there to give it to
  everyone. Empty today.

### Fixed
- **Starting a tall pack board could crash.** The dealer gave up after 8 tries
  and then dealt 144 tiles onto a board with fewer slots. On Pagoda and
  Drawbridge that was about one game in 500. It now keeps trying, and the last
  resort deals the right number of tiles.
- On the 144-tile pack boards the same limit could deal a board with no solution
  (Whale, about one game in 1,000).
- Play with friends retries with a fresh seed instead of saying it couldn't deal
  a tall pack board.
- The fan of tiles on the Complete Collection card stays centred with any number
  of packs.

## [1.5.6] - 2026-12-09

### Security
- Play with friends: a crafted message from another player (an absurdly large number in a move, or a negative timestamp in a board snapshot) could crash the app. Such values are now rejected instead.
- Play with friends: a race progress message with a negative time could crash every other player's app when the scoreboard drew it. Progress numbers are now clamped, and a snapshot whose history points outside the board is rejected. Spamming the co-op `tap` request no longer forces every player to resync.
- A damaged saved game with absurd score, combo or elapsed-time values is clamped on resume instead of crashing the HUD or overflowing.

### Added
- **Six themed layout packs and the Complete Collection (optional,
  one-time).** Zen Garden, Ocean Deep, Cosmos, Enchanted Forest, Castle and
  Dragons and Tokyo Neon each add six board shapes (three Arcade, three
  Classic), for 36 in all. Tilebreak stays a paid app and everything in it
  today stays included; the packs are extras at $1.99 each, the Complete
  Collection is $14.99, and you can claim one pack free. Nothing is
  consumable, there are no timers and no ads. Only the player who starts a
  friends game needs a pack; invited players always join free. Pack layouts
  stay out of the random boards and the "clear every layout" achievements.
  A pack that is no longer unlocked (refund) falls back to the mode's random
  board without losing your saved choice. Shapes are data (`Resources/Packs`,
  generated by `tools/packs/author.py`, which also renders review sheets), so
  the Rust core, web build and Android can read the same files. Entitlement
  sits behind a small `PackEntitlementSource` for the Player Won bundle.
- **Play with friends.** A new button on the home screen opens an
  invite-by-link lobby: create a game, share the link or QR code, and
  friends join from iOS or any browser (an Android phone needs nothing
  installed). Play **Co-op** on one shared board (everyone makes pairs, the
  host keeps the order) or **Race** on an identical board each (first to
  clear wins), with a live scoreboard for every player. Reconnects, host
  hand-over, late joiners and an offline message are handled; the rest of
  the app still plays offline. Game Center leaderboards, achievements and
  saved games are untouched: friend games are not recorded.
- **Seeded deals.** A new engine path deals a board from a seed (a fixed
  random stream and fixed iteration order), so the same seed, layout and
  rules give the identical board on every device. It is verified against
  the golden vectors of the shared Rust core and the WASM build the web page
  ships (boards, solver, reshuffles, scripted games, and the exact state
  hash). Solo games still use the existing generator.
- Localized in all nine languages.

## [1.5.4] - 2026-10-14

Optimized for iPhone Duo.

### Added
- **Optimized for iPhone Duo.** Wide-canvas layouts for the opened Duo and
  iPad landscape, plus iPhone Duo App Store screenshots in all nine listing
  languages.

### Changed
- **Wide landscape screens use their width.** On a wide canvas (the
  iPhone Duo unfolded, an iPad held sideways, a phone on its side) the
  game is now two columns: the HUD stats stacked down the left with the
  Hint / Undo / Shuffle / Pause buttons in a 2x2 grid beneath them, and
  the board scaled up to the full height beside them. Achievements and
  High Scores lists switch to two columns. Decided from the size the
  screen is given, not the size class; portrait and phone layouts are
  unchanged, and the trailing safe-area (Duo clock/Wi-Fi column) is kept
  clear.

### Fixed
- **Resume no longer crashes on a damaged save.** A `saved_game.json`
  whose tiles sat on positions the layout doesn't have (file damage, or
  a layout reshaped by an update) tripped a precondition in `Board` and
  crashed the app on Resume. The save is now rejected like any other
  unreadable one.

### Testing
- 76 new unit tests (197 total) and Soren suites `ios`, `ipad` and
  `coverage`; app-logic coverage 77% -> 91.6%.
- The generated-board proof test replays each proof through the real
  game, and re-deals (up to three times) a board the bounded proof
  search can't settle, which made it fail about once per hundred runs.

## [1.5.3] - 2026-09-23 (Xcode Cloud build 38, submitted for review)

### Fixed
- **The whole game is now translated.** Only Settings, a few overlay
  headlines and the achievement counter were localized before; in the
  other eight languages the HUD (Time / Score / Combo / Left), the tool
  bar (Hint / Undo / Shuffle / Pause), the pause and dead-end overlays,
  the end-of-game summary and its personal-best comparisons, all 19
  achievement names and goals, the tutorial, the home screen buttons and
  tagline, and the name of every mode, layout, theme, face set and rule
  variant still rendered in English. Those strings were plain `String`
  values (model names, and components whose `title: String` made `Text`
  render them verbatim), so the compiler never extracted them and the
  String Catalog never saw them. Model names now use
  `String(localized:)`, the shared button/stat components take
  `LocalizedStringKey`, and 134 new catalog entries carry hand-checked
  translations for zh-Hans, ja, de, fr, es, ko, pt-BR and it. Layout and
  face-set names match the App Store copy in each language.
- German and Italian store copy now use the same mode names as the game
  (Klassik, Classica).

### Changed
- App Store screenshots re-captured for all nine listing locales on
  iPhone and iPad (9 scenes each), so every localized listing shows the
  game in its own language instead of falling back to the English set.
  The device now sits a little smaller on the canvas so the frame no
  longer crowds the edges.
- Screenshot rig (`Tools/capture_screenshots.sh`): dedicated
  "Tilebreak Shots" simulators instead of shared ones; the iPad switches
  its own system language per locale, because iPadOS prints the date
  beside the clock in the *system* language ("9:41 AM Wed Sep 23" was
  showing on the German listing); a Debug-only `-TilebreakStillTitle`
  flag parks the home wordmark's shimmer, which otherwise ghosted or
  knocked letters out of "Tilebreak" in some frames; a board warm-up
  after each language reboot plus a blank-frame check catch the
  half-drawn first scene; and `TB_ONLY_SCENES` / `TB_ONLY_DEVICES`
  retake single frames without a full run.

## [1.5.2] - 2026-09-06 (build 31, submitted as ASC build 36)

### Fixed
- **A window resize no longer freezes the board on iPadOS.** Resizing
  the window in Stage Manager or Split View, or rotating the iPad, left
  the tiles drawn but unresponsive. Only tapping **Shuffle** brought the
  board back to life.

  The scene rebuilds every tile node when its size changes — it has to,
  because a tile node is built at a fixed pixel size and repositioning
  alone would leave iPhone-sized tiles on an iPad-sized grid. But it
  rebuilt from the board as it stood at the *last* full populate, which
  is effectively the opening deal. Every tile the player had already
  matched came back as a node the game no longer knows about, so taps on
  it were ignored — and because those resurrected tiles sit on the layer
  *above* the tiles still in play, they swallowed the taps meant for the
  live tiles underneath. Hence the whole board going dead, and hence
  Shuffle fixing it: a shuffle is the one path that pushed the live
  board back into the scene.

  The scene now rebuilds from the live game state — board, selection and
  hint highlight — so a resize can never resurrect a matched tile or
  drop the player's selection.

- **Losing focus is no longer treated as leaving the game.** The pause
  overlay was triggered by the app resigning active, which on iPadOS is
  also what happens when a window is dragged, resized, or simply clicked
  away from, and what a notification banner does everywhere. The board
  was still on screen and still playable in every one of those cases.
  Pausing now waits for the app to actually enter the background, which
  is the honest signal that the player can no longer see the board. The
  save-to-disk snapshot still happens the moment focus is lost, so an
  unexpected termination loses nothing.

- **A resize is applied once, at the settled size.** Dragging a window
  edge delivers a size change every frame, and rebuilding ~144 tile
  nodes per frame pinned the main thread for the length of the drag.
  Size changes are now coalesced, degenerate sizes (a scene caught
  mid-transition can report almost nothing) are skipped, and the tile
  metrics clamp their HUD reserves so a short window can't produce a
  zero-sized, untappable tile.

### Testing
- **`BoardSceneResizeTests`** drives the real resize path: after a match
  and a resize, the scene must show exactly the live board, every node
  on screen must be a tile the game still knows about, the selection
  must survive, a burst of resizes must settle at the final size, and a
  zero size must be ignored rather than built.
- **`BoardMetricsTests`** adds squat, tiny and degenerate window sizes to
  the sizing checks, so every layout keeps a positive tile size.

## [1.5.1] - 2026-08-08 (build 30)

### Fixed
- **Settings' About row shows the real version, and the privacy link
  works.** The version string came from a hand-rolled `Info.plist` read,
  which resolves whichever bundle it is asked from rather than the app's
  own, and there was no privacy-policy row at all. Both now come from
  MillerKit 1.1.0's About section, whose version lookup walks up to the
  enclosing `.app`. The in-app Privacy and Support links point at URLs
  that actually resolve.

  1.5.0 was already live, so this went out as its own patch rather than
  riding along.

## [1.5.0] - 2026-08-08 (build 29)

Tilebreak speaks eight languages.

### Added
- **Full in-app localization: Simplified Chinese, Japanese, German,
  French, Spanish, Korean, Brazilian Portuguese and Italian.** Every
  interface string moved into a String Catalog (50 strings x 8 locales).
  Anything missing falls back to English automatically — that is what
  `developmentLanguage: en` buys, so there is no fallback layer in the
  app. App and brand names and bare format tokens are marked
  "don't translate" rather than translated. Tilebreak went first in the
  suite because it has the smallest string surface, to prove the
  pipeline before a 1,530-string app used it.
- **Rate Tilebreak, and a link to the other apps**, in Settings. Games
  get the rating section but deliberately not the guided bug-report
  form: someone stuck on a board writes "it's too hard", and
  reproduction fields are friction on a rating they would otherwise
  leave.
- **An automatic review prompt, gated on actually enjoying the game.**
  It rides the win transition only, so it can never interrupt a loss,
  and waits 1.2s so it lands after the confetti. A cleared board is the
  only thing that counts as a significant action; deadlocks and quits
  deliberately don't. Gates: 5 launches, 2 days, 5 wins, a 120-day
  cooldown, and never twice for the same version.

### Store and build
- The Simplified Chinese store name is brand-prefixed — App Store
  Connect rejected the generic one as already in use by another account.
- Three builds went into this release. Build 27 was archived against the
  Xcode 27.0 beta SDK, which submission refuses
  (`BUILD_SDK_NOT_ALLOWED_FOR_APP_STORE_SUBMISSION`); build 28 rebuilt on
  release Xcode 26.6; build 29 re-archived with the explicit GM
  toolchain after review flagged ITMS-90111. Build 29 is what shipped.

## [1.4.0] - 2026-07-30 (build 26)

One fix, and it's the one that matters: a board can always be played to
a clear.

### Fixed
- **A game can no longer end itself with tiles still on the board.**
  When the last two tiles matched but one was stacked on the other, the
  "No moves left" prompt appeared, and tapping **Shuffle and continue**
  jumped straight to the end screen — the run was over with two tiles
  left and no way to finish it.

  Shuffle only ever re-dealt *which tile sits where*, keeping the exact
  set of occupied positions. That cannot fix a buried pair, because the
  problem is the geometry, not the faces: a covered tile is never free,
  so no arrangement of two stacked positions has a move. The shuffler
  now falls back to **relocating** the remaining tiles onto a subset of
  the layout that is solvable by construction — the tail of a removal
  order for the whole layout, which also lands them low and central
  where a finishing board belongs. In-place shuffling is still tried
  first, so an ordinary Shuffle behaves exactly as before.

  Two supporting changes make "the player can always finish" hold
  rather than nearly hold:
  - A rescue shuffle is now **verified before it is committed** and
    costs nothing if it somehow can't be performed. Previously a failed
    rescue had already moved the tiles under the player while the view,
    told the rescue failed, kept drawing the old arrangement.
  - **The game never ends itself.** If a rescue ever does fail, the
    prompt stays up and says so; End game remains the player's choice.
  - A **restored save with no moves left** now lands in the deadlock
    state, so it raises the rescue prompt instead of resuming onto a
    board that can only be stared at.

### Testing
- **`SolvableGeneratorTests` / `GameStateTests`** cover the dead end
  directly: a buried last pair is rescued on **every** layout, four
  tiles in two buried pairs are rescued too, and at the state level the
  rescue clears the deadlock, charges one shuffle, restarts the clock,
  bumps the generation counter the scene watches, and leaves a board the
  normal tap path can play to a win. All of them fail against the old
  shuffler.
- **`test_clockFreezesOnWin` no longer skips itself.** It played greedily
  to a win and skipped whenever greedy pairing stranded the deal — which
  is exactly the state this release is about. It now takes the rescue and
  plays on, so it runs every time and asserts the property directly.
- `Tilebreak/App/RootView.swift` gains a `#if DEBUG`
  `-TilebreakDeadEndDebugPreview` launch flag that opens straight into
  the buried-pair board, since reaching it by hand means playing 70
  pairs into one specific mistake. Verified there end to end: prompt →
  shuffle → both tiles freed → Cleared!

## [1.3.1] - 2026-07-19 (build 25)

Arcade expansion: four layouts become sixteen, and the leaderboard
structure that made that expensive is replaced. Shipped together with
the App Store listing refresh filed separately below.

### Added
- **Twelve new Arcade layouts**, taking Arcade from 4 to 16 and its
  range from 48-72 tiles to **24-84**: Pebble (24), Domino (28), Ladder
  (30), Torii (30), Chevron (34), Arch (36), Plus (38), Ring (40),
  Hourglass (46), Steps (52), Crown (64) and Mosaic (84), alongside the
  original Bridge, Kite, Lantern and Blossom. The picker is ordered
  smallest-first, so it reads as a length ramp: Pebble is a two-minute
  board, Mosaic is a long sit-down that still isn't a squint.
- **`LayoutCatalog.mask(_:z:xOff:yOff:)`** — builds a layer from ASCII
  art, so a layout's silhouette is legible in the source instead of
  being implied by nested loops. Most of the new shapes are a six-line
  picture of themselves.

### Changed
- **Arcade's eight per-layout leaderboards are replaced by three shared
  ones.** The old scheme gave each layout its own score and time boards
  because score and time both grow with tile count, so a raw shared
  board would rank the smallest layout first permanently. That reasoning
  was right, but the fix cost two boards per layout — at sixteen layouts,
  thirty-two boards, each with a handful of entries.

  A game is a sequence of pair removals and both metrics are very nearly
  **linear in the number of pairs**, so dividing the board size out makes
  them comparable. Arcade score and time are now posted **size-adjusted
  to a 72-tile reference** (`GameCenterID.adjust`), and Arcade has:
  `tilebreak.arcade.best_score`, `tilebreak.arcade.best_time`, and
  `tilebreak.arcade.layouts_cleared` — the last one turning a large
  layout catalog into something to complete rather than merely scroll.
  Two tests assert the fairness property directly: equal skill, and
  equal pace, must **tie** across every Arcade layout.

  **Classic is untouched.** Its three boards hold live public history
  from every release since 1.1.0, they're all 144 tiles so there is
  nothing to normalise, and adjusting them would silently restate every
  score already posted.

### Removed
- **The eight `tilebreak.arcade.<layout>.<metric>` boards are retired.**
  They were created in App Store Connect on 2026-07-18 and have never
  been public — 1.3.0, the only version referencing them, had not been
  released — so no player data is stranded and no migration is needed.
  They stay in `AppStore/gamecenter.json` with `"archived": true` so
  `rocket gc --allow-archive` retires them explicitly rather than
  leaving unexplained orphans in ASC. Note that the new Arcade ids are
  **new entities, not renames**: `vendorIdentifier` is immutable in ASC,
  so this is a create-plus-archive. That is only free because the old
  boards are empty.

### Fixed
- **Three of the new layouts had tiles floating over holes** — Ladder's
  rungs sat on the gaps between its solid rows, Ring's upper ring
  overhung a one-tile-thick band, and Hourglass capped its own pinch.
  All three were caught by a new test rather than by eye.
- **Chevron read as a muddled T.** It began as two detached top columns
  meant to suggest a V; rendered, the eye joined the wide middle band
  instead of reading the gap. Redesigned as a solid taper.

### Testing
- **`BoardMetricsTests`** — the sizing arithmetic moved out of
  `BoardScene` into a pure `BoardMetrics` value type, so the promise
  Arcade actually makes can be asserted: **every Arcade layout renders
  tiles at least as large as the roomiest Classic layout**, on a small
  iPhone, a large iPhone and an iPad. This is the invariant the original
  Kite violated — a radius-4 diamond spans 9 columns, so it rendered
  *smaller* tiles than Classic despite holding 52 instead of 144, and
  nothing about the tile count hinted at it. The column budget is 6;
  seven fails the test on a large iPhone.
- **`ArcadeLayoutTests`** — even tile counts, no duplicate positions, no
  tile floating above a gap, catalog/mode wiring agreeing across three
  separate exhaustive switches, every layout fully unstackable, and the
  real generator dealing a solvable board for every layout under both
  rule sets.
- Every layout was also rendered and inspected on all three device
  sizes, which is how Chevron's silhouette problem was found — a layout
  can pass every structural test and still look wrong.

## [1.3.1] - 2026-07-19 (build 25) — App Store listing

### Changed
- **App Store screenshots now show what the app actually does.** The
  listing had carried 1.2.0's six Classic boards through 1.3.0, so it
  depicted none of Arcade, the achievement gallery, the score tables or
  the end-of-game screen. The new nine-shot set leads with Arcade —
  large tiles survive App Store thumbnail scaling in a way a 144-tile
  Classic board does not — keeps Classic in the second slot as the core
  mode, and adds three arcade silhouettes (Blossom, Torii, Crown), the
  end screen with its previous-best dates, the achievement gallery, and
  both score tables. Themes are distributed across the set so all six
  still appear.

### Fixed (tooling)
- **`Tools/capture_screenshots.sh` reaches the screens that needed
  state.** Achievements and high scores are seeded as demo JSON into the
  freshly-installed simulator container by `Tools/seed_screenshot_state.swift`,
  and the end-of-game overlay is rendered through the existing `#if DEBUG`
  harness — no test-only code was added to the app, and nothing real ever
  reaches a frame. The seed generator mirrors the persisted Codable shapes
  rather than hand-writing JSON, because Swift encodes enum-keyed
  dictionaries as flat key/value arrays, not objects.
- **The status-bar leak guard no longer fails clean iPad frames.** Its
  default 6% scan strip is sized for an iPhone; on the iPad's 2752px
  canvas it reached into the game HUD and read "TIME"/"0:04" as a foreign
  breadcrumb. The iPad leg now scans 3.2%, which still covers the
  breadcrumb slot (y≈31px) completely.
- Capture builds now use `/tmp/tilebreak-shots-*` instead of in-repo
  `.build-screenshots-*`, and the iPad simulator is the M5 (the M4 model
  no longer exists in the installed runtime).

## [1.3.0] - 2026-07-18 (build 24)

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

## [1.2.0] — 2026-06-11 (build 23)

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
