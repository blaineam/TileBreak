#!/usr/bin/env python3
"""Tilebreak layout-pack authoring tool.

Turns ASCII silhouettes into stacked tile layouts, validates them and writes
one JSON per pack (Tilebreak/Resources/Packs/<slug>.json) plus a PNG contact
sheet per pack for owner review (tools/packs/sheets/<slug>.png).

Layout format (same grid as Layout.mask in Layout.swift): each tile occupies a
2x2 block, a position names its upper-left cell, z is the layer. Layer k+1 is
the silhouette eroded k steps, sitting directly on the cells below, so every
tile is fully supported. `layers` caps the stack height.

The packs added in 1.7.0 live in wave2.py, drawn as height maps. After any
change run verify.py, which plays every layout to the end.
"""
import json, os, sys
from PIL import Image, ImageDraw
import wave2

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "..", "..", "Tilebreak", "Resources", "Packs")
SHEETS = os.path.join(ROOT, "sheets")

def from_heights(heights):
    """Silhouette rows from per-column building heights (bottom aligned)."""
    top = max(heights)
    return ["".join("#" if top - r <= h else "." for h in heights) for r in range(top)]

def skyline_rows():
    """A city skyline: 5 buildings of clearly different heights (two of them 2 columns
    wide), flat rooftops, an antenna on the tallest, a few window gaps."""
    heights = [7, 7, 11, 9, 5, 8, 6]          # buildings: columns 0-1, 2-3 (antenna on 2), 4, 5, 6
    gaps = {(1, 2), (1, 4), (3, 3), (3, 6), (5, 4)}   # (column, level from the bottom)
    top = max(heights)
    return ["".join("#" if top - r <= h and (c, top - r) not in gaps else "." for c, h in enumerate(heights))
            for r in range(top)]

# (id, name, mode, layers, silhouette rows)
PACKS = {
 "zen": ("Zen Garden", [
  ("zen.koi", "Koi", "arcade", 2, [
   "..##..", ".####.", "######", ".####.", "..###.", "...##.", "..##.."]),
  ("zen.lotus", "Lotus", "arcade", 2, [
   "#.##.#", "######", ".####.", ".####.", "######", "#.##.#"]),
  ("zen.stonelantern", "Stone Lantern", "arcade", 2, [
   "..##..", ".####.", "######", "..##..", ".####.", "..##..", ".####."]),
  ("zen.pagoda", "Pagoda", "classic", 4, [
   "...#...", "..###..", ".#####.", "..###..", ".#####.", "#######", ".#####.", "#######", "..###..", ".#####."]),
  ("zen.rockgarden", "Rock Garden", "classic", 4, [
   "#######", "#.###.#", "#.....#", "#.###.#", "#.....#", "#.###.#", "#######"]),
  ("zen.toriipath", "Torii Path", "classic", 4, [
   "#######", "#######", "..###..", ".#####.", "#.###.#", "#.###.#", ".#####.", "#.###.#", "#.###.#", ".#####."]),
 ]),
 "ocean": ("Ocean Deep", [
  ("ocean.jellyfish", "Jellyfish", "arcade", 2, [
   ".####.", "######", "######", ".####.", "#.##.#", ".#..#.", "#.##.#"]),
  ("ocean.seahorse", "Seahorse", "arcade", 1, [
   "###...", "####..", ".###..", "..###.", "..###.", "..###.", ".###..", ".##...", ".#.##.", "..###."]),
  ("ocean.anchor", "Anchor", "arcade", 2, [
   "..##..", ".####.", "..##..", "######", "..##..", "#.##.#", "######", ".####."]),
  ("ocean.whale", "Whale", "classic", 4, [
   "..#####", ".######", "#######", "#######", "#######", "######.", ".####..", "..###..", "#.##..."]),
  ("ocean.shipwreck", "Shipwreck", "classic", 4, [
   "...#...", "..###..", ".#####.", "..###..", "#######", "#######", ".#####.", "..###..", "#######"]),
  ("ocean.coralreef", "Coral Reef", "classic", 4, [
   "#..#..#", "##.#.##", ".#####.", "#.###.#", "##.#.##", ".#####.", "#######", "#######", "#######"]),
 ]),
 "cosmos": ("Cosmos", [
  ("cosmos.rocket", "Rocket", "arcade", 2, [
   "..##..", ".####.", ".####.", ".####.", ".####.", "######", "######", "#.##.#"]),
  ("cosmos.saturn", "Saturn", "arcade", 2, [
   "..##..", ".####.", "######", "######", ".####.", "..##.."]),
  ("cosmos.comet", "Comet", "arcade", 2, [
   "..####", ".#####", ".#####", ".####.", ".###..", "###...", "##....", "#....."]),
  ("cosmos.spacestation", "Space Station", "classic", 4, [
   "#.###.#", "#.###.#", "#######", "#######", "#######", "#######", "#.###.#", "#.###.#"]),
  ("cosmos.galaxy", "Galaxy Spiral", "classic", 4, [
   "#####..", "#......", "#.####.", "#.#....", "#.###.#", "....#.#", ".####.#", "......#", "..#####"]),
  ("cosmos.moonbase", "Moon Base", "classic", 4, [
   "..###..", ".#####.", "#######", "#######", "#######", "..###..", "..###..", "###.###", "###.###"]),
 ]),
 "forest": ("Enchanted Forest", [
  ("forest.mushroom", "Mushroom", "arcade", 2, [
   ".####.", "######", "######", "######", "..##..", "..##..", ".####."]),
  ("forest.owl", "Owl", "arcade", 2, [
   "#....#", "######", "######", "######", ".####.", ".####.", "..##.."]),
  ("forest.acorn", "Acorn", "arcade", 2, [
   "..##..", ".####.", "######", "######", ".####.", ".####.", "..##.."]),
  ("forest.greatoak", "Great Oak", "classic", 4, [
   "..###..", ".#####.", "#######", "#######", ".#####.", "..###..", "...#...", "..###..", ".#####."]),
  ("forest.fairyring", "Fairy Ring", "classic", 4, [
   ".#####.", "##...##", "#.....#", "#.....#", "#.....#", "##...##", ".#####.", "#######"]),
  ("forest.deerglade", "Deer Glade", "classic", 4, [
   "#.....#", "##...##", ".#####.", "..###..", "..###..", ".#####.", "#######", "#######", "#.###.#", "#.###.#"]),
 ]),
 "castle": ("Castle and Dragons", [
  ("castle.shield", "Shield", "arcade", 2, [
   "######", "######", "######", ".####.", ".####.", "..##.."]),
  ("castle.sword", "Sword", "arcade", 1, [
   "..##..", "..##..", "..##..", "..##..", "..##..", "..##..", "..##..", "..##..", "..##..", "######", "######", "..##..", ".####."]),
  ("castle.crown", "Royal Crown", "arcade", 2, [
   "#.##.#", "######", "######", "######", "######"]),
  ("castle.castle", "Castle", "classic", 4, [
   "#.#.#.#", "#######", "#######", "..###..", "#######", "#######", "#######", "#######", "##.#.##"]),
  ("castle.dragon", "Dragon", "classic", 4, [
   "#.....#", "##...##", "#######", "#######", ".#####.", "..####.", ".#####.", "######.", "#.###..", "...##.."]),
  ("castle.drawbridge", "Drawbridge", "classic", 4, [
   "#.###.#", "#.###.#", "#######", "#######", "#.###.#", "#.###.#", "#.###.#", "#######"]),
 ]),
 "neon": ("Tokyo Neon", [
  ("neon.vendingmachine", "Vending Machine", "arcade", 2, [
   "######", "#.####", "######", "#.####", "######", "######", "######"]),
  ("neon.catsign", "Cat Sign", "arcade", 2, [
   "#....#", "##..##", "######", "######", "######", ".####.", "..##.."]),
  ("neon.ramenbowl", "Ramen Bowl", "arcade", 2, [
   "#.#.#.", "######", "######", ".####.", "..##..", ".####."]),
  ("neon.skyline", "Skyline", "classic", 0, skyline_rows()),
  ("neon.crossing", "Shibuya Crossing", "classic", 3, [
   "#######", "#.#.#.#", "#######", "#.#.#.#", "#######", "#.#.#.#", "#######", "#.#.#.#"]),
  ("neon.tower", "Neon Tower", "classic", 4, [
   "..###..", "..###..", "..###..", ".#####.", ".#####.", "..###..", ".#####.", "#######", "#######", "#######"]),
 ]),
}

def cells(rows):
    return {(c, r) for r, row in enumerate(rows) for c, ch in enumerate(row) if ch == "#"}

def erode(s):
    return {(c, r) for (c, r) in s if all(((c+dc, r+dr) in s) for dc, dr in ((1,0),(-1,0),(0,1),(0,-1)))}

def erode_soft(s):
    """Keeps cells with at least 3 of 4 neighbours (gentler than erode)."""
    return {(c, r) for (c, r) in s
            if sum(((c+dc, r+dr) in s) for dc, dr in ((1,0),(-1,0),(0,1),(0,-1))) >= 3}

def build_classic(rows, target=144, flat=False):
    """Stack soft-eroded layers (same footprint when erosion would collapse)
    until the board reaches the target, then trim the top layer to fit."""
    cur = cells(rows)
    stack, total = [], 0
    while total < target and len(stack) < 7:
        stack.append(cur); total += len(cur)
        nxt = cur if flat else erode_soft(cur)
        cur = nxt if len(nxt) >= max(6, int(len(cur) * 0.55)) else cur
    pos = [(c*2, r*2, z) for z, s in enumerate(stack) for (c, r) in sorted(s, key=lambda t: (t[1], t[0]))]
    while len(pos) > target:   # trim from the top layer, outermost last-row first
        top = max(pos, key=lambda p: (p[2], p[1], p[0]))
        pos.remove(top)
    if len(pos) % 2:
        pos.remove(max(pos, key=lambda p: (p[2], p[1], p[0])))
    return pos

def build(rows, layers, mode="arcade"):
    return build_classic(rows, flat=(layers == 0)) if mode == "classic" else build_arcade(rows, layers)

def build_arcade(rows, layers):
    base = cells(rows)
    stack, cur = [], base
    for z in range(layers):
        if not cur: break
        stack.append(cur)
        cur = erode(cur)
    pos = [(c*2, r*2, z) for z, s in enumerate(stack) for (c, r) in sorted(s, key=lambda t: (t[1], t[0]))]
    if len(pos) % 2:  # drop the top-most, right-most tile to make the count even
        top = max(pos, key=lambda p: (p[2], -p[1], p[0]))
        pos.remove(top)
    return pos

def validate(lid, mode, pos):
    errs = []
    if len(pos) % 2: errs.append("odd count")
    if len(set(pos)) != len(pos): errs.append("duplicate position")
    xs = [p[0] for p in pos]
    if mode == "arcade":
        if not (24 <= len(pos) <= 84): errs.append(f"arcade count {len(pos)} outside 24-84")
        if max(xs) + 2 > 12: errs.append("arcade wider than 6 columns")
    else:
        if not (128 <= len(pos) <= 144): errs.append(f"classic count {len(pos)} outside 128-144")
        if max(xs) + 2 > 16: errs.append("classic wider than 8 columns")
        if max(p[1] for p in pos) + 2 > 26: errs.append("classic taller than 13 rows")
    # same-layer overlap: tiles are 2x2, so two tiles on one layer must not overlap
    seen = {}
    for x, y, z in pos:
        for dx in (0, 1):
            for dy in (0, 1):
                if (x+dx, y+dy, z) in seen: errs.append(f"overlap at {(x, y, z)}")
                seen[(x+dx, y+dy, z)] = 1
    # support: every z>0 tile sits on a tile one layer below at the same x,y
    base = set(pos)
    for x, y, z in pos:
        if z > 0 and (x, y, z-1) not in base: errs.append(f"unsupported {(x, y, z)}")
    return errs

def sheet(slug, name, items):
    cell, pad = 14, 24
    cols = 3
    w = cols * (7*cell*2 + pad) + pad
    h = 2 * (11*cell*2 + 64) + pad
    img = Image.new("RGB", (w, h), (24, 26, 34)); d = ImageDraw.Draw(img)
    d.text((pad, 6), f"{name}  ({slug})", fill=(230, 230, 240))
    for i, (lid, lname, mode, pos) in enumerate(items):
        ox = pad + (i % cols) * (7*cell*2 + pad)
        oy = 30 + (i // cols) * (11*cell*2 + 64)
        d.text((ox, oy), f"{lname}  [{mode}, {len(pos)} tiles]", fill=(200, 200, 215))
        for x, y, z in sorted(pos, key=lambda p: p[2]):
            px, py = ox + x*cell + z*3, oy + 18 + y*cell - z*3
            shade = 150 + z*25
            d.rectangle([px, py, px + 2*cell - 2, py + 2*cell - 2], fill=(shade, shade-30 if z == 0 else shade-10, 90 + z*30), outline=(20, 20, 30))
    os.makedirs(SHEETS, exist_ok=True)
    img.save(os.path.join(SHEETS, f"{slug}.png"))

def main():
    os.makedirs(OUT, exist_ok=True)
    bad = False
    packs = {slug: (name, [(lid, lname, mode, build(rows, layers, mode)) for lid, lname, mode, layers, rows in ls])
             for slug, (name, ls) in PACKS.items()}
    packs |= {slug: (name, [(lid, lname, mode, wave2.build(pieces)) for lid, lname, mode, pieces in ls])
              for slug, (name, ls) in wave2.WAVE2.items()}
    for slug, (name, layouts) in packs.items():
        items, doc = [], []
        for lid, lname, mode, pos in layouts:
            errs = validate(lid, mode, pos)
            print(f"{lid:28s} {mode:7s} {len(pos):4d}  {'OK' if not errs else errs}")
            bad |= bool(errs)
            items.append((lid, lname, mode, pos))
            doc.append({"id": lid, "name": lname, "mode": mode,
                        "positions": [list(p) for p in pos]})
        with open(os.path.join(OUT, f"{slug}.json"), "w") as f:
            json.dump({"slug": slug, "name": name, "layouts": doc}, f, separators=(",", ":"))
        sheet(slug, name, items)
    sys.exit(1 if bad else 0)

if __name__ == "__main__":
    main()
