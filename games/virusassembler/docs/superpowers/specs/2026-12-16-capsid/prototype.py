"""The rules of the capsid game's 2026-12-16 design, as prototyped.

A reference for the builder, not shipped code: it needs numpy, and the game
is Tcl. It plays whole levels, in both modes, with scripted players.

    python3 prototype.py            # every level, both modes
    python3 prototype.py 1QGT       # one

lattices/<id>.txt, a capsomer a line: cap <id> <x y z> nb <its 5 or 6
neighbours>, as tools/make_level.tcl finds them in the PDB entry.
"""
import math, os, random, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
BAG = (2, 3, 3, 4)            # capsomers a piece: drawn from a bag of these, filled again when empty
WEAK = 1.5                    # a piece with fewer bonds than this a capsomer trembles
SAVE = 1                      # dockings to secure it before it falls
FELL = 10                     # seconds a fallen piece adds to the time (clock)
START, FLOOR, CLUMP = 6, 4, 20  # loose capsomers: at first, never fewer, more than this and they clump
LEVELS = {                    # material arriving, capsomers a second (clock); the sites open at the start
    "3DKT": ("Encapsulin, T = 1", 0.30, None),
    "1CWP": ("Cowpea chlorotic mottle virus, T = 3", 0.25, None),
    "1QGT": ("Hepatitis B core, T = 4", 0.21, None),
    "3E8K": ("HK97 prohead, T = 7", 0.18, None),
    "3J3Y": ("HIV-1 cone", 0.22, (-400, 250)),   # along its axis (Å): both ends open, the body built
}


def lattice(entry):
    """{capsomer: centre}, {capsomer: neighbours in order round it, seen from outside}."""
    P, nb = {}, {}
    for l in open(f"{HERE}/lattices/{entry}.txt"):
        t = l.split()
        k = t.index("nb")
        P[int(t[1])], nb[int(t[1])] = np.array([float(x) for x in t[2:k]]), [int(x) for x in t[k + 1:]]
    mid = sum(P.values()) / len(P)
    P = {c: p - mid for c, p in P.items()}
    for c in P:
        n = P[c] / np.linalg.norm(P[c])
        u = P[nb[c][0]] - P[c]
        u = u - n * (u @ n)
        v = np.cross(n, u)
        nb[c].sort(key=lambda d: math.atan2((P[d] - P[c]) @ v / np.linalg.norm(v), (P[d] - P[c]) @ u / np.linalg.norm(u)))
    return P, nb


# A piece is its capsomers in order: the first, [rings], which is the one the cursor holds; then
# (joined to, through which edge counted from the edge that one was reached by, rings) for the others.

def lay(piece, nb, site, spin, free):
    """The sites the piece covers with its first capsomer on `site` at `spin`, or None when it does not fit."""
    if len(nb[site]) != piece[0] or site not in free:
        return None
    at, came = [site], [nb[site][spin % len(nb[site])]]
    for to, edge, rings in piece[1:]:
        p = at[to]
        q = nb[p][(nb[p].index(came[to]) + edge) % len(nb[p])]
        if q not in free or q in at or len(nb[q]) != rings:
            return None
        at.append(q), came.append(p)
    return at


def cut(nb, free, shell, size, rng):
    """A piece cut out of the empty sites, its first capsomer touching the shell: so it fits there."""
    site = rng.choice(sorted(c for c in free if any(d in shell for d in nb[c])) or sorted(free))
    at, came, piece = [site], [rng.choice(nb[site])], [len(nb[site])]
    while len(at) < size:
        ways = [(i, e) for i, p in enumerate(at) for e in range(len(nb[p]))
                if (q := nb[p][(nb[p].index(came[i]) + e) % len(nb[p])]) in free and q not in at]
        if not ways:
            break
        i, e = rng.choice(ways)
        p = at[i]
        q = nb[p][(nb[p].index(came[i]) + e) % len(nb[p])]
        at.append(q), came.append(p), piece.append((i, e, len(nb[q])))
    return piece


def places(piece, nb, free, shell):
    """{sites covered: bonds made} for every place the piece fits and touches the shell."""
    out = {}
    for c in free:
        for spin in range(len(nb[c])):
            at = lay(piece, nb, c, spin, free)
            if at:
                bonds = sum(d in shell for x in at for d in nb[x])
                if bonds or not shell:
                    out[frozenset(at)] = bonds
    return out


def deal(nb, free, shell, loose, rng, bag):
    """A piece that fits somewhere, of 2 to 4 capsomers, or fewer when nothing larger is left to fit."""
    if not bag:
        bag.extend(rng.sample(BAG, len(BAG)))
    return cut(nb, free, shell, min(bag.pop(), len(free), max(1, loose)), rng)


def play(entry, player, seconds=None, seed=0):
    """A level. player: best (the most bonds), glance (the best of three places it looks at), anywhere.
    seconds: its time a docking, for the clock mode; None for calm. {closed, pieces, fell, time (with what
    the falls cost), swapped, fits (share still open, places) at each piece}."""
    P, nb = lattice(entry)
    rng, (_, rate, ends) = random.Random(seed), LEVELS[entry]
    free = set(P)
    if ends:
        _, V = np.linalg.eigh(np.cov(np.array(list(P.values())).T))
        free = {c for c in P if not ends[0] <= P[c] @ V[:, 2] <= ends[1]}
    total, shell = len(free), set(P) - free
    pieces, weak, n, fell, t, came, swapped, coming, bag, fits = [], {}, 0, 0, 0.0, START, 0, None, [], []
    while free and n < 400:
        loose = len(free)
        if seconds:
            dt = max(1.5, rng.gauss(seconds, 0.3 * seconds))
            t += dt
            built = total - len(free)
            came = min(total, max(came + rate * dt, built + FLOOR))
            loose = came - built
            if loose > CLUMP:
                return dict(closed=False, pieces=n, fell=fell, time=t + FELL * fell, swapped=swapped, fits=fits)
        piece = coming or deal(nb, free, shell, int(loose), rng, bag)
        F = places(piece, nb, free, shell)
        if not F:                                      # the one shown as next no longer fits: exchanged
            swapped += 1
            piece = deal(nb, free, shell, int(loose), rng, bag)
            F = places(piece, nb, free, shell)
        coming = deal(nb, free, shell, int(loose), rng, bag)
        fits.append((len(free) / total, len(F)))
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
        for q in list(pieces):                         # what holds too loosely trembles, then falls
            if len(pieces) < 3 or not free:
                break
            bonds = sum(d in shell and d not in q for x in q for d in nb[x])
            if bonds >= WEAK * len(q):
                weak.pop(q, None)
            elif weak.setdefault(q, 0) >= SAVE:
                pieces.remove(q), weak.pop(q)
                shell -= q
                free |= q
                fell += 1
            else:
                weak[q] += 1
    return dict(closed=not free, pieces=n, fell=fell, time=t + FELL * fell, swapped=swapped, fits=fits)


PAR = {"3DKT": 4, "1CWP": 12, "1QGT": 16, "3E8K": 27, "3J3Y": 26}     # the pieces `best` needs, the median of 200 deals


def medal(entry, r, clock):
    """gold, silver or bronze for a closed shell; None for a lost one."""
    if not r["closed"]:
        return None
    gold, silver = (6 * PAR[entry], 12 * PAR[entry]) if clock else (math.ceil(1.1 * PAR[entry]), math.ceil(1.4 * PAR[entry]))
    got = r["time"] if clock else r["pieces"]
    return "gold" if got <= gold else "silver" if got <= silver else "bronze"


if __name__ == "__main__":
    med = lambda v: float(np.median(v)) if len(v) else float("nan")
    N = 200
    for entry in sys.argv[1:] or LEVELS:
        print(f"{entry}  {LEVELS[entry][0]}, par {PAR[entry]}")
        for who, sec in (("best", None), ("glance", None), ("anywhere", None),
                         ("best", 5), ("glance", 7), ("glance", 11), ("anywhere", 4), ("glance", 4)):
            R = [play(entry, who, sec, seed=s) for s in range(N)]
            M = [medal(entry, r, sec) for r in R]
            share = " ".join(f"{m} {100 * M.count(m) / N:3.0f}%" for m in ("gold", "silver", "bronze"))
            if sec:
                W = [r["time"] for r in R if r["closed"]]
                print(f"  clock  {who:9s} {sec:3d} s  {med(W):4.0f} s when closed   {share}   lost {100 * M.count(None) / N:3.0f}%")
            else:
                P = [r["pieces"] for r in R]
                print(f"  calm   {who:9s}        {med(P):4.0f} pieces ({min(P)} to {max(P)}), {np.mean([r['fell'] for r in R]):4.1f} fell   {share}")
                if who == "best":
                    first = [k for r in R for o, k in r["fits"] if o > 0.75]
                    last = [k for r in R for o, k in r["fits"] if o < 0.25]
                    print(f"         places that fit, median: {med(first):.0f} in the first quarter, {med(last):.0f} in the last; "
                          f"next piece exchanged {100 * sum(r['swapped'] for r in R) / sum(P):.0f}%")
