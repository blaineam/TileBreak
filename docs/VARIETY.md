# Variety and replayability — proposals

Tilebreak's core loop is solid but every session is structurally the
same: pick a board shape, clear 144 tiles, compare against your best.
The two things that already vary — the random layout selector and the
`SolvableGenerator` deal — vary the *arrangement*, never the *goal*.

This is a menu, not a plan. Each item has an effort estimate and a
recommendation. Only the two marked **Implemented** are built; nothing
else here should be taken as committed work.

Effort estimates assume the current architecture, including the
mode/layout split added with Arcade (tile count is a layout parameter,
so new boards are cheap) and the `GameResult` + `AchievementContext`
plumbing (so new per-game rules have somewhere to live).

---

## Implemented

### Arcade mode — reduced tile counts, larger tiles
**Effort: M (done).** Four layouts at 48–72 tiles, tracked separately
from Classic. The real win is structural: `Layout` now carries
`tileCount`, and `SolvableGenerator` deals to whatever a layout
declares, so *any* future board of any even size costs roughly a dozen
lines. Everything below that involves new boards is cheaper because of
this.

### Achievements
**Effort: M (done).** 19 goals spanning speed, precision, combos,
exploration and persistence. Gives players a reason to deliberately
play differently — a no-tools run, a speed run, a tour of every layout
— rather than replaying the same way for a higher number.

---

## Recommended next

### 1. Daily seeded challenge
**Effort: S–M. Recommendation: do this first.**

One board per calendar day, generated from a seed derived from the
date, identical for every player. Adds a reason to open the app on a
day you weren't otherwise going to, and makes scores comparable in a
way per-player random deals never can be.

The work is smaller than it looks: `SolvableGenerator` already
concentrates all its randomness in `shuffle()` and `randomElement()`
calls, so threading a seeded RNG through it is a contained change. Then
a "Daily" entry point, a separate score table keyed by date, and a
"done today" marker.

Why it is the strongest option: highest retention-per-unit-effort of
anything here, it reuses the per-mode score plumbing that already
exists, and it is the only idea that creates a shared reference point
between players without a server. Pairs naturally with the existing
Game Center leaderboards.

Caveat worth deciding up front: what happens when a player replays the
day's board. Best-of-first-attempt is the honest default; allowing
retries makes the comparison meaningless.

### 2. Rotating modifiers
**Effort: M. Recommendation: do, after dailies.**

A modifier changes one rule for one game — *no undo*, *no hints*,
*time attack* (fixed clock, clear as much as you can), *sudden death*
(one mismatch ends it), *fog* (only the top layer's faces are visible).

Each is a small, local change: most are a flag consulted by an existing
guard in `GameState`, and the tool-related ones already have their
counters. Time attack is the largest because it needs a countdown
presentation and a different end condition.

This is the highest *fun-per-line* option — it makes the same board
feel like a different game. It also composes with dailies (a daily with
a rotating modifier) and with achievements, so its value compounds with
whatever is built first. Start with two or three, not all five.

### 3. More layouts
**Effort: XS each. Recommendation: do continuously, as filler.**

Now that tile count is a parameter and `LayoutCatalog.stack(_:)` exists,
a new board is a handful of numbers plus a catalog entry. There is no
architectural work left here — it is content.

Cheapest possible variety. Worth adding a couple whenever something
else is being touched, rather than as a project of its own.

---

## Worth considering

### 4. Unlockable tile sets and themes
**Effort: S (mechanism) + M–L (art). Recommendation: maybe — depends on art appetite.**

`TileFaceSet` and `Theme` catalogs already exist and are already
user-switchable, so gating them behind achievements is nearly free —
the achievement system already tracks everything needed.

The catch is that this is only motivating if there are desirable sets
to unlock, and that is an art problem, not an engineering one. The
mechanism without new art just takes existing options away from players
who currently have them, which is strictly worse. Do not ship the gate
before the content.

### 5. Procedurally generated layouts
**Effort: L. Recommendation: not yet.**

Generate layout silhouettes rather than hand-authoring them.

The hard part is not generation, it is quality control: a layout must
be solvable (`findRemovalOrder` must succeed), fit a phone's grid
budget, and — the part no test can assert — actually *look* like
something. The Kite layout in this branch is a live example of the risk:
the obvious concentric-diamond construction produced a board 9 columns
wide that would have rendered smaller tiles than Classic, and it took a
test plus a redesign to catch. A generator will produce that class of
mistake continuously.

Hand-authored layouts are cheap enough (XS each) that this solves a
problem Tilebreak does not have. Revisit only if the layout count needs
to reach the high dozens.

### 6. Gentle progression / level ladder
**Effort: M–L. Recommendation: probably not.**

A sequence of boards of increasing difficulty with a persistent
position in the ladder.

This pulls against what Tilebreak currently is: a pick-up-and-play
puzzle where every session is self-contained and nothing is withheld.
A ladder means content the player cannot reach yet, and a progression
they can fall behind on. Achievements already provide direction without
locking anything away.

Listed for completeness because it was raised, but the honest
recommendation is that dailies and modifiers deliver more variety for
less effort and without changing the game's character.

---

## Suggested order

1. **Daily seeded challenge** — best retention per unit effort, reuses
   existing score plumbing.
2. **Rotating modifiers** — best fun per line; compounds with dailies.
3. **More layouts** — continuous filler, effectively free now.
4. Unlockable sets *if* new art is happening anyway.
5. Skip procedural layouts and the progression ladder for now.

Doing 1 and 2 together would give Tilebreak a genuinely different board
and a genuinely different goal every day, which is most of what
"something different each time" asks for.
