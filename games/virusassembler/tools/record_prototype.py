"""Whole games of the design's prototype, recorded for the tests: at each turn the
piece, every place it fits with its bonds, where it was docked, what fell, and
how much protein had come. The Tcl game must play the same.

    python3 tools/record_prototype.py        # writes tests/fixtures/<entry>.json

Run again when docs/superpowers/specs/2026-12-16-capsid/prototype.py changes: a
test compares its SHA-256. Sites are numbered from 0 here, as in the levels.
"""
import hashlib, json, os, random, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SPEC = os.path.join(ROOT, "docs/superpowers/specs/2026-12-16-capsid")
sys.path.insert(0, SPEC)
import numpy as np
import prototype as P

SUM = hashlib.sha256(open(os.path.join(SPEC, "prototype.py"), "rb").read()).hexdigest()


def game(entry, player, seconds, seed):
    """P.play, turn by turn, written down."""
    pos, nb = P.lattice(entry)
    rng, (_, rate, ends) = random.Random(seed), P.LEVELS[entry]
    free = set(pos)
    if ends:
        _, V = np.linalg.eigh(np.cov(np.array(list(pos.values())).T))
        free = {c for c in pos if not ends[0] <= pos[c] @ V[:, 2] <= ends[1]}
    total, shell = len(free), set(pos) - free
    pieces, weak, n, t, came, coming, bag, turns, lost, fell = [], {}, 0, 0.0, P.START, None, [], [], False, 0
    where = lambda s: sorted(c - 1 for c in s)
    start = where(free)
    while free and n < 400:
        loose, dt = len(free), 0
        if seconds:
            dt = max(1.5, rng.gauss(seconds, 0.3 * seconds))
            t += dt
            built = total - len(free)
            came = min(total, max(came + rate * dt, built + P.FLOOR))
            loose = came - built
            if loose > P.CLUMP:
                lost = True
                turns.append(dict(dt=dt, came=came))
                break
        piece = coming or P.deal(nb, free, shell, int(loose), rng, bag)
        F = P.places(piece, nb, free, shell)
        if not F:
            piece = P.deal(nb, free, shell, int(loose), rng, bag)
            F = P.places(piece, nb, free, shell)
        coming = P.deal(nb, free, shell, int(loose), rng, bag)
        order = sorted(F, key=sorted)
        if player == "best":
            top = max(F.values())
            at = rng.choice([x for x in order if F[x] == top])
        elif player == "glance":
            at = max(rng.sample(order, min(3, len(order))), key=F.get)
        else:
            at = rng.choice(order)
        free -= at
        shell |= at
        pieces.append(at)
        n += 1
        gone = []
        for q in list(pieces):
            if len(pieces) < 3 or not free:
                break
            bonds = sum(d in shell and d not in q for x in q for d in nb[x])
            if bonds >= P.WEAK * len(q):
                weak.pop(q, None)
            elif weak.setdefault(q, 0) >= P.SAVE:
                pieces.remove(q), weak.pop(q)
                shell -= q
                free |= q
                gone.append(where(q))
                fell += 1
            else:
                weak[q] += 1
        turns.append(dict(dt=round(dt, 6), came=round(came, 6) if seconds else None,
                          joins=[[piece[0]]] + [list(j) for j in piece[1:]],
                          places=[[where(x), F[x]] for x in order], docked=where(at), fell=gone,
                          weak=sorted(where(q) for q in weak)))
    real = P.play(entry, player, seconds, seed)
    assert real["closed"] == (not free) and real["pieces"] == n and real["fell"] == fell and abs(real["time"] - t - P.FELL * fell) < 1e-9
    return dict(player=player, clock=bool(seconds), start=start, closed=not free, lost=lost, pieces=n, fell=fell,
                time=round(real["time"], 6), turns=turns)


os.makedirs(os.path.join(ROOT, "tests/fixtures"), exist_ok=True)
for entry in P.LEVELS:
    games = [game(entry, "glance", 7, 1), game(entry, "anywhere", 4, 2 if entry != "1QGT" else 5), game(entry, "anywhere", None, 3)]
    out = os.path.join(ROOT, "tests/fixtures", entry + ".json")
    json.dump(dict(prototype=SUM, entry=entry, games=games), open(out, "w"), separators=(",", ":"))
    print(entry, [(g["pieces"], g["fell"], "lost" if g["lost"] else "closed") for g in games], os.path.getsize(out))
