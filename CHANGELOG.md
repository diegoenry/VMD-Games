# Changelog

Newest first.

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
- Measured: a tick on 1UBQ with two swaying stretches 4.1 ms (the budget is
  6 ms; the swaying stretches are drawn from their edges kept at the build,
  which halved it from 8.6 ms); 1EMA built in 0.7 s.
- Played in VMD with a window (1UBQ, K48R I23K): with the window open, the
  window's keys let go of the throttle a script held; the window now sends
  only what its own keys change.
- Tests in three tiers, as in FoldPark (t0 tclsh and VMD, t1 VMD, t2 the
  window), with FoldPark's six test structures in `tests/data`.
