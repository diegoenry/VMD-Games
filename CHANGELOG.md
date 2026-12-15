# Changelog

Newest first.

## Unreleased

- **Smooth rails**: the rails and the central rail are VMD NewTubes
  through a molecule of stand-in residues of their own (`FoldPark rails
  …`), in place of a cylinder a segment, so they bend without joints.
  Secondary structure is now VMD's own Structure colours (α-helix purple,
  coil white), the value modes VMD's colour scale as before.
- **Scenery** (`foldpark scenery ?name?`, the window's Scenery menu): the
  website's nine settings around the ride, from its own seeded shapes,
  fitted to the park, with their skies and fog. Aurora Fjord, Twilight Reef
  and Nebula Observatory show the website's panoramas in a VMD that shows
  background pictures (the branch `feature/background-images`), their two
  colours elsewhere. Off, `foldpark clear` or the scenery's molecule
  deleted put back the colours, the background, the depth cueing and the
  material exactly. The ride's far clip reaches the scenery.
- **Cars** (`foldpark cart ?name?`, the window's Cart menu): the website's
  five cars, Comet, Pulse, Nova, Skylark and Orbit, built from its own
  shapes, with the second car behind the first, in place of the plugin's
  capsule; in the cockpit you sit in the lead car's seat. Each car is drawn
  once and moved by its molecule's view, so a tick draws nothing.
- **Cruise** (`foldpark cruise ?on|off?`, the window's Cruise box): the
  cart at its cruise speed all the way round, as the website's Cruise.
- **Pillars** (`foldpark pillars ?on|off?`, the window's Pillars box): the
  website's support columns, off at first.
- **Central rail** (`foldpark build -spine`, the window's Central rail
  box): the website's central rail and its struts under the track, on by
  default; `-spine 0` leaves it out (the two rails read better from a
  distance).
- **Keys** in the window: 1 2 3 the cameras, C the next one, H folds the
  window to its Ride part.
- `foldpark status` says `pillars`, `scenery` and `sky`.
- **Credits and licences**: FoldPark's MIT licence and three.js's carried
  as published; the README and every Tcl file name the code's origin.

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
  rainbow, hydrophobicity or B-factor / pLDDT.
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
