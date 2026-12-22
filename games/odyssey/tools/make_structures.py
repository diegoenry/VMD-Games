#!/usr/bin/env python3
"""Makes structures/2DN1.pdb and says how the two forms of hemoglobin differ.

    python3 make_structures.py <2DN1.pdb1 from the Protein Data Bank> <2HHB.pdb>

2DN1 (human hemoglobin with oxygen, 1.25 A, PMID 16765986) holds half a molecule; its
biological assembly (2DN1.pdb1) holds the whole one as two models. Written here: both
models as one molecule, chains A B and C D, protein, heme and oxygen only, the first of
two alternative places. No coordinate is changed.

Printed: with half A B of the oxygen form laid on that of 2HHB (without oxygen), the
movement that brings its other half where it is in 2HHB, as a turn about an axis, for
cell.tcl (SCREW). Needs numpy.
"""
import math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def ca(lines):
    out = {}
    for l in lines:
        if l.startswith('ATOM') and l[12:16] == ' CA ' and l[16] in ' A':
            out[l[21], int(l[22:26])] = [float(l[30 + 8 * i:38 + 8 * i]) for i in range(3)]
    return out


def fit(a, b):
    """R, t that lay a on b, and how far off they stay"""
    ma, mb = a.mean(0), b.mean(0)
    u, _, v = np.linalg.svd((a - ma).T @ (b - mb))
    d = np.diag([1, 1, np.sign(np.linalg.det(u @ v))])
    r = (u @ d @ v).T
    t = mb - r @ ma
    return r, t, math.sqrt((((a @ r.T + t) - b) ** 2).sum(1).mean())


def main(oxy, deoxy):
    out, model, n = [], 0, 0
    for l in open(oxy):
        if l.startswith(('HEADER', 'TITLE', 'EXPDTA', 'AUTHOR', 'JRNL')):
            out.append(l.rstrip())
        if l.startswith('MODEL'):
            model += 1
            if model == 1:
                out.append('REMARK   1 MADE BY MAKE_STRUCTURES.PY FROM THE BIOLOGICAL ASSEMBLY OF PDB 2DN1:')
                out.append('REMARK   1 MODEL 2 AS CHAINS C AND D; PROTEIN, HEME AND OXYGEN; FIRST ALTERNATES.')
        if l.startswith(('ATOM', 'HETATM')) and l[17:20] not in ('HOH', 'MBN') and l[16] in ' A':
            n += 1
            chain = l[21] if model == 1 else {'A': 'C', 'B': 'D'}[l[21]]
            out.append('%s%5d %s %s%s%s' % (l[:6], n, l[12:16], l[17:21], chain, l[22:].rstrip()))
    out = [l if not l.startswith(('ATOM', 'HETATM')) else l[:16] + ' ' + l[17:] for l in
           (x if not x.startswith(('ATOM', 'HETATM')) else x[:16] + ' ' + x[17:] for x in out)]
    path = os.path.join(HERE, 'structures', '2DN1.pdb')
    open(path, 'w').write('\n'.join(out) + '\nEND\n')
    print(path, n, 'atoms')
    o, d = ca(open(path)), ca(open(deoxy))
    halves = []
    for pair in ('AB', 'CD'):
        keys = sorted(k for k in o if k in d and k[0] in pair)
        halves.append(fit(np.array([o[k] for k in keys]), np.array([d[k] for k in keys])))
        print(pair, len(keys), 'CA, off by %.2f A' % halves[-1][2])
    (r1, t1, _), (r2, t2, _) = halves
    r, t = r1.T @ r2, r1.T @ (t2 - t1)
    angle = math.acos((np.trace(r) - 1) / 2)
    axis = np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]) / (2 * math.sin(angle))
    slide = float(t @ axis)
    flat = t - slide * axis
    point = 0.5 * (flat + np.cross(axis, flat) / math.tan(angle / 2))
    f = lambda v: ' '.join('%.4f' % x for x in v)
    print('SCREW {%s} {%s} %.3f %.3f   (axis, a point on it, degrees, A along it)' % (f(axis), f(point), math.degrees(angle), slide))
    print('its middle', f(np.array(list(o.values())).mean(0)))


main(*sys.argv[1:3])
