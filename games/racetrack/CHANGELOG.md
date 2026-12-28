# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): what FoldPark has too is in `shared/foldpark`, once: the kit's
  errors as RaceTrack's, the molecule found by its name, the build as a job, the listeners,
  the timer's step (`foldpark::kit`), a car as graphics items (`foldpark::carts::items`). The keeper of
  the 3D window's keys and the keys' bind tag are `shared/hotkeys.tcl`'s. Nothing races
  otherwise.
- **Faster** (2026-12-27): a tick of a race and a build take less of VMD's time; what is drawn is
  the same, object for object. Measured in VMD 2.1 with `shared/foldpark` as it is now (its
  vectors lost their `lassign` the same day): a tick near soft road 2.6 → 1.5 ms on 1UBQ,
  3.8 → 2.3 ms on 1EMA, 4.2 → 2.6 ms on 884 residues; away from soft road, or with none,
  1.1 → 0.36 ms; 1EMA built in 1.37 → 0.85 s, 884 residues in 4.8 → 3.5 s.
  - VMD's `lassign` is a script procedure, 1 to 5 µs a call: it is out of what runs each tick
    and out of the loops of a build (490 calls a tick before, 3 now, the kit's own).
    `foreach {a b} $list break` where the list is never empty; `lindex` for a ghost's trace.
  - The soft road is drawn only when it would not be drawn as it is: not at all away from
    every soft stretch (it was deleted and drawn empty each tick), and once for each frame of a
    trajectory (8 a second), not for each tick.
  - The HUD's dots and tank are drawn when they move, not each tick.
  - RaceTrack's molecules are found in the kit's register once, not 12 times a tick
    (`racetrack::road::mol_of`); one deleted by hand is still found gone.
  - The views are set with VMD's own `molinfo`, once for each molecule: the cars' no longer
    twice, and the road's is not read back to seat them (it is the one just set; in overview,
    the user's, read once). The cars' places differ from before by less than 0.002 of a metre:
    before, they came from the road's view as VMD prints it, to six digits.
  - A build asks VMD for its Structure colours 3 times, not once a metre; a strip of road
    works its four corners out itself; the infield's widest circle is found by asking less of
    each spot (the same spot, to the last digit: `tests/t0/circuit.tcl`).
  - `tests/t1/ticks.tcl` counts what a tick asks of VMD and of the kit.
- **Fixed**: a key pressed again in the 3D window is held until the later time.
- **Docs**: Esc gives the view back and the road stays; Space and the Mutations box are the
  keys' exceptions; P with no race on starts one.
- **In the VMD games' repository**: put that folder on `auto_path`; this one alone no longer
  loads. The cars, the chain reader and their helpers are no longer renamed copies of FoldPark's
  but FoldPark's own, in `shared/foldpark`. Nothing else changes in the game.

## 0.2.0 — not released

A circuit racer instead of a one-way stage. The design and the measurements
behind it are in `docs/superpowers/specs/2026-12-16-racetrack-circuit-design.md`.

**Why.** In 0.1.0 skill did not pay: on myoglobin a driver who never braked
and crashed 13 times finished in 117 s, and one who took every bend cleanly in
135 s. The road went nowhere, and the protein was out of sight.

**The circuit** (`lib/circuit.tcl`)

- The chain closes on itself: helices and strands are straights, loops are
  corners with the chain's real angles, and only their side is chosen. 79 to
  99% of the turning is kept on the proteins measured.
- Real loops on helices of 8 residues or more, driven under gravity. The
  engine does not pull in them: if it did, any loop could be gone round at
  39 km/h.
- Jumps at gaps, a 6 m break and 1 m a missing residue (it was 8 m and 2.5 m),
  with ramps of 8° (6°): the landing is level with the ramp's lip now.
- The helix weave and the lane gates are gone.

**Driving** (`lib/car.tcl`)

- A car with grip, grass and a fence instead of a slide and a crash. Running
  wide costs time by itself; nothing puts the car back on the road.
- Boost, filled by pickups on the big hydrophobic residues.
- Mutations add or remove pickups (they were gates worth seconds).
- Soft road grips up to 40% less (it was 60%).
- A fall costs 2.5 s and a rolling restart.

**The race** (`lib/driver.tcl`, `lib/race.tcl`)

- Laps, start lights, and one clock from the lights to the last line.
- Three rivals with the player's car and rules, worked out in the background
  after a build and shown as a ghost. Medals for beating each.
- Records kept between sessions, for each road.

**On the screen** (`lib/hud.tcl`, `lib/sky.tcl`)

- Lap, times, gap, speed, boost, messages and a finish card in the 3D window;
  a map of the circuit and one of the fold. A ball on the structure follows
  the car.
- A sky and a haze instead of black; the cameras go round the loops.
- The panels are half as wide and half as high as they first were (the owner, playing):
  they cover 5% of the screen, not 19.

**The keys** (`lib/keys.tcl`, `lib/hotkeys.tcl`)

- They work in the 3D window too during a race. Space boosts now; P pauses.

**The commands**

- New: `racetrack map`, `rival` and `records`, `racetrack build -laps`,
  `racetrack input boost`. `racetrack runs` is gone (`records` has the best).
- `racetrack status` has the lap, the gap, the medal and the result; the
  stage's fields are gone.
- A refused `racetrack build` (a typo in a mutation) leaves a race going;
  it ended it before.

**Found on the way, about VMD 2.1**

- Graphics after a line or a text are lit again, `materials off` or not: the
  HUD draws its panels first.
- `user add key` with a description writes it over the command, and a command
  on the space bar never runs. RaceTrack uses neither.
- Deleting a molecule's graphics one by one takes time with the square of their
  number: building 884 residues again took 20.6 s, and clearing them 17.4 s.
  All at once, 3.5 s and 0.01 s.
- A `display cuestart` not before the `cueend` there is, is ignored without a
  word. RaceTrack sets them in an order that works, and the user's back too.

**Measured** on a Mac with an M1 Max and other work to do, in VMD 2.1.0a3: a
tick of a whole race 1.8 ms on 1UBQ, 2.7 ms on 1EMA, 3.0 ms on 884 residues
(the budget is 6 ms); 1EMA built in 1.1 s, 884 residues in 3.5 s; 1EMA's three
rivals in 0.5 s. Built again and cleared: as above.

**Played** in VMD at its own pace, a script holding the keys: ubiquitin in
121.5 s, myoglobin in 164.0 s and GFP in 102.1 s, each a gold medal with the
boost. 3 of 21,160 ticks came later than 40 ms. Nobody has played this version
by hand yet. It showed three things, all put right:

- one side of the grass bank was black (wound the wrong way for VMD's lights);
- the times and the speed could not be read over the protein or the kerbs, so
  they have panels, as the maps do;
- deleting the structure in a race logged an error, and deleting the HUD's
  molecule ended the race.

**Licence**: MIT instead of BSD 3-Clause (the owner's decision for all the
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
