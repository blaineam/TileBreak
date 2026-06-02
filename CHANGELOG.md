# Changelog

All notable changes to Tilebreak are documented here.

## [Unreleased]

### Changed
- **Icons & Garden face sets now render in full color.** SF Symbol faces previously collapsed to a single flat tint per tile (effectively monochrome). They now use the symbols' intrinsic multicolor variants, and apply the per-suit color via `.automatic`-mode tinting so the many non-multicolor symbols (geometric shapes, tools, arrows) still pick up their suit color instead of collapsing to one flat color.
- Symbol faces are baked with a theme-aware contour outline — dark on light themes (Ivory, Jade, Cherry, Lantern), light on dark themes (Midnight, Cyber) — so pale multicolor glyphs (clouds, moon, snowflake) stay legible on every tile face.
- The Settings face-set picker preview now follows the selected theme — its tile face, bevel, and stroke use the active theme's colors instead of fixed cream — and renders glyphs through the same code path as the board (shared `TileNode` rendering), so the preview accurately reflects what you'll see in-game.
