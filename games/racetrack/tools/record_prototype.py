"""Records the design's prototype for the tests: python3 tools/record_prototype.py

Writes tests/fixtures/<id>.json: a chain's circuit and five races round it, as
docs/superpowers/specs/2026-12-16-circuit/prototype.py makes them. Run it again
whenever the prototype changes (tests/t0/fixtures.tcl says when it must be).
Needs numpy; nothing at run time or in the tests does.
"""
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
HOME = os.path.join(ROOT, "docs/superpowers/specs/2026-12-16-circuit")
sys.dont_write_bytecode = True
sys.path.insert(0, HOME)
import prototype as P  # noqa: E402


def g9(v):
    return [float(f"{float(x):.9g}") for x in v]


for name, chain in (("1UBQ", "A"), ("1MBN", None), ("1EMA", "A")):
    R = P.load(os.path.join(os.path.dirname(os.path.dirname(ROOT)), f"tests/data/{name}.pdb"), chain)
    wanted = P.segments(R, P.step_for(len(R)))
    c = P.circuit(R)
    slope, grip = P.road(R, c)
    n = len(c["K"])
    laps, races = P.laps_for(n), {}
    for who in ("hands-off", "flat-out", "careful", "expert", "boost"):
        trace = []
        r = P.race(c, who, R, trace=trace)
        races[who] = dict(t=r["t"], marks=g9(r["laps"]), off=int(r["off"]), wall=r["wall"], fall=r["fall"],
                          trace=[g9(x) for x in trace])
    out = dict(structure=name, chain=chain or "",
               prototype_sha256=hashlib.sha256(open(os.path.join(HOME, "prototype.py"), "rb").read()).hexdigest(),
               residues=[r["ss"] for r in R],
               wanted=[[s[0], float(s[1]), float(s[2]), int(s[3]), int(s[4])] + [float(x) for x in s[5:]] for s in wanted],
               segs=[[s[0], float(s[1]), float(s[2]), int(s[3]), int(s[4])] + [float(x) for x in s[5:]] for s in c["segs"]],
               B=c["B"], n=n, P=[g9(p) for p in c["P"][::10]], K=g9(c["K"]), slope=g9(slope), grip=g9(grip),
               stands=[[o[0]] + g9(o[1:]) for o in P.obstacles(c)], pickups=[g9(q) for q in P.pickups(R, c)],
               keep=float(c["keep"]), laps=laps, races=races)
    path = os.path.join(ROOT, f"tests/fixtures/{name}.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(out, f, separators=(",", ":"), allow_nan=False)
    print(name, n, "m", os.path.getsize(path) // 1000, "kB", {w: round(r["t"], 2) for w, r in races.items()})
