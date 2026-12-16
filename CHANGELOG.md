# Changelog

Newest first.

## 0.2.0 — not released

- Licensed MIT instead of BSD 3-Clause (the owner's decision for all the
  games).

## 0.1.0 — not released

- Made by VMDKit's `tools/scaffold.tcl` on 2026-12-15, on VMDKit 1.9.0
  (`vendor/vmdkit`).
- FoldPark for VMD's cars, chain reader, vectors and curves copied, renamed
  to `::racetrack::fp::`, by `tools/foldpark_copy.tcl` (`lib/fp/FROM.json`).
- The stage: a chain unfolded flat (layout C of the design), turns from the
  chain's bends, the helix weave, heights from burial, gaps as ramps and
  jumps (`lib/stage.tcl`).
- Flexibility from the B-factor, pLDDT or a trajectory's RMSF, mutations as
  gates in a lane by their hydrophobicity (`lib/features.tcl`).
- The car's physics: throttle, brake, rolling, the bend's grip, the slide,
  jumps, falls, gates, the finish (`lib/physics.tcl`); the keys held as
  X11 and Aqua repeat them (`lib/keys.tcl`).
- The road drawn in VMD (`lib/road.tcl`); the drive with the chase, cockpit
  and overview cameras, every view put back (`lib/drive.tcl`); the window
  (`lib/gui.tcl`); the commands `build pieces drive pause stop reset camera
  car runs status input clear gui version`.
- Numbers changed from the design, each for its reason:
  - ramps rise at 6°, not 10°: at 10° a car leaving at 10 m/s flew past an
    8 m jump's landing.
  - a helix weaves to one side, 0 to 6 m left of the base line (2a, a ≤ 3 m
    and ≤ λ²/592), not ±3 m: the weave then never takes the road back across
    itself, and its bends stay within the grip at speed.
  - lane dashes are black, not white: VMD's Structure colour for coil is
    white, and white dashes vanished on loops.
  - rolling resistance applies while braking too (the spec's rule; the
    plan's example had left it out): a car braking from 6 m/s for 0.1 s
    slows to 4.8 m/s.
  - the chase camera lags 0.15 s (a plain exponential), a value the design
    left to the builder.
- Flexible stretches are drawn in two molecules of their own, "RaceTrack
  flex" (at rest) and "RaceTrack sway" (the stretches from 40 m behind the
  car to 400 m ahead, redrawn each tick). Redrawing them inside the road's
  molecule cost a tick 25 ms on 1EMA and 0.4 s on 884 residues: VMD lists
  and deletes a molecule's objects one by one.
- Burial counted on a 10 Å grid, and the helix weave found with a pointer:
  laying out 1768 residues in VMD took 8 s, now 1 s.
- Mutations name MD force fields' and modified residues by their amino acid:
  HSD, HSE, HSP, HID, HIE, HIP (His), CYX, CYM (Cys), ASH (Asp), GLH (Glu),
  LYN (Lys), MSE (Met).
- Measured: a tick 1.2 ms on 1UBQ with two swaying stretches, 1.9 ms on 1EMA,
  2.3 ms on 884 residues (the budget is 6 ms); 1EMA built in 0.6 s, 884
  residues in 2.3 s.
- Played in VMD with a window (1UBQ, K48R I23K): with the window open, the
  window's keys let go of the throttle a script held; the window now sends
  only what its own keys change.
- Tests in three tiers, as in FoldPark (t0 tclsh and VMD, t1 VMD, t2 the
  window), with FoldPark's six test structures in `tests/data`.
