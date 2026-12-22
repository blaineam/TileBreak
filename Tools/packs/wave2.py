"""Second wave of layout packs (1.7.0), drawn as height maps.

The launch packs grow every big board from one outline, so most of them end up
as one tall pile in the middle. These boards are sculpted instead: a digit is
how many tiles are stacked on that cell and '.' is empty table, which allows
islands, courtyards, separate peaks, long single rows and half-step placements.

A piece is (x, y, rows) in grid units (a tile is 2x2), so an odd x or y shifts
the piece by half a tile. Within a pack the three Arcade boards come first and
then the three Classic ones, each group from easiest to hardest as measured by
`verify.py --difficulty`; re-measure before changing the order.
"""

def P(*rows): return [(0, 0, list(rows))]

WAVE2 = {
 "desert": ("Desert Oasis", [
  ("desert.palm", "Palm", "arcade", P(".11.11", "122221", "1.22.1", "..22..", "..22..", "..11..", ".1111.")),
  ("desert.scarab", "Scarab", "arcade", P("1.11.1", ".1221.", "122221", ".1331.", "122221", ".1221.", "1.11.1")),
  ("desert.camel", "Camel", "arcade", P("....11", ".2..2.", "222.2.", "22222.", "22222.", "2...2.", "1...1.")),
  ("desert.dunes", "Dunes", "classic", [(r % 2, 2 * r, [row]) for r, row in enumerate(
    ["1234321", "2343211", "3432112", "1123432", "1234321", "2112343", "1234321", "3432112", "1123432"])]),
  ("desert.oasis", "Oasis Town", "classic", P(".344443.", "34....43", "4..22..4", "4.2442.4", "4.2442.4", "4..22..4", "34....43", ".344443.")),
  ("desert.caravan", "Caravan", "classic", P("23434342", "......22", "24343432", "22......", "23434342", "......22", "24343432", "22......", "23434332")),
 ]),
 "arctic": ("Arctic Aurora", [
  ("arctic.snowflake", "Snowflake", "arcade", [(4, 0, ["1", "2", "2", "4", "2", "2", "1"]), (0, 6, ["12"]), (6, 6, ["21"]), (2, 2, ["2"]), (6, 2, ["2"]), (2, 10, ["2"]), (6, 10, ["2"]), (0, 1, ["1"]), (8, 1, ["1"]), (0, 11, ["1"]), (8, 11, ["1"])]),
  ("arctic.penguin", "Penguin", "arcade", P("..11..", ".1221.", ".1221.", "122221", "1.22.1", "..22..", ".1..1.")),
  ("arctic.igloo", "Igloo", "arcade", P("..11..", ".1221.", "122221", "122221", "12..21", "11..11")),
  ("arctic.iceshelf", "Ice Shelf", "classic", [(0, 0, ["1222.221", "2333.332", "2333.332", ".222.22."]), (0, 9, ["22.23322", "33.34433", "33.34433", "22.22222"])]),
  ("arctic.polarbear", "Polar Bear", "classic", P(".2......", "2221....", "22344432", ".2444443", ".2444443", ".3333333", ".33..33.", ".33..33.")),
  ("arctic.aurora", "Aurora Ribbon", "classic", [(2 * c, dip + 6 * band, [height] * 2)
    for band, height in enumerate("243") for c, dip in enumerate((0, 1, 2, 3, 3, 2, 1, 0))]),
 ]),
 "carnival": ("Carnival", [
  ("carnival.clownhat", "Clown Hat", "arcade", [(5, 0, ["2"]), (4, 2, ["11"]), (3, 4, ["121"]), (2, 6, ["1221"]), (1, 8, ["12221"]), (0, 10, ["122221"])]),
  ("carnival.ticket", "Ticket", "arcade", P("222.22", "222.22", ".22.2.", "222.22", "222.22")),
  ("carnival.balloon", "Balloon", "arcade", [(0, 0, [".1221.", "123321", "123321", ".1221.", "..11.."]), (5, 10, ["1"]), (4, 12, ["1"]), (5, 14, ["2"])]),
  ("carnival.carousel", "Carousel", "classic", [(0, 0, ["..1221..", ".234432.", "23444432", "3.4..4.3", "3.4..4.3", "3.4..4.3", "22333322", ".233332."]), (7, 8, ["2"])]),
  ("carnival.bigtop", "Big Top", "classic", P("...11...", "..2332..", ".233332.", "23344332", "32322323", "32322323", "32322323", "322..223", "322..223")),
  ("carnival.ferriswheel", "Ferris Wheel", "classic", P("..4334..", ".4.22.4.", "4..22..4", "32244223", "32244223", "4..22..4", ".4.22.4.", "..4334..", "..2..2..", ".22..22.")),
 ]),
 "pirate": ("Pirate Cove", [
  ("pirate.skull", "Skull", "arcade", P(".1221.", "122221", "2.22.2", "122221", ".1221.", ".1111.")),
  ("pirate.chest", "Treasure Chest", "arcade", P(".1221.", "122221", "1.11.1", "123321", "123321", "111111")),
  ("pirate.compass", "Compass", "arcade", P("..11..", "..22..", "122221", "233332", "122221", "..22..", "..11..")),
  ("pirate.lighthouse", "Lighthouse", "classic", P("...33...", "22.33.22", "...33...", "..2332..", "..3333..", "..2332..", "..3333..", ".233332.", "23444432", "22222222")),
  ("pirate.treasuremap", "Treasure Map", "classic", P("33333333", "13111111", "11131111", "1.111311", "11211111", "11115151", "11111511", "11115151", "33333333")),
  ("pirate.galleon", "Galleon", "classic", P("..1..1..", ".22.22..", "333.333.", "333.333.", ".22.22..", "..1..1..", "3......3", "44444444", ".444444.", "..3333..")),
 ]),
 "dino": ("Dinosaur Valley", [
  ("dino.egg", "Cracked Egg", "arcade", P("..11..", ".1221.", "122221", "1.11.1", "122221", ".1221.", "..11..")),
  ("dino.footprint", "Footprint", "arcade", P("1.11.1", "2.22.2", "2.22.2", ".2222.", ".2332.", "..22..")),
  ("dino.bone", "Bone", "arcade", P("22..22", "222222", "..22..", "..22..", "..22..", "222222", "22..22")),
  ("dino.trex", "T-Rex", "classic", P("...3333.", "...34433", "...333..", "..333...", "..34422.", "3.3443..", "333443..", ".33333..", "..3.33..", "..33.34.")),
  ("dino.longneck", "Long Neck", "classic", [(0, 0, ["222"]), (2, 2, ["33"]), (3, 4, ["33"]), (4, 6, ["33"]), (4, 8, ["344443", "444444", "444444", "33..33", "33..33", "33..33"])]),
  ("dino.volcano", "Volcano", "classic", P("...11...", ".1.22.1.", "..3..3..", "..3223..", ".342243.", ".442244.", "34422443", "44422444", "33333333")),
 ]),
 "pixel": ("Pixel Arcade", [
  ("pixel.joystick", "Joystick", "arcade", P("..22..", "..22..", "..11..", "..11..", ".2222.", "222222")),
  ("pixel.spacebug", "Space Bug", "arcade", P("1....1", ".1..1.", ".2222.", "2.22.2", "222222", "1.22.1", ".1..1.")),
  ("pixel.heart", "Heart", "arcade", P("11..11", "222222", "233332", ".2332.", "..22..")),
  ("pixel.maze", "Maze", "classic", P("33433433", "3..3...3", "3.33.3.3", "3....3.3", "3.33.3.3", "3.3....3", "3.3.33.3", "3...3..3", "33334333")),
  ("pixel.boss", "Boss Fight", "classic", P("3......3", "33....33", ".333333.", "33333333", "3..33..3", "3..33..3", "33333333", ".3.33.3.", ".3.33.3.")),
  ("pixel.platformer", "Platformer", "classic", P("444.....", "......44", "..444...", ".......3", "33..444.", ".......3", ".444....", "34433443", "44444444")),
 ]),
}

def build(pieces):
    """Expands height maps into [x, y, z] tiles, shifted so the board starts at 0, 0."""
    pos = [(x + 2 * c, y + 2 * r, z)
           for x, y, rows in pieces for r, row in enumerate(rows)
           for c, ch in enumerate(row) if ch != "." for z in range(int(ch))]
    mx, my = min(p[0] for p in pos), min(p[1] for p in pos)
    return sorted(((x - mx, y - my, z) for x, y, z in pos), key=lambda p: (p[2], p[1], p[0]))
