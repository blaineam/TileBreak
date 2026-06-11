# Changelog

All notable changes to Tilebreak are documented here.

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
