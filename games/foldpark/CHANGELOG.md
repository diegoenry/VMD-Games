# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): what RaceTrack has too is in `shared/foldpark`, once: the kit's
  errors as FoldPark's, the molecule found by its name, the build as a job, the listeners,
  the timer's step (`foldpark::kit`), a car as graphics items (`foldpark::carts::items`). The plain
  arithmetic of vectors is `shared/vec.tcl`'s, under the same names in `foldpark::vec`.
  Nothing rides otherwise.
- **Faster** (2026-12-27), with the same tracks, rails, cars and views to the last digit.
  A tick of the ride takes 0.2 ms of Tcl, not 1.0 (VMD 2.1, 1UBQ): the track is sampled
  twice, not five or six times (the physics, the camera, the lead car, the status and the
  windows share the sample at the cart's place); the scene finds its own molecules
  without asking the kit, and sets and reads views with VMD's own `molinfo`; the views
  the paused watch compares are kept when the ride pauses, not at every tick; the timer
  no longer makes a status it does not read. In VMD a track is built in half the time
  (1UBQ 340 → 180 ms, the seat's frames 138 → 60 ms, the rails 65 → 21 ms, the pillars'
  places 10 → 3 ms): VMD makes `lassign` a script procedure, and the vectors, the
  curves, the cars, the chain, the track, the ride and the loops of the scenery and of a
  chromosome no longer use it.
- **Fixed**: at the last stop of a tour the two buttons that end it no longer have the same
  name: **Finish and ride on ▶** rides on, **Finish tour** leaves the ride as it is.
  The README describes every button of the window, and what Space and Esc do.
- **Fixed** (chromosomes): beads whose compartment name has a `$`, a
  backslash or quotes are drawn; a bead number VMD cannot keep (beyond
  2,147,483,647) is refused with its line; a molecule half made when VMD
  fails while opening a file is deleted; a model whose compartment changes
  nearly every bead has about 4,600 points a rail, not 12,000. Large
  models' beads have six sides (about 28 frames a second at 5,000 beads).
- **Chromosome rides**: `foldpark open file.ndb`, or the window's **Open
  chromosome…**, opens a model in the Nucleome Data Bank's text format as
  a molecule of beads; `foldpark pieces` and `build` take it, and any
  molecule whose atoms all have the residue name `CHR` (as a CNDB reader
  plugin makes them), at the frame shown. The track, the seat, the
  contacts (within twice the median bead step) and the tour's stops are
  the website's, checked against its own code on synthetic models. New
  colour mode `compartment`; `-color` is `auto` at first (the structure, or
  the compartments) and `-smoothing` is 0.62, or 0.9 on a chromosome, when
  not given. `foldpark pieces` says `isChromosome` of each piece.
- **Licence**: MIT instead of BSD 3-Clause, as the FoldPark it is a port of.
- **In the VMD games' repository**: put that folder on `auto_path`; this one alone no longer
  loads. `vec`, `curve`, `carts` and `chain` are in `shared/foldpark`, with RaceTrack. Nothing else changes in the game.
- **Smooth rails**: the rails and the central rail are VMD NewTubes
  through a molecule of stand-in residues of their own (`FoldPark rails
  …`), in place of a cylinder a segment, so they bend without joints.
  Secondary structure is now VMD's own Structure colours (α-helix purple,
  coil white), the value modes VMD's colour scale as before. The stand-ins
  are copies of a residue of the structure, at most 0.7 Å apart along the
  track, so that the tubes keep to the rails on any length of chain and
  VMD's colour categories gain no entry.
- **Fixed**: the rails and the scenery stay on the track when the user
  fixes the structure (`mol fix`), turns the rest, then changes the colour
  or the scenery, or ends a ride (they were seen in the structure's view).
  Building another track whose rails had as many atoms as the last ones'
  no longer leaves those rails, out of place. The cars are seated again
  after a pause by a seek or at an open track's end, as after a pause.
- **Fixed**: a free amino acid bound as a ligand (HETATM GLU 901 in chain
  A, after the chain and away from its end) is no longer ridden as the
  chain's last residue; residues at the model's gaps still are. VMD's
  STRIDE reading every residue of a molecule of 2,000 residues or more as
  coil (it does above about 7,600) is taken for a failure: the website's
  geometric estimate is used. A STRIDE run that
  failed once is no longer read in place of the run after it. STRIDE is
  not run on α-carbon traces (it printed five errors).
- **Fixed**: the window opened again after it was closed mid-build has its
  ride buttons; it keeps its build settings; its Speed slider and Colour
  menu follow `foldpark speed` and `foldpark color` (its next Build no
  longer undid the colour). A build reports its progress before it reads
  the secondary structure.
- **Fixed**: refused in FoldPark's words (`{FOLDPARK …}`): a molecule with
  no coordinates, a name not loaded (`-mol` now finds names with spaces),
  `seek` and `speed` given NaN or Inf, `tour start` given a word for its
  stop or partner, a chain whose residues all stand at one point.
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
