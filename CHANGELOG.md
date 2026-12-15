# Changelog

Newest first.

## 0.1.0 — 2026-12-14

The first version: FoldPark's protein and nucleic-acid rides in VMD.

FoldPark for VMD is a port of FoldPark (https://contessotolab.org/foldpark/,
https://github.com/contessoto/Foldpark; MIT License, Copyright (c) 2026
Foldpark contributors) and of parts of three.js 0.187 (MIT); both licences
are carried as published (`LICENSE-FoldPark`, `LICENSE-three.js`).

- `foldpark build`: the website's track (control points, centripetal
  Catmull–Rom curve, helix loops, banking, the scenic return) for any
  protein or nucleic-acid chain of 8 or more residues, drawn over the
  structure in a molecule of its own, coloured by secondary structure,
  rainbow, hydrophobicity or B-factor / pLDDT; the website's central rail
  under it by default (`-spine 0`, the window's Central rail, leaves it out:
  the two rails read better from a distance).
- The ride: cockpit, chase and overview cameras on VMD's views, the
  website's physics, speed 0.2–3.5; everything it sets (views, projection,
  clipping) put back exactly on Overview, on Clear, on closing the window
  and on deleting the molecule.
- The guided tour (five stops, the website's texts), the contact map
  (8 Å between guide atoms), and the FoldPark window (Extensions →
  Visualization → FoldPark).
- Tests: tclsh 8.6 and 9.1 (t0, the maths against fixtures the website's
  code writes), Tk 8.6 and 9.1 (t2), and VMD 2.1a1 (t0, t1, t2 with a
  window). The t1 suites also
  pass in VMD 2.0.0a6 (Tcl 8.6.18): chain_vmd 47, command 13, player 40,
  scene 24.
- Made by VMDKit's `tools/scaffold.tcl` on 2026-12-14, on VMDKit 1.9.0
  (`vendor/vmdkit`).
