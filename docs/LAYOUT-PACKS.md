# Tilebreak Layout Packs: design and 24-pack roadmap

**Owner decision 2026-12-30: Tilebreak is part free.** This replaces the paid base, the free pick for everyone, and every "stays paid" line below.

- Free: boards Turtle, Garden, Blossom; themes Ivory, Jade; tile sets Classic, Icons (`Store/FreeTier.swift` is the only list). "Random" picks from owned boards only.
- **Full game $4.99 once** (`com.blainemiller.Tilebreak.fullgame`, non-consumable, family shareable): the other 20 boards, all themes and tile sets, plus **one pack the buyer chooses** (claim kept in defaults + iCloud key-value; counts only while the unlock is owned).
- Packs $1.99. Complete Collection $14.99: everything, including later packs. Player Won and Ultimate: everything while active.
- **Bought while it was paid: everything, every pack, later ones too.** Decided by original build (see section 7): highest build ever uploaded was 46, so `FreeTier.firstFreeBuild` is 47 and the version cut-off 1.7.1.
- Release: submit build 47 or higher with the new purchase, and flip the price to free with that same release, never earlier. A build from 47 up sold while still paid would be treated as free.
- TestFlight and the sandbox can't say when a tester bought, so testers see the paywall.

Status: DESIGN, updated 2026-12-12 for the owner's paid-base decision. The store seam is built on branch `game-packs`; no pack content yet.

**Owner decision 2026-12-12: Tilebreak stays a PAID app**. Packs are additional in-app purchases: **$1.99 each** and a **Complete Collection at $14.99 one-time** (headline offer). Revisit a free base app only after real pack sales data. This supersedes the freemium plan below: there is no base price flip, no grandfathering code and no `firstPaidBuild`. The old Cherry/Lantern/Cyber themes and Garden/Animals faces stay in the base app for everyone (the $2.99 Collection draft is dropped). Sections 1 and 7 below that describe a free base or grandfathering are superseded by this note.

## 1. Product model

- A **Layout Pack** is a themed bundle: **6 layouts** (3 Arcade, 3 Classic), its own **music** (scale, tempo, timbre) and its own **background**, all sharing one theme. The shapes are tile arrangements that form the theme (a koi pond, a rocket, a pagoda).
- **Buy one pack, own it forever**: one non-consumable per pack, `com.blainemiller.Tilebreak.pack.<slug>`, **$1.99** (owner decision 2026-12-10). Family-shareable.
- **One free pack of your choice**: every player may claim any single pack for free, so they pick the one they want most. Stored as a claim (pack slug) in the keychain plus iCloud key-value store so it survives reinstall and syncs across devices; it is a one-time choice, shown in the pack sheet as "Choose your free pack". The claim is local entitlement only (no StoreKit product), and it is not changed once made. Player Won subscribers can still claim it, and keep that pack if they cancel.
- **Player Won subscription** unlocks **every pack, including ones released later, while subscribed**. Cancel and the packs that were only unlocked by the subscription lock again; packs bought outright stay. Subscription only, no lifetime (owner rule). A player who just wants a few packs never needs the subscription.
- Rule in code: `isUnlocked(pack) = owns(pack) || suite.covers(Tilebreak)` (the Suite adapter ORs in; see the `PackEntitlementSource` seam in `Store/`).
- **Who keeps what** (owner 2026-12-12): the base app stays paid. Everyone who owns it keeps everything live today (18 layouts, 6 themes, 4 face sets, every mode). Only NEW pack content costs money, for everyone. Complete Collection ($14.99, `com.blainemiller.Tilebreak.collection`) covers EVERY pack, including packs added in later updates (owner decision 2026-12-13): `isPackUnlocked` has no window or cut-off, a test proves an unknown future slug unlocks, and the hero card and IAP description say so. The Save pill stays hidden while the collection costs more than the packs shipped so far.
- The base app keeps today's 18 layouts, 6 themes and every mode. Packs are extras only: no consumables, no timers, no ads, no dark patterns. Every paywall carries the optional-support note (9 locales).
- Quarterly cadence: new packs ship about every quarter. Each release is only data (see section 3) plus store copy, no new engine work.

## 2. Behaviour details (decisions to confirm)

1. **Friends games (owner confirmed 2026-12-10):** only the game starter needs the pack. Paid settings are gated at creation, never for an invited player; guests join and play any layout the host owns without owning it, then see a "Get this pack" prompt afterwards. This is the best organic teaser and keeps cross-play unblocked. Needs the Tether work (project_tether_crossplay) to carry the layout in the invite; the Rust core and Android port must know the same layouts.
2. **Lapse:** a saved game on a now-locked layout stays visible and can be finished; starting a new one shows the pack sheet. High scores, bests and achievements earned stay.
3. **Leaderboards and achievements:** Game Center boards are already pooled per mode (not per layout), so new layouts need no new boards. "Clear every layout" achievements would count only owned/earned layouts; do not add per-pack achievements until the owner decides.
4. **Previews:** every locked pack shows its shapes, plays its music for a few seconds and previews its background before purchase. Locked layouts can be browsed, not played.
5. **Music and backgrounds** unlock together with the layouts, per pack. The pack theme also appears in the in-game theme list while owned.
6. **Pricing check** before launch: $1.99 pack price vs the subscription price (so 4+ packs makes the sub the better deal) and whether a one-time "Starter 3-pack" is wanted. No lifetime all-packs bundle (would undercut the sub).

## 3. Engineering plan (template, then the other games reuse it)

1. `Layout.ID` is a closed enum with hand-written position code. Move to a **string-keyed layout registry** loaded from data (ASCII layer masks, the format `Layout.mask(_:z:)` already uses), one JSON per pack: `{slug, name, layouts:[{id, mode, layers}], music, background}`. The Rust core, WASM build and Android read the same JSON so layouts cannot drift.
2. A **layout validator** (Soren unit suite) that, for every layout in every pack: has an even tile count that matches its mode, positions are legal and unique, the solver finds a solvable deal for 200 seeds, the golden vectors agree between Swift and Rust.
3. `PackStore` (StoreKit products fetched together, one `Transaction.currentEntitlements` pass) + `PackSheet` (grid of packs with preview, price, restore, support note) + Suite adapter caching `covers(bundleID:)`.
4. Music: reuse `MusicCharacter` (mode, root, tempo, timbre) as data per pack; background: procedural gradient + layered shapes (no bundled image assets, as today).
5. Tests per pack data, store logic and UI (Soren `ios`/`ui` in the Hank guest). CHANGELOG and docs per release.
6. Authoring tool: an in-repo script renders a pack's six layouts as PNG contact sheets for owner review before they ship.

## 4. Release plan

- **Launch (quarter 1):** Zen Garden, Ocean Deep, Cosmos, Enchanted Forest, Castle & Dragons, Tokyo Neon (6 packs, 36 layouts).
- Then **2 packs per quarter** (about 2.5 years for the 24), timed to seasons (see the table). Owner can slow to 1 per quarter; the plan holds either way.

## 5. The 24 packs

Each pack: 3 Arcade shapes (24 to 60 tiles) and 3 Classic shapes (144 tiles). Music = scale/instrument; background = what the board sits on.

| # | Pack (slug) | Arcade layouts | Classic layouts | Music | Background | Season |
|---|---|---|---|---|---|---|
| 1 | Zen Garden (`zen`) | Koi, Lotus, Stone Lantern | Pagoda, Rock Garden, Torii Path | Koto and shakuhachi, pentatonic, slow | Raked sand and moss at dusk | Q1 |
| 2 | Ocean Deep (`ocean`) | Jellyfish, Seahorse, Anchor | Whale, Shipwreck, Coral Reef | Muted pads and sonar pings, minor | Dark blue water with rising bubbles | Q1 |
| 3 | Cosmos (`cosmos`) | Rocket, Saturn, Comet | Space Station, Galaxy Spiral, Moon Base | Synth arpeggios, airy and wide | Starfield and slow nebula | Q1 |
| 4 | Enchanted Forest (`forest`) | Mushroom, Owl, Acorn | Great Oak, Fairy Ring, Deer Glade | Flute and harp, major pentatonic | Misty woods with fireflies | Q1 |
| 5 | Castle and Dragons (`castle`) | Shield, Sword, Crown | Castle, Dragon, Drawbridge | Lute and low brass, modal | Stone hall with torchlight | Q1 |
| 6 | Tokyo Neon (`neon`) | Vending Machine, Cat Sign, Ramen Bowl | Skyline, Shibuya Crossing, Tower | Synthwave, 100+ bpm | Rainy neon street | Q1 |
| 7 | Desert Oasis (`desert`) | Palm, Camel, Scarab | Dunes, Caravan, Oasis Town | Oud and hand drums, phrygian feel | Warm dunes and heat shimmer | Q2 |
| 8 | Arctic Aurora (`arctic`) | Penguin, Igloo, Snowflake | Polar Bear, Ice Shelf, Aurora Ribbon | Glass bells and soft strings | Night sky with aurora bands | Q2 |
| 9 | Carnival (`carnival`) | Balloon, Ticket, Clown Hat | Ferris Wheel, Big Top, Carousel | Calliope and brass band, bouncy | Striped tent and string lights | Q2 |
| 10 | Wild West (`west`) | Cactus, Boot, Sheriff Star | Saloon, Train, Canyon Bridge | Slide guitar and banjo | Sunset mesa | Q2 |
| 11 | Jungle Temple (`jungle`) | Toucan, Idol, Vine | Stepped Temple, Waterfall, Serpent | Marimba and drums | Dense canopy and mist | Q3 |
| 12 | Steampunk Workshop (`steam`) | Gear, Key, Goggles | Airship, Clock Tower, Locomotive | Music box and pizzicato | Brass pipes and amber gauges | Q3 |
| 13 | Haunted Manor (`haunted`) | Bat, Pumpkin, Ghost | Manor, Graveyard, Cauldron | Theremin and low strings, minor | Moonlit fog | Q3 (autumn) |
| 14 | Harvest Festival (`harvest`) | Apple, Scarecrow, Wheat | Barn, Windmill, Hay Maze | Fiddle and accordion | Golden field at dusk | Q3 (autumn) |
| 15 | Winter Holidays (`winter`) | Mitten, Star, Gingerbread | Snow Village, Sleigh, Tree | Sleigh bells and celesta | Falling snow, warm windows | Q4 |
| 16 | Pirate Cove (`pirate`) | Skull, Compass, Parrot | Galleon, Treasure Map, Lighthouse | Sea shanty and concertina | Moonlit cove | Q4 |
| 17 | Ancient Egypt (`egypt`) | Ankh, Eye, Cat | Great Pyramid, Sphinx, Obelisk | Harp and reed pipe | Nile at sunrise | Q4 |
| 18 | Mount Olympus (`olympus`) | Laurel, Lyre, Owl | Parthenon, Chariot, Colossus | Lyre and aulos, dorian | Marble steps in clouds | Q1 |
| 19 | Viking Longship (`viking`) | Rune, Helm, Raven | Longship, Great Hall, Mountain Fjord | Drone and bone flute, deep | Fjord under northern lights | Q1 |
| 20 | Dinosaur Valley (`dino`) | Egg, Footprint, Fern | T-Rex, Brachiosaurus, Volcano | Tribal drums, low and heavy | Volcanic jungle haze | Q2 |
| 21 | Music Hall (`music`) | Note, Treble Clef, Violin | Grand Piano, Orchestra, Concert Hall | Chamber strings playing along | Velvet curtains and stage light | Q2 |
| 22 | Toy Box (`toybox`) | Block, Robot, Kite | Train Set, Castle of Blocks, Rocking Horse | Toy piano and glockenspiel | Nursery shelves, soft colours | Q3 |
| 23 | Alpine Village (`alpine`) | Edelweiss, Cowbell, Chalet | Matterhorn, Cable Car, Village Square | Yodel-free zither and horns | Snowy peaks at golden hour | Q4 |
| 24 | Pixel Arcade (`pixel`) | Joystick, Heart, Invader | Pac Maze, Platformer Level, Boss Fight | 8-bit chiptune | CRT scanlines and pixel starfield | Q3 |

(Names are working titles; every shape must pass the solvability validator and read clearly at phone size, so the actual shapes may change during authoring.)

## 6. Open questions for the owner

1. ~~Pack price and a free pack~~ decided: $1.99, one free pack of the player's choice.
2. Launch with 6 packs, or fewer, polished ones?
3. ~~Friends-game borrow rule~~ decided: host only.
4. ~~Existing Collection $2.99~~ decided: dropped; those themes and faces stay in the base app.
5. Other games get the same model (Zap, Pinline, Kern, Tri-Add, Ridgeshot, Parlor): per-game themed packs, or Tilebreak only for now?

## 7. Freemium release procedure (owner: go, 2026-12-10)

Applies to each paid game (Tilebreak, Kern, Pinline, Ridgeshot, Tri-Add) when it goes freemium.
0. In force for Tilebreak again since 2026-12-30 (see the top of this file). The constant is `FreeTier.firstFreeBuild`.
1. Read the highest build number already in ASC (`/v1/builds?filter[app]=...&sort=-uploadedDate`). Set `CollectionAccess.firstPaidBuild` to that number + 1. Anyone who installed any earlier build paid and is grandfathered; any build from this one up is freemium. (Xcode Cloud stamps its run number over the committed build, so the freemium build's number is always at or above the threshold.)
2. Push; let Xcode Cloud produce the freemium build; confirm its `preReleaseVersion` train and that its number is at or above the threshold.
3. In ASC, create the pack IAPs (`create-iap.mjs`, attach review screenshots), then `rocket draft <app> <version>`, `rocket meta`, with store copy that labels paid features (2.3.2) and the optional-support note.
4. `rocket submit <app> <version> --build <that run number>` so exactly that build is attached, never the newest by accident.
5. Flip the base price to free with the same release (`rocket price <app> free --apply`), only when the owner approves the submission. Do not flip the price earlier: until the freemium build is live, new buyers must still get the paid app.
6. After approval, verify on a clean device that a new free download is locked and an existing buyer keeps everything.

## 8. Marketing, store copy and screenshot plan (paid base + packs)

- Store copy (9 locales via `rocket meta --locale all`, label paid features per 2.3.2): lead with the unchanged paid game; add a line "Optional layout packs ($1.99) and a Complete Collection are available as in-app purchases." Mention the free pack of your choice. No other-platform names.
- In-app purchase listing text: pack "Zen Pack - six calm layouts"; Complete Collection "Every layout pack, with music and backgrounds".
- Screenshots: keep the existing set; add one tile per launch pack showing its signature layout and theme, captioned with the pack name, plus the pack sheet (hermetic UI-test mode, `-TilebreakUITestFree`-style flag to be re-added when packs ship). Capture in the Hank guest only.
- Ship timing: one wave with the rest of the paid features; no submissions until the owner says so. Translations for the new sheet strings (Layout Packs, Complete Collection, the optional-support wording above) are produced with `rocket loc translate` + `lint` before release; the sheet is unreachable until the first pack ships.

## 9. Player Won adapter notes (MillerSuite, from the Suite session, 2026-12-12)

- Pin the package to blaineam/ark main `b6173937e465727ecb4b59e66a88b1eeea8d0b12` (`ARK_REF`).
- No app list in the public repo: build the catalog with `SuiteCatalog(registryJSON:)` from `_private/miller-suite-registry.json`, bundled as an app resource, never committed to Ark or any public repo.
- `KeychainEntitlementStore(service: "com.blainemiller.suite.entitlement")`, `CloudKitEntitlementStore(containerID: "iCloud.com.blainemiller.suite")`. `SuiteBenefit.bundleID` is gone.
- Adapter: refresh on launch, foreground and Transaction.updates, cache `covers(bundleID:)` into a Bool behind `PackEntitlementSource.isActive`, then set `CollectionStore.bundles`.
- StoreKit only; no Google Play Billing.

## 10. Build status (2026-12-12)

Done: `tools/packs/author.py` (36 launch layouts for zen, ocean, cosmos, forest, castle, neon; validated counts, support and overlap; contact sheets in `tools/packs/sheets/`), the data loader (`PackCatalog`), `Layout.ID` as an extensible struct, picker/lapse behaviour, pack sheet and settings entry, unit tests (`PackCatalogTests`, `CollectionAccessTests`). Model/Store files pass `swiftc -typecheck`; the full app was NOT built and NO tests have run (host Mac load ~300; QA only in the Hank guest).

Not done: pack music and backgrounds (themes per pack), locked-layout previews, art review of the silhouettes (first pass, owner to review the sheets), 9-locale strings for the pack sheet and the 36+6 names, Rust/WASM/Android pickup of the JSON, ASC IAPs (create once content is complete), review screenshots, final build and Soren run.

## 10b. Second wave (2026-12-22, 1.7.0)

Built: `desert`, `arctic`, `carnival`, `pirate`, `dino`, `pixel` (36 boards, themes, music, 9 languages). Shapes are height maps in `Tools/packs/wave2.py`; run `author.py`, then `verify.py`.

What the numbers said about the first wave: a player who takes any visible match clears its Classic boards 19 to 49% of the time, because almost all of them are one pile up to 7 tiles high. The base boards people can read at a glance (Turtle, Diamond, Tower) sit at 50 to 80% with twice the open matches per move. So wave 2 caps height at 5, uses 8 columns, and varies the structure (islands, courtyards, long rows, half steps). Its Classic boards run from 66% (Ice Shelf) down to 27% (Aurora Ribbon), and each pack is ordered easiest first.

Some names moved from the table above: Treasure Chest replaces Parrot, Bone replaces Fern, Space Bug replaces Invader, Maze replaces Pac Maze.

Before these can be sold: create the six `com.blainemiller.Tilebreak.pack.<slug>` products ($1.99 like the others unless the owner says otherwise), run `Tools/asc/iap-localizations.mjs`, attach review screenshots. Until a product exists its buy button shows "…" and stays disabled; the free pick and the Complete Collection already unlock the pack. To make a pack free for everyone, add its slug to `CollectionAccess.includedSlugs`.

Friends games: the Rust/WASM core in Tether has only the 23 base layouts, so by the code a guest in a web browser can't load any pack board, old or new. App players can. Not fixed here.

## 11. ASC setup (2026-12-12)

Created via `rocket scripts/create-iap.mjs` (unsubmitted, MISSING_METADATA until a review screenshot is attached with the build): `com.blainemiller.Tilebreak.pack.{zen,ocean,cosmos,forest,castle,neon}` at $1.99 and `com.blainemiller.Tilebreak.collection` (Complete Collection) at $14.99, all non-consumable, en-US only. Launch copy promises board shapes only (no music or backgrounds yet). Still to do: IAP localizations for the other 8 languages, review screenshots (Hank guest), attach to the build, final upload. Full app + test targets compile (`build-for-testing`, iOS Simulator, no sim run).

## Player Won and Ultimate (1.7.1)

`Store/PlayerWonBridge.swift` asks the vendored `Packages/MillerSuite` whether a
Player Won or Ultimate entitlement (this app's, or one shared by another suite
game through the `com.blainemiller.suite` keychain group) covers Tilebreak; if it
does, `CollectionStore.bundleActive` opens the full game and every pack. All
purchases are sold on one screen, `UI/Store/PaywallSheet.swift` (art in
`PaywallArt.swift`). The private app registry
(`Resources/miller-suite-registry.json`) and `AppleRootCA-G3.cer` ship in the app
bundle. `Tilebreak.storekit` carries local versions of all products for
`TilebreakUITests/SuiteScreenTests`.
