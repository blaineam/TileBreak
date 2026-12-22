#!/usr/bin/env python3
"""Proves every shipped pack layout can be won, and measures how hard it is.

    python3 Tools/packs/verify.py                    # every pack, 100 deals per rule set
    python3 Tools/packs/verify.py --difficulty arctic pixel

For each layout and both rule sets it deals a board the way the app does (walk
the empty shape removing two free tiles at a time, then put matching tiles on
that order), then plays the board back move by move under the real rules:
both tiles free, both tiles matching, nothing left at the end. Exit code 1 if
any deal can't be finished. No dependencies; the rules mirror Board.swift,
TileSet.swift and SolvableGenerator.swift.

`retry` is how often one walk paints itself into a corner and is thrown away.
The app keeps trying, so it only costs time, but keep it under half.

`casual` is how often a player who takes any visible match (leaning towards
high tiles, never planning ahead, no Shuffle or Undo) clears the board. It is
what the order inside a pack is based on. `choices` is the average number of
matches open to them per move.
"""
import argparse, json, os, random, sys
from collections import defaultdict
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
PACKS = os.path.join(HERE, "..", "..", "Tilebreak", "Resources", "Packs")


def neighbours(pos):
    """Bit masks per tile: what covers it, what blocks its left, its right."""
    at = {p: i for i, p in enumerate(pos)}
    def mask(cells): return sum(1 << at[c] for c in cells if c in at)
    return [(mask((x + dx, y + dy, z + 1) for dx in (-1, 0, 1) for dy in (-1, 0, 1)),
             mask((x - 2, y + dy, z) for dy in (-1, 0, 1)),
             mask((x + 2, y + dy, z) for dy in (-1, 0, 1))) for x, y, z in pos]


def is_free(i, left, nb):
    cover, l, r = nb[i]
    return not left & cover and (not left & l or not left & r)


def tile_pairs(strict):
    """Match keys of the 72 pairs in the app's 144-tile pool."""
    keys = [f"{s}{n}" for s in "bdc" for n in range(1, 10) for _ in range(2)]
    keys += [f"w{n}" for n in range(4) for _ in range(3 if strict else 2)]
    keys += [f"g{n}" for n in range(3) for _ in range(2)]
    return keys if strict else keys + ["flower"] * 2 + ["season"] * 2


def walk(n, nb, rng):
    left, order = (1 << n) - 1, []
    alive = set(range(n))
    while alive:
        free = [i for i in alive if is_free(i, left, nb)]
        if len(free) < 2: return None
        a, b = rng.sample(sorted(free), 2)
        order.append((a, b)); alive -= {a, b}; left &= ~(1 << a | 1 << b)
    return order


def deal(n, nb, strict, rng, tries=200):
    for t in range(tries):
        order = walk(n, nb, rng)
        if order:
            pairs = tile_pairs(strict); rng.shuffle(pairs)
            face = [None] * n
            for (a, b), k in zip(order, pairs): face[a] = face[b] = k
            return face, order, t
    return None, None, tries


def wins(n, nb, face, order):
    left = (1 << n) - 1
    for a, b in order:
        if a == b or not (left >> a & 1 and left >> b & 1): return False
        if not (is_free(a, left, nb) and is_free(b, left, nb)) or face[a] != face[b]: return False
        left &= ~(1 << a | 1 << b)
    return left == 0


def casual(n, nb, pos, face, rng):
    left, alive, choices, moves = (1 << n) - 1, set(range(n)), 0, 0
    while alive:
        groups = defaultdict(list)
        for i in sorted(alive):
            if is_free(i, left, nb): groups[face[i]].append(i)
        pairs = [(a, b) for g in groups.values() for k, a in enumerate(g) for b in g[k + 1:]]
        if not pairs: return False, choices, moves
        choices += len(pairs); moves += 1
        a, b = rng.choices(pairs, [1 + pos[a][2] + pos[b][2] for a, b in pairs])[0]
        alive -= {a, b}; left &= ~(1 << a | 1 << b)
    return True, choices, moves


def check(job):
    lid, mode, pos, deals, plays = job
    n, nb, rng = len(pos), neighbours(pos), random.Random(lid)
    won = retries = 0
    for strict in (False, True):
        for _ in range(deals):
            face, order, t = deal(n, nb, strict, rng)
            retries += t; won += bool(face) and wins(n, nb, face, order)
    cleared = choices = moves = 0
    for _ in range(plays):
        face, _, _ = deal(n, nb, False, rng)
        ok, c, m = casual(n, nb, pos, face, rng)
        cleared += ok; choices += c; moves += m
    return lid, mode, n, won, 2 * deals, retries / (2 * deals + retries), \
        cleared / plays if plays else None, choices / moves if moves else None


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("slugs", nargs="*", help="packs to check (default: all)")
    ap.add_argument("--deals", type=int, default=100, help="deals per layout and rule set")
    ap.add_argument("--difficulty", action="store_true", help="also play 400 casual games per layout")
    a = ap.parse_args()
    jobs = []
    for slug in a.slugs or sorted(f[:-5] for f in os.listdir(PACKS) if f.endswith(".json")):
        with open(os.path.join(PACKS, slug + ".json")) as f:
            jobs += [(l["id"], l["mode"], [tuple(p) for p in l["positions"]], a.deals, 400 if a.difficulty else 0)
                     for l in json.load(f)["layouts"]]
    bad = 0
    with Pool() as pool:
        for lid, mode, n, won, deals, retry, cas, ch in pool.imap(check, jobs):
            bad += deals - won
            extra = f"  casual {cas:4.0%}  choices {ch:4.1f}" if cas is not None else ""
            print(f"{lid:24s} {mode:8s}{n:4d} tiles  won {won}/{deals}  retry {retry:4.0%}{extra}")
    print(f"{len(jobs)} layouts, {bad} deals that could not be won")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
