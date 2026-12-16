"""The circuit and the driving of the 2026-12-16 design, as prototyped.

A reference for the builder, not shipped code: it needs numpy, and the
plugin is Tcl. It lays a chain out as a closed circuit, with its hills, its
slippery stretches, its loops and jumps, and runs whole races round it with
scripted drivers, from the lights.

    python3 prototype.py ../../../../tests/data/1UBQ.pdb A

Metres and seconds. The design document says why; this says exactly what.
"""
import math, sys
import numpy as np

AA = set("ALA ARG ASN ASP CYS GLN GLU GLY HIS ILE LEU LYS MET PHE PRO SER THR TRP TYR VAL".split())
PICK = set("VAL LEU ILE MET PHE TRP".split())          # the residues that are pickups
G9 = 9.8
RMIN = 16.0                                            # m: no corner tighter
GRID, LINK = 110.0, 40.0                               # the start straight, the corner either side of it
LIMIT = math.radians(105)                              # the road's heading against the ring's
CLEAR = 14.0                                           # m between the centre lines of two stretches


# --- the chain -------------------------------------------------------------------------------------

def load(path, chain=None):
    """Residues {num, name, x, b, ss} from a PDB file's α carbons; ss from its HELIX and SHEET records.
    (Only the twenty amino acids: the plugin's chain reader also reads MSE and other modified residues.)"""
    res, ranges, seen = [], [], set()
    for l in open(path):
        r = l[:6]
        if r == "HELIX ":
            ranges.append(("H", l[19], int(l[21:25]), int(l[33:37])))
        elif r == "SHEET ":
            ranges.append(("E", l[21], int(l[22:26]), int(l[33:37])))
        elif r == "ATOM  " and l[12:16].strip() == "CA" and l[16] in " A" and l[17:20] in AA:
            chain = chain or l[21]
            if l[21] != chain or l[22:27] in seen:
                continue
            seen.add(l[22:27])
            res.append(dict(num=int(l[22:26]), name=l[17:20], ss="L", b=float(l[60:66] or 0),
                            x=np.array([float(l[30:38]), float(l[38:46]), float(l[46:54])])))
        elif r == "ENDMDL":
            break
    for t, c, a, b in ranges:
        for q in res:
            if c == chain and a <= q["num"] <= b:
                q["ss"] = t
    return res


def elements(res, min_h=4, min_e=3):
    """Runs [type, first, last]; a helix under 4 or a strand under 3 residues is loop."""
    ss = [r["ss"] for r in res]
    n, i = len(ss), 0
    while i < n:
        j = i
        while j + 1 < n and ss[j + 1] == ss[i]:
            j += 1
        if (ss[i] == "H" and j - i + 1 < min_h) or (ss[i] == "E" and j - i + 1 < min_e):
            ss[i:j + 1] = ["L"] * (j - i + 1)
        i = j + 1
    out, i = [], 0
    while i < n:
        j = i
        while j + 1 < n and ss[j + 1] == ss[i]:
            j += 1
        if out and ss[i] != "L" and out[-1][0] != "L":
            out.append(["L", i, i - 1])                # two elements side by side: a corner of no residues
        out.append([ss[i], i, j])
        i = j + 1
    return out


def axis(res, a, b):
    """The direction of residues a..b."""
    X = np.array([r["x"] for r in res[a:b + 1]])
    v = X[-3:].mean(0) - X[:3].mean(0) if len(X) >= 6 else X[-1] - X[0]
    n = np.linalg.norm(v)
    return v / n if n > 1e-6 else np.array([1.0, 0, 0])


def gaps(res):
    """{i: residues missing after i}: α carbons more than 4.2 Å apart."""
    out = {}
    for i in range(len(res) - 1):
        d = np.linalg.norm(res[i + 1]["x"] - res[i]["x"])
        if d > 4.2:
            jump = res[i + 1]["num"] - res[i]["num"] - 1
            out[i] = jump if jump > 0 else max(1, round(d / 3.8) - 1)
    return out


def axes(res):
    """The centre and the principal axes: ex the longest, ez (up) the shortest. An axis has no sign of its
    own: each points to the side where the chain reaches further from the centre."""
    X = np.array([r["x"] for r in res])
    c = X.mean(0)
    _, V = np.linalg.eigh(np.cov((X - c).T))
    ex, ez = (v if (p := (X - c) @ v).max() >= -p.min() else -v for v in (V[:, 2], V[:, 0]))
    return c, ex, np.cross(ez, ex), ez


# --- the segments ----------------------------------------------------------------------------------

def step_for(n):
    """m of road a residue."""
    return max(12.0 if n <= 160 else max(6.0, 12 * 160 / n), min(30.0, 420.0 / n))


def segments(res, step):
    """[type, length, wanted turn, first, last(, break)]: grid H E L G; corners (L) turn by the real
    angle between the elements either side, its sense as seen from above."""
    _, ex, _, ez = axes(res)
    gp, E = gaps(res), []
    for t, a, b in elements(res):
        s = a
        for i in range(a, b + 1):
            if i in gp:
                E.append([t, s, i])
                E.append(["G", i, i + 1, gp[i]])
                s = i + 1
        if s <= b or a > b:
            E.append([t, s if a <= b else a, b])
    segs, prev = [["grid", GRID / 2, 0.0, -1, -1], ["L", LINK, 0.0, -1, -1]], None
    for k, e in enumerate(E):
        t, a, b = e[:3]
        if t == "G":                                   # run-up, ramp, break, landing: straight
            brk = min(14.0, 6.0 + e[3])
            segs.append(["G", 40 + 10 + brk + 25, 0.0, a, b, brk])
            continue
        n = b - a + 1
        if t != "L":
            segs.append([t, step * n, 0.0, a, b])
            prev = axis(res, a, b)
            continue
        nxt = None
        for q in E[k + 1:]:
            if q[0] in "HE":
                nxt = axis(res, q[1], q[2])
            if q[0] != "G":
                break
        pieces = [(a, b)]
        if n >= 9:                                     # a long loop: a corner every 6 residues or so
            cuts = np.linspace(a, b + 1, max(2, round(n / 6)) + 1).astype(int)
            pieces = [(cuts[i], cuts[i + 1] - 1) for i in range(len(cuts) - 1)]
        here = prev if prev is not None else ex
        dirs = [axis(res, pa, pb) if pb > pa else here for pa, pb in pieces[:-1]]
        dirs.append(nxt if nxt is not None else axis(res, max(a, b - 4), b) if b > a else here)
        for (pa, pb), d in zip(pieces, dirs):
            turn = 0.0
            if prev is not None:
                ang = math.acos(max(-1.0, min(1.0, float(prev @ d))))
                turn = ang if float(np.cross(prev, d) @ ez) >= 0 else -ang
            prev = d
            segs.append(["L", max(step * (pb - pa + 1), 0.1), turn, pa, pb])
    return segs + [["L", LINK, 0.0, -1, -1], ["grid", GRID / 2, 0.0, -1, -1]]


# --- the senses of the corners ---------------------------------------------------------------------

def search(segs, width=8, h=14.0, y_in=-90.0, y_out=170.0):
    """Beam search, on the circuit unrolled into a strip, for each corner's sense: the true angles kept
    (a heading beyond LIMIT is cut), the road never near itself. Ranked lists of turns."""
    idx = [i for i, s in enumerate(segs) if s[0] == "L"]
    clear = CLEAR + 4.0 + 0.4 * h
    states = [(0.0, 0.0, 0.0, 0.0, np.zeros((1, 3)), {})]
    for j, i in enumerate(idx[1:-1], 1):
        straight = sum(s[1] for s in segs[i + 1:idx[j + 1]])
        new = []
        for cost, x, y, de, path, turns in states:
            opts = {}
            for sense in (1, -1):
                T, loss = de + sense * segs[i][2], 0.0
                if abs(T) > LIMIT:
                    loss, T = abs(T) - LIMIT, math.copysign(LIMIT, T)
                key = round(T, 3)
                opts[key] = min(opts.get(key, 9e9), loss + (0.12 if sense < 0 else 0.0))
            for T, loss in opts.items():
                dd = T - de
                l = max(segs[i][1], abs(dd) * RMIN * 1.34)
                k = max(2, int(l / h))
                f = np.arange(1, k + 1) / k
                px, py = x + np.cumsum(np.cos(de + dd * f)) * l / k, y + np.cumsum(np.sin(de + dd * f)) * l / k
                ss = f * l
                if straight > 1:
                    q = max(1, int(straight / h))
                    g = np.arange(1, q + 1) / q
                    px, py, ss = (np.r_[px, px[-1] + math.cos(T) * straight * g],
                                  np.r_[py, py[-1] + math.sin(T) * straight * g], np.r_[ss, l + straight * g])
                ss = ss + path[-1, 2]
                d = np.hypot(path[:, None, 0] - px, path[:, None, 1] - py)
                near = ((d < clear) & (ss - path[:, None, 2] > 50)).any(0).sum()
                over = (np.maximum(0, py - y_out) + np.maximum(0, y_in - py)).max()
                new.append((cost + 2.0 * loss + 1.5 * near + 0.02 * over, px[-1], py[-1], T,
                            np.r_[path, np.c_[px, py, ss]], {**turns, i: dd}))
        new.sort(key=lambda z: z[0] + 0.004 * abs(z[2]))
        states = new[:width]
    states.sort(key=lambda z: z[0] + 0.01 * abs(z[2]) + 0.3 * abs(z[3]))
    return [s[5] for s in states]


# --- closing the ring ------------------------------------------------------------------------------

def lay(segs, a, b, eps):
    """The road at every metre: {P, K, kind, B}. The ring's 360° go to the corners in proportion to
    their length (and eps of it to the straights), shifted by a and b to close it."""
    W = [s[1] * (1 if s[0] == "L" else 0 if s[0] in ("grid", "G") else eps) for s in segs]
    total = sum(W)
    ring = lambda f: 2 * math.pi * f + a * (math.cos(2 * math.pi * f) - 1) + b * math.sin(2 * math.pi * f)
    acc, K, kind, B = 0.0, [], [], []
    for s, w in zip(segs, W):
        turn = 0.0
        if w > 0:
            turn = s[2] + ring((acc + w) / total) - ring(acc / total)
            acc += w
        l = max(s[1], abs(turn) * RMIN * 1.34)
        n = max(2, round(l))
        q = (np.arange(n) + 0.5) / n                   # the curvature rises and falls over a quarter each
        B.append(len(K))
        K += list(turn / l * np.where(q < 0.25, q / 0.25, np.where(q > 0.75, (1 - q) / 0.25, 1.0)) / 0.75)
        kind += [s[0]] * n
    K = np.array(K)
    th = np.cumsum(K) - K / 2
    return dict(P=np.c_[np.cumsum(np.cos(th)), np.cumsum(np.sin(th))], K=K, kind=kind, B=B)


def close(segs, eps):
    """The ring closed by Newton's method on a and b, or None."""
    a = b = 0.0
    for _ in range(40):
        g = lay(segs, a, b, eps)["P"][-1]
        if np.hypot(*g) < 0.5:
            break
        e = 1e-3
        J = np.array([(lay(segs, a + e, b, eps)["P"][-1] - g) / e, (lay(segs, a, b + e, eps)["P"][-1] - g) / e]).T
        try:
            d = np.linalg.solve(J, -g)
        except np.linalg.LinAlgError:
            return None
        d *= min(1, 0.5 / max(1e-9, np.hypot(*d)))
        a, b = a + d[0], b + d[1]
        if abs(a) > 6 or abs(b) > 6:
            return None
    c = lay(segs, a, b, eps)
    n = len(c["P"])
    if np.hypot(*c["P"][-1]) > 1:
        return None
    c["P"] = c["P"] - np.outer(np.arange(1, n + 1) / n, c["P"][-1])
    return c


def drawn(c, segs):
    """The centre line as drawn: a loop's road goes round 8 m to the side, so it leaves the straight by 4 m
    before the loop and comes back after it. (The car's physics does not feel this drift.)"""
    P, n, off = c["P"], len(c["P"]), np.zeros(len(c["P"]))
    for what, at, _, a, b in obstacles(dict(c, segs=segs)):
        if what == "loop":
            q = np.arange(a, b)
            smooth = lambda x: (lambda y: y * y * (3 - 2 * y))(np.clip(x, 0, 1))
            off[a:b] = np.where(q < at, -4 * smooth((q - a) / max(1, at - a - 5)), 4 * (1 - smooth((q - at - 5) / max(1, b - at - 5))))
    T = np.roll(P, -1, 0) - np.roll(P, 1, 0)
    T = T / np.maximum(1e-9, np.linalg.norm(T, axis=1))[:, None]
    return P + np.c_[-T[:, 1], T[:, 0]] * off[:, None]


def too_close(c, segs):
    """The corners between two stretches that come within CLEAR, loops and all."""
    Q, n = drawn(c, segs)[::4], len(c["P"])
    i = np.arange(len(Q))
    along = np.abs(i[:, None] - i) * 4
    along = np.minimum(along, n - along)
    d = np.hypot(Q[:, None, 0] - Q[:, 0], Q[:, None, 1] - Q[:, 1])
    B, hit = np.array(c["B"]), set()
    for p, q in zip(*np.nonzero(np.triu((d < CLEAR) & (along >= 45)))):
        sa, sb = np.searchsorted(B, [p * 4, q * 4], "right") - 1
        hit.update(range(sa, sb + 1) if (q - p) * 4 <= n / 2 else [*range(sb, len(segs)), *range(0, sa + 1)])
    return hit


def circuit(res):
    """The circuit that keeps most of the chain's turning: {P, K, kind, B, segs, keep, axes}."""
    base = segments(res, step_for(len(res)))
    idx = [i for i, s in enumerate(base) if s[0] == "L"]
    true, best = sum(abs(base[i][2]) for i in idx[1:-1]), None
    for turns in search(base):
        lim = {i: LIMIT for i in idx}
        for _ in range(60):
            segs, want, de = [list(s) for s in base], 0.0, 0.0
            for i in idx[1:-1]:
                want += turns[i]
                T = max(-lim[i], min(lim[i], want))
                segs[i][2], de = T - de, T
            segs[idx[-1]][2] = -de
            c = next((c for c in (close(segs, e) for e in (0.0, 0.15, 1.0)) if c), None)
            hit = too_close(c, segs) & set(idx) if c else set(idx)
            if c and not hit:
                c.update(segs=segs, axes=axes(res),
                         keep=sum(abs(segs[i][2]) for i in idx[1:-1]) / max(true, 1e-9))
                if best is None or c["keep"] > best["keep"]:
                    best = c
                break
            for i in hit or idx:
                lim[i] *= 0.8
        if best and best["keep"] > 0.85:
            break
    return best


# --- what stands on it -----------------------------------------------------------------------------

def obstacles(c):
    """[(loop, s, radius, its straight's ends) (jump, s of the lip, break, ends)]."""
    out, B = [], c["B"] + [len(c["P"])]
    for j, s in enumerate(c["segs"]):
        n = s[4] - s[3] + 1
        if s[0] == "H" and n >= 8 and B[j + 1] - B[j] >= 80:
            out.append(("loop", (B[j] + B[j + 1]) / 2, max(6.0, min(12.0, 6.0 + 0.4 * (n - 8))), B[j], B[j + 1]))
        elif s[0] == "G":
            out.append(("jump", B[j] + 50.0, s[5], B[j], B[j + 1]))
    return out


def pickups(res, c):
    """[(s, d)]: the big hydrophobic residues, on the side their side chain points."""
    _, _, _, ez = c["axes"]
    X, n, out, B = np.array([r["x"] for r in res]), len(res), [], c["B"] + [len(c["P"])]
    for j, s in enumerate(c["segs"]):
        if s[0] not in "HEL" or s[3] < 0 or s[4] < s[3]:
            continue
        ref = None
        for i in range(max(1, s[3]), min(n - 2, s[4]) + 1):
            v = 2 * X[i] - X[i - 1] - X[i + 1]         # away from its neighbours: where the side chain is
            v = v / max(1e-9, np.linalg.norm(v))
            if s[0] == "E":
                ref = v if ref is None else ref        # a strand's alternate, by construction
                side = float(v @ ref)
            else:
                left = np.cross(ez, X[min(n - 1, i + 3)] - X[max(0, i - 3)])
                side = float(v @ left) / max(1e-9, np.linalg.norm(left))
            if res[i]["name"] in PICK:
                out.append((B[j] + (B[j + 1] - B[j]) * (i - s[3] + 0.5) / (s[4] - s[3] + 1),
                            2.0 if side > 0.35 else -2.0 if side < -0.35 else 0.0))
    return out


# --- the road under the car ------------------------------------------------------------------------

def rank(v, p):
    v = sorted(v)
    return v[max(0, math.ceil(p * len(v)) - 1)]


def averaged(v):
    return np.array([np.mean(v[max(0, i - 1):i + 2]) for i in range(len(v))])


def road(res, c):
    """Per metre: the slope and the grip left. Hills from burial, level on the start straight and near
    loops, up and down the ramps of a jump; grip from the B-factors."""
    n, B = len(c["K"]), c["B"] + [len(c["K"])]
    X = np.array([r["x"] for r in res])
    buried = (np.linalg.norm(X[:, None] - X, axis=2) <= 10).sum(1) - 1
    lo, hi = rank(buried, 0.1), rank(buried, 0.9)
    up = averaged(np.clip(2.5 - 5 * (buried - lo) / max(1, hi - lo), -2.5, 2.5)) if hi > lo else np.zeros(len(res))
    b = np.array([r["b"] for r in res])
    med, top = rank(b, 0.5), rank(b, 0.9)
    soft = averaged(np.clip((b - med) / (top - med), 0, 1)) if top > med else np.zeros(len(res))
    at, hs, gs = [0.0], [0.0], [0.0]
    for j, s in enumerate(c["segs"]):
        if s[0] in "HEL" and s[3] >= 0:
            for i in range(s[3], s[4] + 1):
                at.append(B[j] + (B[j + 1] - B[j]) * (i - s[3] + 0.5) / (s[4] - s[3] + 1))
                hs.append(up[i]), gs.append(soft[i])
    m = np.arange(n)
    h, g = np.interp(m, at + [n], hs + [0.0]), np.interp(m, at + [n], gs + [0.0])
    level = np.array([k in ("grid", "G") for k in c["kind"]])
    for what, s, _, a, e in obstacles(c):
        if what == "loop":
            level[int(s) - 30:int(s) + 31] = True
    h[level], g[level] = 0.0, 0.0
    for k in range(3 * n):                             # no steeper than 12%, levels kept
        i = k % n
        if not level[i]:
            h[i] = np.clip(h[i], h[i - 1] - 0.12, h[i - 1] + 0.12)
    for k in range(3 * n, 0, -1):
        i = k % n
        if not level[i]:
            h[i] = np.clip(h[i], h[(i + 1) % n] - 0.12, h[(i + 1) % n] + 0.12)
    slope = (np.roll(h, -1) - np.roll(h, 1)) / 2
    rise = 10 * math.tan(RAMP)
    for what, s, size, a, e in obstacles(c):
        if what == "jump":                             # up the ramp, level with the landing, down again
            slope[int(s) - 10:int(s)] = math.tan(RAMP)
            land = int(s + size)
            slope[land + 5:e] = -rise / max(1, e - land - 5)
    return slope, 1 - GRIP_LOSS * g


# --- the car and its drivers -----------------------------------------------------------------------

RAMP, GRIP_LOSS = math.radians(8), 0.4
CAR = dict(THROTTLE=9.0, BRAKE=20.0, TOP=40.0, ROLL=1.5, GRIP=17.0, ASSIST=0.45, DAMP=2.2, STEER=0.12,
           ROAD=3.6, WALL=6.5, WALL_KEEP=0.15, GRASS_GRIP=0.6, GRASS_V=7.0, GRASS_DRAG=26.0, RAIL=3.0,
           BOOST=14.0, BOOST_TOP=60.0, BOOST_DRAIN=0.35, PICKUP=0.2, REACH=1.2, FALL=2.5, BACK=60.0, BACK_V=18.0)
SKILL = dict(careful=0.9, expert=1.0, boost=1.0)


def laps_for(n):
    return max(1, min(3, round(3500 / n)))


def race(c, who, res, laps=None, p=CAR, seconds=1500, start=None, trace=None):
    """A race from the lights by a scripted driver 0.2 s slow to react: hands-off, flat-out, careful,
    expert or boost (the expert who also steers for pickups). {t, laps, off, wall, fall}. The clock counts
    whole ticks; a list given as trace gets [t, s, d, v] at each second, or the first tick after it."""
    K, n, dt = c["K"], len(c["K"]), 1 / 60
    laps = laps or laps_for(n)
    slope, grip_at = road(res, c)
    stands, pk = obstacles(c), pickups(res, c) if who == "boost" else []
    smooth = np.convolve(np.r_[K[-40:], K, K[:40]], np.ones(21) / 21, "same")[40:-40]
    skill, limit, line = SKILL.get(who, 0), np.full(n, 99.0), np.zeros(n)
    if skill:
        kk = np.maximum(np.abs(smooth), 1e-9)
        if skill == 1:                                 # the inside line is wider and shorter
            kk = kk / (1 + 2.2 * kk)
            ahead = np.roll(smooth, -8)
            line = np.where(np.abs(ahead) > 0.003, 2.2 * np.sign(ahead) * np.minimum(1, np.abs(ahead) / 0.02), 0)
        limit = np.minimum(99, skill * np.sqrt(p["GRIP"] * grip_at / kk))
        for i in [*range(n - 1, -1, -1)] * 2:          # braking starts in time
            limit[i] = min(limit[i], math.sqrt(limit[(i + 1) % n] ** 2 + 1.5 * p["BRAKE"]))
    s, d, w, v, steer, t, charge, boosting = -10.0, 0.0, 0.0, 0.0, 0.0, 0, 0.0, False     # t in ticks
    second = 0
    queue, marks, off, wall, fall, was, loop = [], [], 0, 0, 0, False, None
    if start is not None:                              # as after a fall at `start` (for the tests)
        s, v = start - p["BACK"] + n, p["BACK_V"]
        marks = [0.0]
    while len(marks) < laps and t < 60 * seconds:
        if trace is not None and t >= 60 * second and not loop:
            trace.append([t / 60, s, d, v])
            second = t // 60 + 1
        i = int(s) % n
        k, gas, brake, turn, want = K[i], 1, 0, 0, 0
        if skill and not loop:
            top = limit[int(s + 0.2 * v) % n]
            gas, brake = int(v <= top), int(v > top + 0.7)
        if who != "hands-off":
            aim, straight = line[i], abs(smooth[i]) < 0.008
            if pk and straight:
                aim = next((pd for ps, pd in pk if 4 < (ps - s) % n < 0.9 * v), aim)
            if who == "boost" and straight and charge > 0:
                want = int((charge > 0.25 and limit[int(s + 60) % n] > 36) or (boosting and limit[int(s + 25) % n] > v))
            asks = 0.0 if loop else v * v * k
            u = asks - np.clip(asks, -p["ASSIST"] * p["GRIP"], p["ASSIST"] * p["GRIP"]) + 6 * (aim - d - 0.28 * w)
            turn = 1 if u > 3 else -1 if u < -3 else 0
        queue.append((gas, brake, turn))
        gas, brake, turn = queue.pop(0) if len(queue) > 12 else (1, 0, 0)
        boosting = bool(want)
        charge = max(0.0, charge - boosting * p["BOOST_DRAIN"] * dt)
        t += 1

        # the car: along the road, then across it
        steer += (turn - steer) * min(1, dt / p["STEER"])
        grass = abs(d) > p["ROAD"] and not loop
        pull = boosting * p["BOOST"] + (0 if loop else p["THROTTLE"])      # in a loop only the boost pulls
        acc = pull * gas * (1 - (v / p["BOOST_TOP" if boosting else "TOP"]) ** 2)
        acc -= p["BRAKE"] * brake + p["ROLL"] + (p["GRASS_DRAG"] if grass and v > p["GRASS_V"] else 0)
        acc -= G9 * (math.sin(loop[0]) if loop else slope[i])
        v = max(0.0, v + acc * dt)
        grip = p["GRIP"] * (1 if loop else grip_at[i]) * (p["GRASS_GRIP"] if grass else 1)
        asks = 0.0 if loop else v * v * k
        helped = np.clip(asks, -p["ASSIST"] * grip, p["ASSIST"] * grip)
        given = np.clip(helped + steer * grip * min(1, v / 8), -grip, grip)
        w = (w + (given - asks) * dt) * math.exp(-p["DAMP"] * dt)
        d += w * dt
        off, was = off + (grass and not was), grass
        fell = None
        if loop:                                       # round the loop: it must keep pressing on the road
            loop[0] += v * dt / loop[2]
            if abs(d) > p["RAIL"]:
                d, w = math.copysign(p["RAIL"], d), 0.0
            if v * v / loop[2] + G9 * math.cos(loop[0]) < 0 or v < 0.5:
                fell = loop[1]
            elif loop[0] >= 2 * math.pi:
                s, loop = loop[1] + 1e-6, None
        else:
            s0, s = s, s + v * dt / max(0.5, 1 - k * d)
            if abs(d) > p["WALL"]:
                d, w, v, wall = math.copysign(p["WALL"], d), -0.3 * w, p["WALL_KEEP"] * v, wall + 1
            a = s0 % n
            for ps, pd in pk:
                if a <= ps < a + s - s0 and abs(d - pd) <= p["REACH"]:
                    charge = min(1.0, charge + p["PICKUP"])
            for what, at, size, _, _ in stands if s0 >= 0 else ():
                if a < at <= a + s - s0:
                    here = s0 + at - a
                    if what == "loop":
                        loop = [0.0, here, size]
                    else:                              # in the air: no throttle, no brake, no steering
                        air = 2 * v * math.sin(RAMP) / G9
                        reach = v * math.cos(RAMP) * air
                        t += round(air / dt)
                        if reach < size:
                            fell = here
                        else:
                            s, d = here + reach, d + w * air
        if fell is not None:
            fall, t, s, v, d, w, loop, queue = fall + 1, t + round(p["FALL"] / dt), fell - p["BACK"], p["BACK_V"], 0.0, 0.0, None, []
        if s >= (len(marks) + 1) * n:
            marks.append(t / 60)
    done = len(marks) == laps
    return dict(t=marks[-1] if done else float("inf"), laps=marks, off=off, wall=wall, fall=fall)


if __name__ == "__main__":
    R = load(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
    C = circuit(R)
    what = obstacles(C)
    print(f"{len(R)} residues, {len(C['P'])} m, {laps_for(len(C['P']))} laps, {100 * C['keep']:.0f}% of the turning kept, "
          f"tightest corner {1 / np.abs(C['K']).max():.1f} m, {sum(o[0] == 'loop' for o in what)} loops, "
          f"{sum(o[0] == 'jump' for o in what)} jumps, {len(pickups(R, C))} pickups")
    best = race(C, "expert", R)["t"]
    for who in ("boost", "expert", "careful", "flat-out", "hands-off"):
        r = race(C, who, R)
        print(f"  {who:9s} {r['t']:6.1f} s  {100 * (r['t'] / best - 1):+5.1f}%   off {r['off']:2d}  walls {r['wall']:2d}  falls {r['fall']}")
