# RaceTrack: the Circuit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn RaceTrack from a one-way stage into a circuit racer: closed laps laid out from a protein chain, driving that rewards skill, loops, rivals and medals, and maps on screen.

**Architecture:**
- **Pure Tcl first** (Tasks 1–7): the circuit, the car, the drivers and the race are ported from the measured prototype and checked against recordings of it. The old game keeps working beside them.
- **The switch** (Tasks 8–9): the road is drawn from 3D frames, then `racetrack build` and the drive change over and the stage, its physics and its gates go.
- **The game in VMD** (Tasks 10–15): cameras and sky, rivals and records, the HUD, keys in both windows, the window, and the finish.

**Tech Stack:** Tcl 8.6/9, VMD 2.1.0a3, VMDKit 1.9.0 (`vendor/vmdkit`) and its testkit. Python 3 with numpy only to record the prototype; never at run time or in the test run.

**Spec:** `docs/superpowers/specs/2026-12-16-racetrack-circuit-design.md`, and its prototype `docs/superpowers/specs/2026-12-16-circuit/prototype.py` ("the prototype" below; a name like `prototype: search` is its function). Where the spec is silent, `2026-12-15-racetrack-design.md` holds.

## Global Constraints

- **Repository and branch.** `/Users/deb0054/work/vmd-plugin-projects/VMD-RaceTrack`, branch `circuit`. Never commit on `main`. Never push.
- **Commits** end with the attribution line the session gives (at writing: `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`).
- **Files.** Never run `rm` or `git rm`, and never `git clean`. Temporary files go in the session's scratchpad. A tracked file the plan removes is moved there with `mv` and the change staged with `git add -u -- <path>`; git's history keeps it.
- **VMDKit.** 1.9.0; `vendor/vmdkit` and `lib/fp` are never edited by hand. The lint finds nothing: `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` (no `?:` in expr; no procedure named like a Tcl or VMD command).
- **No `update`** anywhere in the plugin (T-TK4). Tests use `::plugintest::settle`.
- **Tests never touch the user's files**: `VMDKIT_HOME` stays inside `tests/out`.
- **The test VMD** is `/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd`. Never fall back to another. Below, `VMD=…` means that path. A suite alone: `VMD=… sh tests/run.sh <suite>`. Everything: `VMD=… sh tests/run.sh`.
- **Every task ends with everything green and the lint at `findings=0`.**
- **Units.** Metres, seconds, radians; drawn at `SCALE 1.65` m an Å. Lateral distance `d` and curvature are **+ to the left** (the old stage had `d` + to the right).
- **Errors** are `{RACETRACK USAGE|VALUE|STATE}`.
- **Constants** are the prototype's, named as there. A change to one goes in `CHANGELOG.md` with its reason and must keep the balance tests green.

## Review Focus

1. **A chain with almost no corners** (a single helix, 8 residues, all one loop): the ring must still close, with a drivable lap, not an error. Tests `circuit_odd_chains` in Task 3.
2. **The drive ending any way but `stop`** (window closed, Esc in the 3D window, the source deleted, an error in a tick, `racetrack clear`, building again): the hotkeys, sky, colour table, views and top molecule must all come back. Test `drive_put_back_<how>` in Tasks 10 and 13.
3. **Rivals still being computed** when the user rebuilds, clears, or starts another circuit: the old job stops, and its times never land on the new circuit. Test `rivals_stale` in Task 11.
4. **A records file that cannot be read or written** (damaged, read-only folder, two VMDs at once): the race goes on, the user is told once, and nothing of theirs is lost. Test `records_damaged`, `records_readonly` in Task 7.
5. **The 3D window resized, or the user's `display height` and `distance` not VMD's defaults**: the HUD stays in its corners and whole. Test `hud_corners` in Task 12.

---

## File structure

| File | Package | Responsibility |
|---|---|---|
| `lib/circuit.tcl` | `racetrack::circuit` | new, pure: a chain's circuit, its frames, what stands on it, its placement |
| `lib/car.tcl` | `racetrack::car` | new, pure: one step of the car. (The spec's "`physics.tcl` rewritten": a new file, so the old game runs until Task 9, which removes `physics.tcl`) |
| `lib/driver.tcl` | `racetrack::driver` | new, pure: scripted drivers and whole races |
| `lib/race.tcl` | `racetrack::race` | new: the race's phases, medals, the ghost, records |
| `lib/hud.tcl` | `racetrack::hud` | new: the HUD's molecules |
| `lib/sky.tcl` | `racetrack::sky` | new: the sky and haze, and putting them back (kept out of `drive.tcl`, which is long already) |
| `lib/hotkeys.tcl` | `racetrack::hotkeys` | new: the keys of VMD's 3D window, and putting them back |
| `lib/road.tcl` | `racetrack::road` | draws a circuit from its frames; car, ghost, marker, pickups |
| `lib/drive.tcl` | `racetrack::drive` | the tick, the cameras |
| `lib/features.tcl` | `racetrack::features` | flexibility and sway as now; mutations; no gates |
| `lib/keys.tcl`, `lib/source.tcl`, `lib/gui.tcl`, `racetrack.tcl` | | changed as below |
| `lib/stage.tcl`, `lib/physics.tcl` | | removed in Task 9 |
| `tools/record_prototype.py`, `tests/fixtures/*.json`, `tests/fixture.tcl` | | the prototype's recordings and their reader |

**The circuit**, a dict passed everywhere:

| Key | |
|---|---|
| `n` | metres of road in a lap (whole) |
| `segs` | `{type length turn first last ?break?}` each, as the prototype; types `grid H E L G` |
| `B` | the first metre of each segment |
| `P` `K` `kind` `res` | one entry a metre: `{x y}`, curvature, segment type, residue index or −1 |
| `keep` | share of the turning kept, 0 to 1 |
| `slope` `grip` | one entry a metre (`prototype: road`) |
| `stands` | `{what s size a b}` each: `loop` (size the radius) or `jump` (size the break), on the straight from a to b |
| `pickups` | `{s d residue}` each, by s |
| `axes` | `{centre ex ey ez}`, Å |
| `frames` | one a metre: `{pos forward up left}`, each `{x y z}`, m, in the circuit's own space (z up) |
| `rounds` | dict: a loop's index in `stands` → its 64 frames, from the foot round to the foot |

---

### Task 1: The prototype's recordings

**Files:**
- Create: `tools/record_prototype.py`, `tests/fixture.tcl`, `tests/fixtures/1UBQ.json`, `1MBN.json`, `1EMA.json`.
- Modify: `tools/README.md` (how and when to run it), `lint.allow` if the lint objects to a `.py` file.
- Test: `tests/t0/fixtures.tcl`.

**Interfaces:**
- Consumes: the prototype's `load circuit road obstacles pickups race laps_for`.
- Produces:
  - `python3 tools/record_prototype.py` writes the three files: `{structure, chain, prototype_sha256, residues [ss…], wanted [turn of each segment before the search], segs, B, n, P (every 10 m), K, slope, grip (every metre, 9 significant digits), stands, pickups, keep, laps, races {hands-off|flat-out|careful|expert|boost: {t, marks, off, wall, fall, trace}}}`. `trace` is `{s d v}` each second, `s` counted from the first line and not wrapped (the lights at −10).
  - `rtest::fixture id` → the dict; numbers are doubles.

The prototype's `race` gets an optional `trace=None` list it appends to; nothing else of it changes.

- [ ] **Step 1: Write the failing test** `tests/t0/fixtures.tcl`:
  - `fixture_current`: each file's `prototype_sha256` equals `vmdkit files sha256` of the prototype (a changed prototype must be recorded again);
  - `fixture_residues`: the number of residues equals `rtest::residues` for the same file and chain, and the `ss` agree letter for letter;
  - `fixture_whole`: `K`, `slope`, `grip` have `n` entries each; 5 races.
- [ ] **Step 2: Run** `sh tests/run.sh fixtures`. Expected: FAIL, "no such file" for `tests/fixture.tcl`.
- [ ] **Step 3: Implement** the tool and the reader (`vmdkit json parse`). Run `python3 tools/record_prototype.py`.
- [ ] **Step 4: Run** `sh tests/run.sh fixtures rules`. Expected: PASS in tcl86 and tcl9. Each file under 400 kB.
- [ ] **Step 5: Commit** "Recordings of the prototype for the tests".

### Task 2: The chain cut into segments

**Files:**
- Create: `lib/circuit.tcl`. Modify: `pkgIndex.tcl`.
- Test: `tests/t0/circuit.tcl`.

**Interfaces:**
- Consumes: residue dicts `{name num ins xyz ss b}`, `ss` one of `HELIX SHEET LOOP`; `::racetrack::fp::vec`.
- Produces, in `::racetrack::circuit`:
  - `axes residues` → `{centre ex ey ez}`, each axis pointing to the side where the chain reaches further (`prototype: axes`);
  - `elements residues` → `{type first last}…`, types `H E L`, with empty corners between neighbouring elements;
  - `gaps residues` → dict index → residues missing;
  - `step_for count` → m a residue;
  - `segments residues` → `segs` with the wanted turns;
  - `burial residues` (moved from `stage.tcl`, its grid unchanged; `stage.tcl` keeps its own copy until Task 9).

Adjacency is the list's order, never the residue numbers.

- [ ] **Step 1: Write the failing tests:**
  - `circuit_segments_<id>` for the three fixtures: same types, first and last; lengths within 1e-6; each wanted turn within 1e-6 of the fixture's;
  - `circuit_elements`: `HHH` alone is loop; `HHHHEEE` gives `{H 0 3} {L 4 3} {E 4 6}`; `EE` is loop;
  - `circuit_step`: 12 at 35, 76 and 160 residues; 8.688 at 221 (±0.001); 6 at 320 and 1768; 30 at 8;
  - `circuit_long_loop`: a loop of 14 between two strands becomes 2 corners, of 20 becomes 3;
  - `circuit_gap`: 1UBQ without residues 10–12 gives one `G` with a break of 9 m; without 10–40, 14 m;
  - `circuit_numbers`: the same chain with numbers running backward, and with insertion codes, gives the same segments;
  - `circuit_axes_sign`: the axes of a chain and of the same chain turned by any rotation give the same turns, within 1e-6.
- [ ] **Step 2: Run** `sh tests/run.sh circuit`. Expected: FAIL, can't find package `racetrack::circuit`.
- [ ] **Step 3: Implement** as `prototype: elements, axis, gaps, axes, step_for, segments`. Python's `round` goes to the even neighbour and `linspace(...).astype(int)` truncates: match both.
- [ ] **Step 4: Run.** Expected: PASS in tcl86, tcl9 and vmd.
- [ ] **Step 5: Commit** "Circuit: the chain cut into straights, corners and gaps".

### Task 3: The ring

**Files:**
- Modify: `lib/circuit.tcl`. Test: `tests/t0/circuit.tcl`.

**Interfaces:**
- Produces:
  - `search segs` → a list of at most 8 dicts segment index → turn, best first;
  - `lay segs a b eps ?ds 1.0?` → `{P K kind B}`;
  - `close_ring segs eps` → the same, closed, or `""`;
  - `drawn c` → the centre line with the loops' 8 m shift (`prototype: drawn`);
  - `too_close c` → the segment indices between stretches under 14 m;
  - `ring residues ?progress?` → a circuit dict with `n segs B P K kind res keep axes stands`;
  - `obstacles c` → `stands` (`prototype: obstacles`).

The search and the closing follow the prototype. For speed: Newton's method runs on a road laid every 4 m and is finished on one laid every metre; `too_close` uses a grid of 14 m cells; the search compares squared distances over flat lists.

- [ ] **Step 1: Write the failing tests:**
  - `ring_<id>` for the three fixtures: the same turns within 0.5°; `n` within 2 m; every tenth metre of `P` within 1.5 m; `keep` within 0.01; the same `stands`, each `s` within 2 m;
  - `ring_closed` on the six structures: the last point within 1.5 m of the first; headings continuous to 0.15 rad across the join; `keep` ≥ 0.70; no radius under 15.9 m;
  - `ring_apart` on the six: no two points of `drawn` more than 45 m apart along the road are within 14 m (checked point by point in the test, not with `too_close`);
  - `circuit_odd_chains`: 8 residues of helix; 8 of loop; 40 residues of one helix; 20 residues all loop; 1UBQ with every third residue missing; 1EMA's chain 8 times (1768 residues, as in `tests/t0/stage.tcl`). Each closes, with `n` ≥ 400 and radii ≥ 15.9 m;
  - `ring_same_twice`: two calls give the same dict;
  - `ring_time`: noted with `testkit note`; in VMD ≤ 2 s for 1EMA and ≤ 12 s for 1768 residues.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh circuit`. Expected: FAIL, invalid command name `::racetrack::circuit::ring`.
- [ ] **Step 3: Implement.** If an odd chain does not close by the prototype's own steps, the last resort is an oval: every turn 0 and `eps` 1. Record it in the prototype too, and run Task 1's tool again.
- [ ] **Step 4: Run.** Expected: PASS everywhere.
- [ ] **Step 5: Commit** "Circuit: the ring, closed, its corners' senses searched".

### Task 4: Hills, grip, pickups, frames, placement

**Files:**
- Modify: `lib/circuit.tcl`. Test: `tests/t0/circuit.tcl`.

**Interfaces:**
- Consumes: Task 3; flexibility `f` (0 to 1 a residue) as `::racetrack::features::flex` gives it.
- Produces:
  - `build residues f ?progress?` → the whole circuit dict of "The circuit" above;
  - `pickups c residues` (`prototype: pickups`);
  - `frame c s ?phi?` → `{pos forward up left}` at s (wrapped), or at angle `phi` round the loop whose foot is at s; linear between metres, the axes made unit and perpendicular again;
  - `on c s d ?phi?` → the point `d` m to the left of the road's centre, on its surface;
  - `ahead c s phi m` → `{s phi}` m further along the road, round any loop on the way;
  - `placement c residues` → `{origin ex ey ez}` in Å: the circuit's plane 6 Å below the lowest atom, the infield's widest free circle under the protein's centre;
  - `to_world placement p` and `direction placement v` → Å, and a unit vector in VMD's space.

Frames follow `drawn`, the hills and the ramps; `up` is perpendicular to the road's slope. In a loop, frame k of 64 is at angle 2πk/64, shifted sideways by 8·(3q² − 2q³) − 4 m, q = k/64.

- [ ] **Step 1: Write the failing tests:**
  - `road_<id>` for the three fixtures: `slope` and `grip` within 1e-3 at every metre (after taking the fixture's `f` from its B-factors, as `features::flex … bfactor`; set `features::GRIP_LOSS` aside: the circuit's own `GRIP_LOSS` is 0.4); the same `pickups`, `s` within 2 m;
  - `frames_unit`: on 1MBN, every frame's axes unit and perpendicular within 1e-6, left = up × forward;
  - `frames_whole`: neighbouring frames under 1.3 m apart all round the lap and round each loop, from the straight into the loop and out of it, but for a jump's break;
  - `frames_loop`: the top of a loop 2r ± 0.1 m above its foot, its `up` pointing down (z < −0.99);
  - `level`: height 0 ± 1e-6 on the start straight; from 30 m before a loop to 30 m after, level to 1e-6;
  - `ahead`: from 5 m before a loop of radius 8, 20 m on is at phi = 15/8 ± 0.02; from 5 m before its end, 20 m on is 15 ± 0.1 m past its foot;
  - `placement_under`: on the six structures, every atom at least 6 Å above the plane; the protein's centre inside the circuit; its distance to the road within 3 m of the best found by a 200 × 200 grid in the test;
  - `to_world`: distances scaled by 1/1.65 exactly; the three directions right-handed.
- [ ] **Step 2: Run.** Expected: FAIL on the first missing command.
- [ ] **Step 3: Implement.** The widest free circle: a 24 × 24 grid, then four rounds of refining round the best point.
- [ ] **Step 4: Run** `VMD=… sh tests/run.sh circuit`. Expected: PASS.
- [ ] **Step 5: Commit** "Circuit: hills, grip, pickups, and the road in three dimensions".

### Task 5: The car

**Files:**
- Create: `lib/car.tcl`. Modify: `pkgIndex.tcl`. Test: `tests/t0/car.tcl`.

**Interfaces:**
- Consumes: a circuit's `n K slope grip stands pickups`.
- Produces, in `::racetrack::car`, with the prototype's `CAR` constants as namespace variables:
  - `TICK` = 1/60 s;
  - `new ?laps 1?` → a car `{s -10.0 d 0 v 0 w 0 steer 0 charge 0 boosting 0 loop {} air {} down 0 taken {} lap 0 laps N marks {} clock 0 finished 0 events {}}`. `s` is not wrapped: lap k runs from k·n. `loop` is `{phi index foot}` while in one; `air` `{left v}` (seconds of flight to go); `down` the seconds of a fall to go;
  - `tick car input c` → the car one TICK later. `input` is `{throttle brake steer boost}`, steer +1 left;
  - `advance car input c dt` → whole ticks for `dt`, the rest kept in the car (`owed`), at most 6 at once, so that a slow machine races by the same rules;
  - `place car c` → `{s phi d z}` for drawing, z the height above the road while in the air;
  - events of the last call: `{fence} {grass} {pickup k} {boost} {loop} {fell loop|jump} {jump} {landed} {lap k t} {finish t}`.

The prototype's `race` adds a flight and a fall to the clock at once; the car spends them, so the player sees them: the same total to a tick. Pickups taken are in `taken` until the lap ends. After `finish` the throttle is dead and the car brakes at 6 m/s².

- [ ] **Step 1: Write the failing tests:**
  - `car_matches_<id>_<driver>` for flat-out and hands-off on the three fixtures, with the drivers' inputs made as the prototype makes them (Task 6 supplies `driver::input`; until then these two are written here as `steer` from the prototype's formula, throttle 1): the trace within 0.5 m and 0.1 m/s at every second, the time within 0.1 s, and the same falls and fence hits. These use the fixture's `K slope grip stands`, not Task 4's;
  - `car_throttle`: from rest on a level straight, v(2 s) as 120 ticks of `v += (9(1 − (v/40)²) − 1.5)/60` give it; never over 40, nor over 60 with boost;
  - `car_corner`: radius 20, 60 m: at 17 m/s with steering held the car stays on the road; at 26 m/s it reaches the fence;
  - `car_inside`: an arc of 100 m driven at d = +2 in a left bend of radius 25 takes 92% ± 0.5% of the time of d = 0;
  - `car_grass`, `car_fence`: at d = 4 the car comes down to 7 m/s and no lower; at the fence d = ±6.5 and v is 15% of before;
  - `car_loop_speed`: radius 6, 9 and 12: round at 1.03 times, and fallen at 0.97 times, the least speed found in the test by halving; that speed is 18.7 ± 0.5 m/s at 6 and 26.5 ± 0.6 at 12; with boost held and a full tank the radius-12 loop is gone round from 20 m/s;
  - `car_jump`: a 10 m break cleared at 20 m/s and not at 18; in the air the input changes nothing;
  - `car_fall`: 2.5 s on the clock, then 60 m back at 18 m/s;
  - `car_pickup`: taken within 1.2 m and not beyond; not twice in a lap; there again the next; `charge` never over 1;
  - `car_ticks`: `advance` by 0.25 s gives 6 ticks, and drops the rest; 60 calls of 1/60 equal 30 of 1/30 exactly;
  - `car_laps`: `marks` holds the time of each lap; `finish` once, after the last.
- [ ] **Step 2: Run** `sh tests/run.sh car`. Expected: FAIL, no package `racetrack::car`.
- [ ] **Step 3: Implement** as `prototype: race`, the part under "the car".
- [ ] **Step 4: Run.** Expected: PASS in tcl86, tcl9 and vmd.
- [ ] **Step 5: Commit** "The car: corners, grass, loops, jumps and boost".

### Task 6: The drivers, and the balance

**Files:**
- Create: `lib/driver.tcl`. Modify: `pkgIndex.tcl`. Test: `tests/t0/driver.tcl`, `tests/t0/balance.tcl`.

**Interfaces:**
- Consumes: Tasks 4 and 5.
- Produces, in `::racetrack::driver`:
  - `NAMES` = `{hands-off flat-out careful expert boost}`, `RIVALS` = `{flat-out careful expert}`;
  - `brief who c` → what the driver knows of the circuit (limits, line, pickups), made once;
  - `input who brief car c` → `{input car}`; the 0.2 s of reaction (a queue of 12) is kept in the car, under `queue`;
  - `laps_for n` → 3, 2 or 1 (`prototype: laps_for`);
  - `race c who laps ?progress?` → `{t marks off wall fall trace}`. `trace` is `{s phi d z}` ten times a second from the lights, with the finish as its last point; `t` is `inf` past 1500 s. `progress` is called every 60 ticks with the metres done and the metres in all.

- [ ] **Step 1: Write the failing tests:**
  - `driver_matches_<id>`: all five drivers on the fixtures' own circuits: the time within 0.2 s, the same falls and fence hits, the trace within 0.5 m at every second;
  - in `balance.tcl`, on the **plugin's** circuits for the six structures, each with `features::flex … bfactor`, races of `laps_for` laps. The spec's table, word for word:
    - `balance_careful_<id>`: careful ≥ 3% behind the expert;
    - `balance_flatout_<id>`: flat-out ≥ 5% behind the expert, and never ahead of careful;
    - `balance_handsoff_<id>`: ≥ 50% behind the expert, or never finishes;
    - `balance_boost_<id>`: from 1% slower to 16% faster than the expert;
    - `balance_falls_<id>`: the expert and the careful driver never fall;
    - `balance_restart_<id>`: from the restart of every loop and jump (60 m before it, 18 m/s), the expert passes it;
    - the whole table written with `testkit note`.
- [ ] **Step 2: Run** `sh tests/run.sh driver balance`. Expected: FAIL, no package `racetrack::driver`.
- [ ] **Step 3: Implement.** If a balance target fails on the plugin's circuits though `driver_matches` passes, change constants in the prototype, record again (Task 1), and note the change and its reason in `CHANGELOG.md`.
- [ ] **Step 4: Run** `VMD=… sh tests/run.sh driver balance`. Expected: PASS; the suite under 60 s in each interpreter.
- [ ] **Step 5: Commit** "Drivers, and tests that skill pays".

### Task 7: The race, medals, records

**Files:**
- Create: `lib/race.tcl`. Modify: `pkgIndex.tcl`. Test: `tests/t0/race.tcl`.

**Interfaces:**
- Consumes: `car::marks`, a driver's `trace`; `vmdkit files`, `vmdkit json`.
- Produces, in `::racetrack::race`:
  - `LIGHTS` = 3.0 s; `light t` → `3 2 1 go`, or `""` once 1 s past the start;
  - `at trace t` → `{s phi d z}` of a ghost t seconds after the lights, between its points, round a loop by `phi`; at the last point ever after;
  - `medal t times` → `gold silver bronze` or `none`; `times` is a dict rival → seconds; a rival not there yet or `inf` gives no medal above the one below it;
  - `target best times ?choice auto?` → the rival to race: the slowest not beaten; `best` after gold; `""` when none is known;
  - `fingerprint c laps` → 16 hex digits of the SHA-256 of: `VERSION 1`, laps, each segment's type, length to 1 m, turn to 1° and break, `stands` to 1 m, `pickups` (s to 1 m, d), grip to 0.05 every 10 m;
  - `read_record id` → `{best t trace {…} lap t medal m rivals {…} name chain mutations}`, or `{}`;
  - `keep_record id rec` → 1, or 0 with one `vmdkit log` warning;
  - `forget_record id`;
  - `improve rec run` → the record with `run` `{t lap trace}` taken in, and what was new: `{rec {best? lap? medal?}}`.

Records are files `[vmdkit files home]/RaceTrack/records/<id>.json`, written whole with `vmdkit files write_text … -by RaceTrack`. One that cannot be read is renamed `<id>.json.bad-<seconds>`, never deleted. Before writing, the file is read again and the better of the two bests kept (two VMDs).

- [ ] **Step 1: Write the failing tests:**
  - `race_light` at −3.0, −1.5, −0.2, 0.0, 0.9, 1.1 → `3 2 1 go go {}`;
  - `race_medal`: faster than all → gold; between → silver, bronze; slower → none; equal careful and flat-out beaten together → silver; the expert missing → at most silver;
  - `race_target`: no best → flat-out; best under flat-out → careful; under expert → `best`; `off` → `""`;
  - `race_ghost`: halfway between two points; through a loop, phi from 6.2 to the next point past the loop never runs backward;
  - `race_fingerprint`: the same twice; another with other laps, with one pickup gone, with another grip, with one turn 3° different; the same with the molecule renamed;
  - `records_round_trip`, `records_improve` (a slower race changes nothing but may better the lap), `records_merge` (a better best written meanwhile by another is kept);
  - `records_damaged`: a file of rubbish is set aside with its bytes as they were, the record is `{}`, no error;
  - `records_readonly`: the folder made read-only: `keep_record` gives 0, one warning, no error (skipped aloud when the tests run as root).
- [ ] **Step 2: Run** `sh tests/run.sh race`. Expected: FAIL, no package.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS in tcl86, tcl9 and vmd.
- [ ] **Step 5: Commit** "The race: lights, medals, the ghost's place, records".

### Task 8: The road drawn from frames

**Files:**
- Modify: `lib/road.tcl`. Test: `tests/t1/circuit_road.tcl`.

**Interfaces:**
- Consumes: Task 4's circuit; `road::Molecule`, `SameView`, `CarItems`, `seat` as they are.
- Produces, beside the old procedures, which Task 9 removes:
  - `draw c pl label src opts` → the road's molecule. `opts`: `color ss|flex`, `f`, `stretches`, `residues`. Parts (overlay keys): `asphalt bands kerbs line start ground loops jumps`, and the stretches in `racetrack/flex` and `racetrack/sway` as now;
  - `sway_road sway ?s?` (the old `redraw_flex` on frames), `near s` across the lap's join;
  - `pickups_shown c taken` → the pickups not taken, in a molecule `racetrack/pickups` of their own, a key `p<k>` each, only what changed redrawn;
  - `ghost name` → a see-through car (`racetrack/ghost`, material `Transparent`), `seat_at which frame size` for `car` and `ghost`;
  - `marker m residue` → the orange ball (radius 2.6 Å) on that residue's α carbon in the frame VMD shows, in `racetrack/marker`, redrawn when the residue or the frame changes;
  - `drive_only` → deletes car, ghost, marker and pickups molecules.

Asphalt 5 m wide in VMD's gray, an edge band of 0.8 m each side in the structure's or the flexibility's colour, kerbs 0.5 m in red and white every 3 m, a dashed white centre line, the chequered start line; posts and a rail 3 m either side round a loop, whose underside is drawn; the ramp's orange and black lip. Straights are drawn every 2 m, corners, loops and flexible stretches every metre. VMD's own colour names only: the colour table is not changed.

- [ ] **Step 1: Write the failing tests** (in VMD, `vmdkit sandbox check` round the drawing):
  - `road_parts`: the keys above on 1MBN; `loops` absent on 1EMA, `jumps` absent on 1MBN;
  - `road_where`: a triangle of `asphalt` at metre 100 lies within 0.01 Å of `circuit::on` at ±2.5 m; one at the top of a loop too;
  - `road_flex_only`: `sway_road` leaves the road's molecule untouched and moves the stretch near the car;
  - `road_join`: `near 5` finds a stretch 20 m before the line;
  - `road_pickups`: taking one redraws one; a new lap brings it back;
  - `road_marker`: the ball on the α carbon, in another frame of a trajectory too;
  - `road_drive_only`: afterwards only road, flex and sway are owned; top molecule and views as before;
  - `road_time`: noted; ≤ 2 s on 1EMA.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh circuit_road`. Expected: FAIL.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS, and the old `road` suite still green.
- [ ] **Step 5: Commit** "The road drawn in three dimensions, loops and all".

### Task 9: The switch

**Files:**
- Modify: `racetrack.tcl`, `lib/drive.tcl`, `lib/road.tcl`, `lib/features.tcl`, `lib/source.tcl`, `lib/gui.tcl`, `pkgIndex.tcl`, `docs/commands.md`.
- Remove (as the Global Constraints say): `lib/stage.tcl`, `lib/physics.tcl`, `tests/t0/stage.tcl`, `tests/t0/physics.tcl`, `tests/t1/road.tcl` (what still holds of it moves to `circuit_road.tcl`, which takes its name).
- Test: `tests/t0/features.tcl`, `tests/t0/racetrack.tcl`, `tests/t1/{source,drive,command,budget,together}.tcl`, `tests/t2/window.tcl`.

**Interfaces:**
- Produces:
  - `features::mutations text residues` → as now without `lane d index`'s lane and d; `features::mutate residues muts` → the residues with the new names. `gates`, `LANE*` gone; `GRIP_LOSS` gone (the circuit's);
  - `source::residues_of` → as now without `placement`;
  - `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-laps auto?` (`auto` or 1–9, else VALUE) → the road's molecule. `racetrack::circuit_built` → `{mol label circuit placement residues f stretches disp flex mutations color laps road id}`; `id` is the fingerprint;
  - drive states: `idle ready lights racing paused finished`. `racetrack drive` from `ready` or `finished` starts a race with the lights; from `paused` goes on. `stop` gives `ready`, the view back and `road::drive_only`. `reset` is a new race from the lights;
  - `drive::step dt` runs the lights, then `car::advance`; `drive::set_car s ?v?` stays for the tests;
  - `status` keys: `state lap laps s d v time lap_time best medal rival charge residue element camera car flex mutations length loops jumps`; `time` is negative during the lights;
  - `racetrack input` takes `boost` too. `racetrack runs` is gone. The command set is `build pieces drive pause stop reset camera car map rival records status input clear gui version`; `map`, `rival` and `records` are answered from Tasks 11 and 12, until then `{RACETRACK STATE}` "not yet".

This is one change because the stage's shape runs through all of these files; the old parts go in the same commit.

- [ ] **Step 1: Rewrite the tests named above** for the new behaviour. Beside the old ones that still hold (views put back, source deleted, rebuild while driving, window closed mid-drive):
  - `command_set`: exactly the commands above; `-layout` is a USAGE error;
  - `command_laps`: `-laps 0` and `-laps x` VALUE; `auto` gives 3 on 1UBQ;
  - `mutation_pickups`: 1UBQ `-mutations I23K` has one pickup fewer and another `id`; `K48L` one more;
  - `drive_lights`: for 3 s of steps `state` is `lights` and the car does not move with the throttle held; then `racing`;
  - `drive_laps`: `set_car` just before the line twice: `lap` 1, then 2; `finished` after the last; the throttle then does nothing;
  - `drive_stop_drive`: `drive` after `stop` starts a new race, at the lights;
  - `drive_only_molecules`: while driving the car and pickups are there, after `stop` only road, flex and sway.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh`. Expected: the rewritten tests FAIL, the pure ones of Tasks 1–7 pass.
- [ ] **Step 3: Implement**, the chase and cockpit cameras still in their old form but reading `circuit::frame`.
- [ ] **Step 4: Run** `VMD=… sh tests/run.sh` and the lint. Expected: ALL GREEN, findings=0; `grep -rn "stage::\|physics::\|gates" lib racetrack.tcl` finds nothing.
- [ ] **Step 5: Look.** Render chase snapshots on 1UBQ: the start, a corner, the foot and the top of the loop (`render snapshot`, scratchpad). The road is whole, the car sits on it.
- [ ] **Step 6: Commit** "RaceTrack on the circuit: build and drive change over, the stage goes".

### Task 10: Cameras that go round, the sky, the marker

**Files:**
- Create: `lib/sky.tcl`. Modify: `lib/drive.tcl`, `pkgIndex.tcl`. Test: `tests/t0/camera.tcl`, `tests/t1/drive.tcl`.

**Interfaces:**
- Produces:
  - `drive::pose mode c car ?was? ?dt?` → `{eye target up}` in m, pure: chase 7 m behind along the road, 2.8 m along the road's up, looking 6 m ahead along the road, all three followed with a lag of 0.15 s; cockpit 1.15 m up, 10 m ahead, no lag;
  - `sky::on`, `sky::put_back`, `sky::is_on`: gradient top `0.13 0.30 0.62`, horizon `0.80 0.90 0.97`, linear depth cue to the horizon's colour from 18 to 75, far clip 90. Before the first change it keeps, and afterwards puts back, `color Display` Background, BackgroundTop and BackgroundBot, the RGB of the two colour ids it uses, `backgroundgradient`, `depthcue cuemode cuestart cueend cuedensity`, and `backgroundmode` where VMD has one (as FoldPark's `lib/scenery.tcl` `Keep` and `putback`);
  - the marker follows the residue under the car; on the start straight it stays on the last one.

- [ ] **Step 1: Write the failing tests:**
  - `camera_round`: on 1MBN, driven at 30 m/s through a loop by 1/60 s: the eye never moves more than 1.5 m in a tick, `up` never turns more than 12°, the car stays within 25° of the view's axis;
  - `camera_level`: on a straight the pose is 7 m behind, 2.8 m up, within 0.1 m;
  - `sky_put_back`: with the user's own background, depth cue, gradient and an altered colour 30 set beforehand, everything is as it was after `stop`;
  - `drive_put_back_<how>` for `stop`, `clear`, `build`, `delete` (the source), `tick` (an error raised in a tick by a stubbed `car::advance`): views, projection, clips, sky, colour table (all 33 named ids), top molecule as before the drive, no background error;
  - `drive_overview`: in the overview camera neither the views nor the sky change; changing to chase sets both, and back;
  - `marker_follows`: at metre `B` of an element's first residue the ball is on it.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh camera drive`. Expected: FAIL.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Look** at snapshots through a whole loop (8 of them) and a corner. Nothing flips; the horizon shows.
- [ ] **Step 6: Commit** "Cameras that go round a loop, a sky, and where you are on the protein".

### Task 11: Rivals, the ghost, records kept

**Files:**
- Modify: `racetrack.tcl`, `lib/drive.tcl`, `docs/commands.md`. Test: `tests/t1/rivals.tcl`, `tests/t1/command.tcl`.

**Interfaces:**
- Consumes: `driver::race` with `vmdkit job tick`, `race::*`, `road::ghost`.
- Produces:
  - after a build, `vmdkit job start … -host RaceTrack/rivals` computes `RIVALS` one after the other, the slowest wanted first (flat-out, careful, expert), each kept in the circuit's record as it comes; a record that has all three for this `id` needs no job;
  - `racetrack rival ?auto|flat-out|careful|expert|best|off?`; `auto` uses `race::target`. A rival not computed yet: STATE, "still being worked out";
  - `racetrack records ?clear?` → `{best lap medal rivals}`; `clear` forgets best, lap, medal and trace, and keeps the rivals' times;
  - the ghost drives from the lights on the race's clock; a pause holds it; `status` gets `gap`, the seconds to the ghost (− ahead), found where the ghost passed the car's place;
  - at the finish `race::improve` and `keep_record`; listeners hear `finish` with `{t lap medal new}`.

- [ ] **Step 1: Write the failing tests:**
  - `rivals_come`: on 1UBQ the three times are there within 20 s of event loop, in order, and no event-loop turn takes longer than 80 ms (a 10 ms `after` chain measures the longest gap);
  - `rivals_kept`: building the same circuit again needs no job; another `-flex` does;
  - `rivals_stale`: building 1MBN 50 ms after 1UBQ: 1UBQ's job ends and no time of its lands in 1MBN's record; the same with `clear`;
  - `ghost_there`: 10 s into a race against the expert the ghost is at its trace's 10 s within 0.5 m; during a pause it stands;
  - `ghost_gap`: the car put 30 m behind the ghost at equal speed gives a gap of 30/v ± 0.2 s;
  - `records_new`: a race finished faster than flat-out gives bronze, is there after `clear` and a new build, and the next `rival` is careful;
  - `records_clear`.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh rivals command`. Expected: FAIL.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** "Rivals to race, medals to win, records kept".

### Task 12: The HUD

**Files:**
- Create: `lib/hud.tcl`. Modify: `lib/drive.tcl`, `racetrack.tcl`, `pkgIndex.tcl`, `docs/commands.md`. Test: `tests/t0/hud.tcl`, `tests/t1/hud.tcl`.

**Interfaces:**
- Consumes: `status`, the circuit, `race::light`.
- Produces, in `::racetrack::hud`:
  - `layout width height dheight distance` → `{hw hh z}`: the half width and half height of the view at the HUD's plane, z = 1.5 from the origin toward the eye at 2: `hh = (2 − z)·(dheight/2)/(2 − distance)`, `hw = hh·width/height` (checked against a snapshot in the design: 0.75·0.5 at VMD's defaults);
  - `show c residues`, `hide`, `tell status ghost`, `say text ?seconds 2?`;
  - on the circuit map each loop is a small ring and each jump a notch; the race's and the ghost's dots run on it. The fold map has a bead at the residue, its name and element under it;
  - bottom: km/h and the boost tank; in the middle the lights, falls, and at the finish a card with race time, best lap, medal and the difference from the best, until R or Esc;
  - molecules `racetrack/hud` (the panels, the two maps: drawn once, and again when the window's shape changes) and `racetrack/hudlive` (dots and text). Both have their view set by the HUD alone and are fixed (`mol fix`), so that the mouse does not turn them: `drive::View` and the putting back of views leave them out;
  - `racetrack map ?on|off?` shows or hides both maps;
  - pure helpers `map_points c box` and `fold_points residues axes box`: the outline and the α carbons from above fitted into a box, their proportions kept.

The HUD shows in chase and cockpit, not in overview, whose projection is the user's *(ruling)*. Dots move every tick; text is redrawn at most 10 times a second and only when it changed.

- [ ] **Step 1: Write the failing tests:**
  - `hud_layout`: 1100×700, 6, −2 → hh 0.375, hw 0.589 (±0.001); 700×1100 → hw 0.239;
  - `hud_map_fits`: every point of the six circuits inside its box, proportions within 1%;
  - `hud_corners` (VMD): for sizes 1100×700, 600×900 and 1600×500, and for `display height 4`, `distance -1`: all HUD coordinates within ±hw, ±hh, and the maps' right edge within 5% of the edge;
  - `hud_still`: 30 ticks of driving, and while paused `rotate y by 30` and `scale by 2` (what the mouse does), leave the HUD molecules' matrices as they were;
  - `hud_dot`: at half a lap the car's dot is at the map's point for n/2;
  - `hud_marks`: 1MBN's map has 6 rings and no notch, 1EMA's 5 notches and no ring (as many as the circuit's `stands`);
  - `hud_text`: lap, time, km/h and residue as `status` says; "fell: too slow" for 2 s after a fall; the card after the finish, with the medal `records` says;
  - `hud_gone`: after `stop` no HUD molecule is left;
  - `hud_time`: `tell` noted; ≤ 1.5 ms mean.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh hud`. Expected: FAIL.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Look** at snapshots at two window shapes: text readable, maps clear of the road ahead.
- [ ] **Step 6: Commit** "The HUD: the circuit, the fold, the race".

### Task 13: Keys in both windows

**Files:**
- Create: `lib/hotkeys.tcl`. Modify: `lib/keys.tcl`, `lib/gui.tcl`, `lib/drive.tcl`, `pkgIndex.tcl`. Test: `tests/t0/keys.tcl`, `tests/t1/hotkeys.tcl`, `tests/t2/window.tcl`.

**Interfaces:**
- Produces:
  - `keys::action` maps `space` to `boost`; `keys::input` adds `boost`, and its steer is +1 left;
  - command keys in the window: P pause or go on, C camera, M maps, R new race, Escape stop;
  - `hotkeys::take command` sets, in the 3D window, `Up Down Left Right w W s S a A d D { } p P c C m M r R Escape` to `command <keysym>`; `hotkeys::put_back` gives each key the command `user list keys` had for it;
  - `gui::from_display keysym`: the key acts as a press in the window, and `focus -force` gives the window the keyboard. When the window is closed it is opened first *(ruling)*. Without Tk the keys are not taken.

Taken when a race starts, put back by everything that ends it (Task 10's `drive_put_back_<how>` now checks the hotkeys too).

- [ ] **Step 1: Write the failing tests:**
  - `keys_boost`, `keys_steer_sign`;
  - `hotkeys_round_trip`: a user's own command on `w`, set beforehand, is there after `put_back`, and the whole of `user list keys` is as before; `take` twice then `put_back` once still gives the user's;
  - `drive_put_back_<how>`: extended with `user list keys`;
  - `window_from_display`: `from_display Up` holds the throttle and gives `[focus]` inside the window; a KeyRelease there lets it go;
  - `window_commands`: P, C, M, R, Escape act once while held;
  - `window_no_repeat_stutter`: release and press pairs 30 ms apart for a second never let the throttle go.
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh keys hotkeys window`. Expected: FAIL.
- [ ] **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Try it** in VMD: start a race, click the 3D window, hold W. The car keeps going and stops pulling when W is let go. (If no one is at the keyboard, post the events inside the program as the design's test did, and say so.)
- [ ] **Step 6: Commit** "Keys that work in both windows".

### Task 14: The window

**Files:**
- Modify: `lib/gui.tcl`, `docs/commands.md`. Test: `tests/t2/window.tcl`.

**Interfaces:**
- Consumes: the commands only, and `keys`, `hotkeys`, `drive::on`.
- Produces: panels **Circuit** (Molecule, Chain, Flexibility, Colour, Mutations, Laps, Build), **Race** (Race/Pause, New race, Stop, Camera, Car, Rival, Maps), **Board** (lap, race time, best lap, best race, medal, the three rivals' times, "…" while one is being worked out); the line of keys. Build, Race and the command keys do nothing while a build runs.

- [ ] **Step 1: Write the failing tests:** `window_parts` (the widgets above), `window_laps`, `window_rival_follows` (the console's `racetrack rival expert` shows in the menu), `window_board` (after `records_new`'s race: best race, best lap, bronze), `window_rivals_wait` ("…", then a time), `window_busy_keys` (Space and R during a build do nothing), `window_close_mid_race` (as now).
- [ ] **Step 2: Run** `VMD=… sh tests/run.sh window`. Expected: FAIL. **Step 3: Implement. Step 4: Run.** Expected: PASS in tk86, tk9 and t2.
- [ ] **Step 5: Commit** "The window: circuit, race, board".

### Task 15: Budget, play, and the papers

**Files:**
- Modify: `tests/t1/budget.tcl`, `tests/t1/together.tcl`, `README.md`, `CHANGELOG.md`, `docs/commands.md`.

- [ ] **Step 1: Budget tests**: a tick with HUD, ghost, sway and marker ≤ 6 ms on average on 1UBQ, 1EMA and the 884-residue chain (120 ticks at the start and at half a lap); a build ≤ 3 s on 1EMA and ≤ 5 s on 884 residues; the rivals within 20 s on 1EMA. Run; make what is over the budget faster, not the budget larger.
- [ ] **Step 2: Together**: FoldPark and RaceTrack in one VMD, as now, with FoldPark's scenery on when the race starts and the same after `stop`.
- [ ] **Step 3: Play it.** Open VMD with a window, its input held open (a closed stdin makes VMD quit by itself). Race ubiquitin, myoglobin and GFP, by hand if the owner is there, else with the expert's inputs through `racetrack input`. Look at snapshots of each kind of place. Tune feel only as the Global Constraints allow.
- [ ] **Step 4: The papers.** README: the game, the keys, what is not true of the protein (the spec's list), pictures from Step 3 in `docs/gallery`. CHANGELOG: every change from 0.1.0's numbers, with its reason. `docs/commands.md`: each command as it is.
- [ ] **Step 5: Run everything** and the lint. Expected: ALL GREEN, findings=0.
- [ ] **Step 6: Commit** "RaceTrack 0.2.0: a circuit racer, measured and documented" (the version in `racetrack.tcl`, `pkgIndex.tcl` and the packages of Tasks 2–13 set to 0.2.0).
