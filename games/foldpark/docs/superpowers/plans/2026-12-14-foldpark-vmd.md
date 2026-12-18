# FoldPark for VMD Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A VMD plugin, `foldpark`, that builds FoldPark's roller-coaster track for any protein or nucleic-acid chain loaded in VMD, draws it, and rides it (cockpit, chase, overview) with the contact map and guided stops, the track's shape the same as the website's.

**Architecture:** Pure maths packages (vectors, three.js curves, track, ride, contacts, tour, colours), each a port of named functions in `Foldpark/src/*.js` and checked against JSON fixtures that the website's own code writes. Above them a VMD layer (chain reading, drawing, the ride player) on VMDKit's borrowed-and-put-back VMD calls, then the `foldpark` command, then the Tk window. Nothing below the window needs Tk; nothing in the maths needs VMD.

**Tech Stack:** Tcl 8.6/9, Tk, VMD 2.1a1, VMDKit 1.9.0 (vendored), Node 22 + three.js 0.187 for the reference tool only.

**Spec:** `docs/superpowers/specs/2026-12-14-foldpark-vmd-design.md` (moved into the plugin's repo by Task 1; until then `FoldPark/docs/superpowers/specs/`).

## Global Constraints

- Plugin folder `/Users/deb0054/work/vmd-plugin-projects/FoldPark/VMD-FoldPark` (written `P/` below), its own git repository. The web app in `/Users/deb0054/work/vmd-plugin-projects/FoldPark/Foldpark` (written `W/`) is read, never changed (its `node_modules` from `npm ci` is git-ignored and allowed).
- Package and command `foldpark`, version `0.1.0`, namespace `::foldpark`, sub-packages `foldpark::<name>` in `P/lib/<name>.tcl`, each added to `P/pkgIndex.tcl` by the task that creates it.
- VMDKit 1.9.0 in `P/vendor/vmdkit`, never edited; `vmdkit need FoldPark 1.9` before any kit package; kit host `FoldPark`; window prefix `Fp`.
- The kit's rules: no `update` (T-TK4: `update idletasks` only), no `puts` in library code (`vmdkit log`), selections only through `vmdkit vmd sel` inside `vmdkit vmd scope`, every VMD change recorded or put back, errors raised as `{FOLDPARK <KIND> …}` with KIND from `USAGE VALUE STATE`.
- `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` finds nothing. Tests: `sh tests/run.sh` (t0 in tclsh 8.6; Tcl 9 is not installed here, and the runner's report must say it was skipped, not pass silently), `VMD=/Applications/VMD2.app/Contents/Resources/bin/vmd sh tests/run.sh` (VMD 2.1a1: t0, t1, t2).
- JavaScript numbers in the ports: `Math.round(x)` is `floor(x + 0.5)` (`::foldpark::vec::jsround`), never Tcl's `round()`; JS `%` keeps the dividend's sign (`fmod`), never Tcl's integer `%` on negatives; all maths in doubles (`double()` on every value read from text, `vmdkit num` for numbers read from files).
- Website values, copied verbatim: `WORLD_SCALE 1.65`, `MIN_GROUND_CLEARANCE 4.5`; defaults `smoothing 0.62` (0–1), `helixLoopScale 1.45` (0–2.4), `closeLoop 1`, `bankingStrength 1.15`; speed default `0.65`, range `0.2–3.5` (the website's slider; the spec's 0.25–2.0 is corrected to this); protein sample count `clamp(jsround(totalLength*3.2), 600, 5600)`; `arcLengthDivisions = max(3200, controlPoints*14)`.
- Drawing, from the exporter (`W/src/exporters.js`): rail half-gauge `0.52` Å, rail radius `0.11` Å resolution `10`, tie radius `0.06` Å resolution `8`, a tie every 2nd segment, ties `white`; secondary-structure colours `HELIX magenta`, `SHEET yellow`, `LOOP cyan`, `DNA purple`, `LIFT silver`; value modes on VMD colour-scale ids `33 + int(v*1023)`, lift `silver`.
- Camera, from the exporter and `W/src/coasterScene.js`: VMD view per molecule `center = transoffset(-eye)`, `rotate = rows {right 0} {up 0} {back 0} {0 0 0 1}`, `scale = 0.18`, `global = transoffset {0 0 2}`; during a ride `display projection Perspective`, `nearclip 0.035`, `farclip 60`; cockpit = seat orientation × rotation about x by `−0.10` rad, eye = cart position + seat orientation applied to `(0, 1.12, −0.10)` m; chase = trailing seat `2.85` m behind, offset `(0, 3.1, 5.8)` m, pitch `−0.32` rad, damping time constant `0.12` s. Everything set for a ride is put back exactly on leaving it.
- Contacts: cutoff `8` Å between guide atoms, `MIN_SEQUENCE_GAP 4`, `MAX_BINS 192`; tour contact probe skipped above `65536` positions. Tour texts word for word from `W/src/tourStops.js`.
- Refusal text when a molecule has no chain to ride: `<name>: no protein or nucleic-acid chain with at least 8 residues. Chromosome rides are planned for a later version.`
- Keys Space (pause/resume), R (restart), Esc (overview) bound in the FoldPark window only. Menu: Extensions → Visualization → FoldPark.

## Review Focus

1. **Calcium ions named CA** (1CLL has Ca²⁺ as `CA`/`CA`): they must not become track positions; the residue list must equal the website's. Test: Task 7 `chain_1cll_calcium`.
2. **The source molecule deleted, or the window closed, mid-ride**: the ride stops, the view, projection and clips come back, the track and cart molecules go, no Tcl error. Test: Task 9 `player_delete_midride`, Task 12 `window_close_midride` (the window task).
3. **A molecule with nothing to ride** (water box, a lone ligand, chains under 8 residues): Build refuses with the exact refusal text, VMD left as found. Test: Task 11 `build_refuses_no_chain`.
4. **A trajectory**: Build at frame 1 of a 2-frame molecule uses frame 1's coordinates and secondary structure, and the user's cartoon and `structure` values are unchanged afterwards. Test: Task 7 `chain_frame_and_ss_untouched`.
5. **Build again while riding** (another chain, new smoothing): the old ride stops cleanly, the new track replaces the old one in the same owned molecule, the saved overview view is the user's original one, not a ride view. Test: Task 9 `player_rebuild_while_riding`.

---

### Task 1: The plugin, scaffolded on VMDKit

**Files:**
- Create: `P/` by `VMDKit/tools/scaffold.tcl`; `P/docs/superpowers/specs/2026-12-14-foldpark-vmd-design.md`, `P/docs/superpowers/plans/2026-12-14-foldpark-vmd.md` (moved from `FoldPark/docs/superpowers/`)
- Modify: `P/README.md` (one paragraph: what it is, the website link, status "in development")

**Interfaces:**
- Produces: package `foldpark 0.1.0`, ensemble command `foldpark` (subcommands added by Task 11), `tests/setup.tcl` with `::plugintest::root`, `testkit` alias, `::plugintest::settle`.

- [ ] **Step 1:** Scaffold in the scratch folder and move it (the scaffold names the folder after the plugin, and `FoldPark/FoldPark` would be the web app's folder on macOS's case-blind disk):
  `cd /Users/deb0054/work/VMDKit-plugin-projects/VMDKit && tclsh8.6 tools/scaffold.tcl plugin FoldPark -in "$SCRATCH" -title "FoldPark in VMD: ride a protein's chain as a roller coaster." && mv "$SCRATCH/FoldPark" /Users/deb0054/work/vmd-plugin-projects/FoldPark/VMD-FoldPark`
- [ ] **Step 2:** Run `sh tests/run.sh` in `P/`. Expected: `rules` and `foldpark` suites PASS in tclsh 8.6; Tcl 9 reported as not found. If the runner counts the missing `tclsh9.0` as a failure, set `TCLSH9` handling as the runner allows and note it in `P/AGENTS.md`.
- [ ] **Step 3:** `git init`, move the spec and this plan into `P/docs/superpowers/`, change the spec's speed range line to `0.2–3.5` (the website's slider; the user was told), add `tests/out/` to `.gitignore` if the scaffold did not.
- [ ] **Step 4:** Commit: `git add -A && git commit -m "Scaffold FoldPark on VMDKit 1.9.0"`.

### Task 2: Reference fixtures written by the website's code

**Files:**
- Create: `P/tools/reference_tracks.mjs`, `P/tests/fixtures/*.json`, `P/tests/data/{1MBN,1UBQ,1EMA,1AOI,1CLL}.pdb` (copied from `W/public/pdbs`), `P/tests/data/1UBQ_CA.pdb` (written by the tool: the CA atoms of 1UBQ only), `P/tests/fixtures.tcl`, `P/tests/t0/fixtures.tcl`

**Interfaces:**
- Produces: `node tools/reference_tracks.mjs --web <W>` (run after `cd W && npm ci`), writing one JSON file per case plus `curves.json`, `parsed.json`, `geometric_ss.json`; Tcl helpers in `tests/fixtures.tcl`: `::fptest::fixture name` → dict (the first draft said `case`, which the lint refuses: Tcl has `case`), `::fptest::cases` → names, `::fptest::json file` → dict, `::fptest::maxdiff a b` → largest absolute difference of two equal-length lists of numbers or of `{x y z}` triples (error when lengths differ), `::fptest::structure case` → the structure dict Task 5 takes (see Task 5).

The tool imports `W/src/pdbParser.js` (`parseStructureText`, `getHydrophobicityNormalized`), `coasterMath.js` (`buildCoasterTrack`, `sampleTrackAtU`, `stepCoasterPhysics`), `rideCamera.js` (`buildSeatFrames`, `sampleSeatFrame`), `tourStops.js` (`buildTourStops`), `contactMapMath.js` (`sourceCoordinates`, `buildContactMap`, `contactPartners`), and three's `CatmullRomCurve3`, `CubicBezierCurve3`, `Quaternion`. It imports nothing with CSS or DOM. For the B-factor colour it computes `bMin`, `bSpan = max(1e-3, bMax − bMin)` over the chain's residues as `coasterScene.js` lines 518–523 do.

Cases (name `<pdb>_<chain>_s<smoothing×100>_<c|o>`, `c` closed, `o` open): `1MBN_A` at smoothing 0, 0.62, 1 × closed/open; `1UBQ_A`, `1EMA_A`, `1AOI_I` (DNA) at 0.62 × closed/open. All with `helixLoopScale 1.45`, `bankingStrength 1.15`.

Per-case JSON (`stride` = `ceil(M/400)`, every list sampled at `0, stride, 2·stride …`):

```json
{"name":"1MBN_A_s62_c","three":"0.187.x","made":"ISO time",
 "input":{"center":[x,y,z],"chainId":"A","options":{"smoothing":0.62,"helixLoopScale":1.45,"closeLoop":true},
          "chains":[{"id":"A","isNucleic":false,"residues":[{"resName":"VAL","resSeq":1,"iCode":"","x":0,"y":0,"z":0,"ss":"LOOP","bFactor":0}]}]},
 "control":{"count":0,"nProtein":0,"points":[[x,y,z]],"meta":[[resFloat,loopWeight,isLift]]},
 "track":{"M":0,"ds":0,"totalLength":0,"yShift":0,"stride":0,"points":[],"tangents":[],"normals":[],"bendSpeeds":[],
          "meta":[[u,resFloat,resIdx,isLift,loopWeight,"ss"]]},
 "probes":[{"u":0.137,"position":[],"tangent":[],"normal":[],"resFloat":0,"resIdx":0}],
 "seat":{"stride":0,"quats":[[x,y,z,w]],"probes":[{"progress":0.2,"quat":[x,y,z,w]}]},
 "poses":[{"u":0.3,"cockpit":{"eye":[],"right":[],"up":[],"back":[]},"chase":{"eye":[],"right":[],"up":[],"back":[]}}],
 "physics":[{"speed":0.65,"dt":0.016666666666666666,"steps":600,"u":0,"v":0,"reachedEnd":false,"trace":[[u,v]]}],
 "colors":{"rainbow":[],"hydro":[],"bfactor":[]},
 "contacts":{"cutoff":8,"bins":0,"pairs":0,"rows":["0101…"]},
 "stops":[{"u":0,"label":"","kind":"","title":"","text":"","partnerU":null,"partnerLabel":null}]}
```

`probes`: 20 values of `u` evenly spaced in [0, 1). `poses` (in Å, converted as `exporters.js` converts: `x/1.65 + cx`, `(y − yShift)/1.65 + cy`, `z/1.65 + cz`): cockpit from the formula in Global Constraints with `sampleSeatFrame(track, frames, u)`; chase from a cold start (no damping) with the trailing seat `sampleSeatFrame(track, frames, uTrail, q, 0)`. `physics`: `stepCoasterPhysics` from `{u:0}` with `physicsMode:'physics'`, `trace` every 30th step. `colors`: per strided sample the value that picks the colour (`resFloat/max(1,nRes−1)`, `getHydrophobicityNormalized(resName)`, `(bFactor−bMin)/bSpan`), `null` on the lift. `contacts.rows`: `bins` strings of `0`/`1`.

`curves.json`: 4 control-point sets (one closed, one open, one with two coincident points, one 3-point) × `arcLengthDivisions` 200 and 3200: `lengths` (every 50th), `spaced` (`getSpacedPoints(97)`), `utot` (`[u, getUtoTmapping(u)]` at 13 values), `tangent` (`getTangent(t)` at 7 values); 2 cubic Béziers with `getPoint` at 9 values and `getLength()`; 6 quaternion `slerp` cases including `t = 0`, `t = 1`, nearly equal and opposite-hemisphere inputs.
`parsed.json`: per test PDB, the website parser's chains (`id`, `isNucleic`, residues without `ss`) and `center`. `geometric_ss.json`: the website's geometric SS for `1UBQ_CA.pdb` and `1MBN.pdb` with its HELIX/SHEET records removed (the tool exports `inferSecondaryStructureGeometric` results by parsing a copy without those records).

- [ ] **Step 1: Write the failing test** `tests/t0/fixtures.tcl`:

```tcl
testkit begin fixtures
testkit same fixtures_cases [llength [::fptest::cases]] 12
foreach c [::fptest::cases] {
    set d [::fptest::fixture $c]
    testkit check ${c}_has_track {[dict get $d track M] >= 600}
    testkit check ${c}_has_stops {[llength [dict get $d stops]] >= 2}
}
set cll [lindex [dict get [::fptest::json parsed.json] 1CLL chains] 0]
testkit check parsed_1cll_no_calcium {[lsearch -exact [lmap r [dict get $cll residues] {dict get $r resName}] CA] < 0}
testkit check parsed_1ema_has_cro {"CRO" in [lmap r [dict get [lindex [dict get [::fptest::json parsed.json] 1EMA chains] 0] residues] {dict get $r resName}]}
testkit done -min 27
```
- [ ] **Step 2:** `sh tests/run.sh fixtures` → FAIL (no fixtures).
- [ ] **Step 3:** Write the tool and `tests/fixtures.tcl`; run `cd W && npm ci && cd P && node tools/reference_tracks.mjs --web ../Foldpark`; note the three.js version and time in each file.
- [ ] **Step 4:** `sh tests/run.sh fixtures` → PASS. Check the fixtures' total size stays under 8 MB (`du -sh tests/fixtures`).
- [ ] **Step 5:** Commit `tools/ tests/fixtures/ tests/data/ tests/fixtures.tcl tests/t0/fixtures.tcl` — "Reference tracks written by the website's code".

### Task 3: Vectors, quaternions and three.js curves

**Files:**
- Create: `P/lib/vec.tcl` (package `foldpark::vec`), `P/lib/curve.tcl` (package `foldpark::curve`), `P/tests/t0/curve.tcl`

**Interfaces:**
- Produces, `::foldpark::vec::` (vectors are `{x y z}`, quaternions `{x y z w}` in three's order): `add a b`, `sub a b`, `mul a s` (the plan said `scale`, which VMD has), `addscaled a b s` (a + b·s), `dot a b`, `cross a b`, `len a`, `norm a` (three's `normalize`: a zero vector stays zero), `lerp a b t`, `dist a b`, `dist2 a b`, `axis_angle v axis angle` (three's `applyAxisAngle`), `clamp x lo hi`, `smoothstep x lo hi` (three's `MathUtils.smoothstep`), `damp x y lambda dt`, `wrappi a` (`atan2(sin a, cos a)`), `emod n m` (three's `euclideanModulo`), `jsround x`; `q_from_basis x y z` (three's `makeBasis` then `setFromRotationMatrix`), `q_slerp a b t` (three's `Quaternion.slerp`, including its `cosHalfTheta < 0` flip and `sqrSinHalfTheta <= ε` branch), `q_mul a b`, `q_rotate q v`, `q_dot a b`, `q_norm q`, `q_axis_x angle`, `q_basis q` → `{right up back}` (columns of its rotation).
- Produces, `::foldpark::curve::`: `catmull points closed ?divisions 200?` → curve dict `{kind catmull points P closed 0|1 divisions N lengths L}` (centripetal, tension 0.5, the arc-length table made at creation as `Curve.getLengths`); `bezier p0 p1 p2 p3 ?divisions 200?` → `{kind bezier …}`; for either kind: `point c t`, `length c`, `u_to_t c u` (three's `getUtoTmapping`, its binary search), `point_at c u`, `spaced c n` (n+1 points), `tangent c t` (three's `Curve.getTangent`, delta 0.0001).

- [ ] **Step 1: Write the failing test** `tests/t0/curve.tcl`: for each curve in `curves.json`: `testkit near <name>_lengths [::fptest::maxdiff $mine $ref] 0 1e-9` (relative to `length`: compare `mine/length − ref/length`), the same for `spaced` (1e-9), `utot` (1e-12), `tangent` (1e-9), Bézier points and length (1e-9), each slerp case within 1e-12; plus `testkit same jsround_neg [::foldpark::vec::jsround -2.5] -2.0`, `testkit same jsround_pos [::foldpark::vec::jsround 2.5] 3.0`, `testkit near emod_neg [::foldpark::vec::emod -0.25 1] 0.75 0`.
- [ ] **Step 2:** `sh tests/run.sh curve` → FAIL (package not found).
- [ ] **Step 3:** Port from `W/node_modules/three/src/extras/core/Curve.js`, `extras/curves/CatmullRomCurve3.js`, `CubicBezierCurve3.js`, `extras/core/Interpolations.js`, `math/Quaternion.js`, `math/Vector3.js`, `math/MathUtils.js`, line by line.
- [ ] **Step 4:** `sh tests/run.sh curve` → PASS.
- [ ] **Step 5:** Commit — "Vectors, quaternions and three.js curves in Tcl".

### Task 4: Control points of a protein track

**Files:**
- Create: `P/lib/track.tcl` (package `foldpark::track`, this task's procs), `P/tests/t0/control.tcl`

**Interfaces:**
- Consumes: Task 3.
- Produces, `::foldpark::track::` (ports of `W/src/coasterMath.js`, same names in snake case): `smooth points smoothing` (`smoothBackbonePoints`), `control_points residues rawPoints smoothing helixLoopScale` → `{controlPoints {…} ctrlMeta {…}}` (`buildProteinControlPointsWithHelixLoops`, then `roundTrackCorners`), `widen anchors meta radius budget` (`widenTightBends`), `round_corners anchors meta smoothing ?radius 10? ?maxShift 5?` (`roundTrackCorners`), `return_waypoints points` (`buildExteriorReturnWaypoints`). A meta entry is a dict `{resFloat f isLift 0|1 loopWeight w inwardDir {x y z}|""}`. The chromosome branch is not ported: `control_points` has no chromosome path, and the one switch for it lives in `build` (Task 5).

- [ ] **Step 1: Write the failing test** `tests/t0/control.tcl`: for each case, build `rawPoints` from `input` exactly as `buildCoasterTrack` does (world space, `yShift`), call `control_points`, then `testkit same <case>_count [llength $cp] [dict get $ref control count]`, `testkit near <case>_points [::fptest::maxdiff $cpStrided $refPoints] 0 1e-6`, `testkit near <case>_resFloat … 0 1e-9`, `testkit near <case>_loopWeight … 0 1e-9`; for closed cases `testkit near <case>_return [::fptest::maxdiff [return_waypoints $cp] $refLift] 0 1e-6` (the fixture's control points after `nProtein`).
- [ ] **Step 2:** `sh tests/run.sh control` → FAIL.
- [ ] **Step 3:** Port `smoothBackbonePoints`, `parallelTransportVec`, `helixEnvelope`, `buildProteinControlPointsWithHelixLoops`, `widenTightBends`, `roundTrackCorners`, `buildExteriorReturnWaypoints` (`W/src/coasterMath.js` lines 6–405 and 407–482).
- [ ] **Step 4:** `sh tests/run.sh control` → PASS.
- [ ] **Step 5:** Commit — "Protein track control points, as the website makes them".

### Task 5: The track: samples, frames, banking, bend speeds

**Files:**
- Modify: `P/lib/track.tcl`
- Create: `P/tests/t0/track.tcl`

**Interfaces:**
- Consumes: Tasks 3–4.
- Produces, `::foldpark::track::`:
  - `build structure chainId ?-smoothing 0.62? ?-loops 1.45? ?-closed 1? ?-banking 1.15? ?-progress ""?` → track dict (`buildCoasterTrack`). `structure` is `{center {x y z} chains {CHAIN …}}`, `CHAIN` is `{id A key {chain A} label "chain A" isNucleic 0|1 isChromosome 0 residues {R …}}`, `R` is `{resName ALA resSeq 23 iCode "" x … y … z … ss HELIX|SHEET|LOOP|DNA bFactor … index <VMD atom index or -1>}`. `-progress` is a kit progress command (`vmdkit tick`), called at least once per 200 samples. A chain with `isChromosome 1` raises `{FOLDPARK VALUE}` "chromosome rides are planned for a later version".
  - The track dict's keys: `chain residues nRes closeLoop smoothing helixLoopScale yShift center rawPoints controlPoints nProteinCtrl curve totalLength ds M points tangents normals binormals curvatures bendSpeeds sampleMeta minTrackY maxTrackY`; `sampleMeta` is a list of `{u t segFloat resFloat resIdx isLift loopWeight inwardDir ss}`.
  - `sample track u` → `{u position tangent normal binormal curvature meta resFloat}` (`sampleTrackAtU`, protein branch).
  - `to_angstrom track p` → `{x y z}` in Å (`x/1.65 + cx`, `(y − yShift)/1.65 + cy`, `z/1.65 + cz`).
  - `bend_speeds curvatures ds closed smoothing` (`bendSpeedLimits`).

- [ ] **Step 1: Write the failing test** `tests/t0/track.tcl`: for each case `set t [::foldpark::track::build [::fptest::structure $c] $chainId -smoothing … -closed …]`, then `testkit same <c>_M [dict get $t M] $refM`; `testkit near <c>_length` relative 1e-6; `testkit near <c>_points [::fptest::maxdiff …] 0 0.01`; tangents and normals within 0.5° (`acos` of the strided dot products, max); `testkit same <c>_meta` on `resIdx isLift ss` lists exactly; `bendSpeeds` relative 1e-6; each probe of `sample` within 1e-6; `testkit err chromosome_refused {::foldpark::track::build $chromStructure X} *later* {FOLDPARK VALUE*}`; `testkit note` of the build time for `1MBN_A_s62_c`.
- [ ] **Step 2:** `sh tests/run.sh track` → FAIL.
- [ ] **Step 3:** Port `buildCoasterTrack` (`W/src/coasterMath.js` lines 104–426) and `sampleTrackAtU` (lines 432–498) without the chromosome branches; keep `set chromosome [dict get $chain isChromosome]` and one `if {$chromosome}` that raises, at the place `buildCoasterTrack` branches, with a comment naming the JS lines a later port fills in.
- [ ] **Step 4:** `sh tests/run.sh track` → PASS. Expected build time for 1MBN under 3 s in tclsh 8.6; if slower, profile before moving on (the window builds in a job, but scripts wait).
- [ ] **Step 5:** Commit — "Protein track sampled, framed and banked as the website does".

### Task 6: Ride maths: seat frames, physics, camera poses

**Files:**
- Create: `P/lib/ride.tcl` (package `foldpark::ride`), `P/tests/t0/ride.tcl`

**Interfaces:**
- Consumes: Tasks 3, 5.
- Produces, `::foldpark::ride::`: `seat_frames track` → list of quaternions (`buildSeatFrames`); `seat_at track frames progress ?lookAhead 0.55?` → quaternion (`sampleSeatFrame`, protein branch); `step track state dt speed` → `{state S reachedEnd 0|1}` (`stepCoasterPhysics`, `physicsMode physics`), `S` = `{u v appliedMultiplier gForce isOnLift}`, a new state is `{u 0}`; `cockpit_pose track frames u` → pose; `chase_pose track frames u ?prev ""? ?dt 0?` → pose (cold start when `prev` is `""`, else the damping of `coasterScene.js` lines 1100–1107 with the step target kept in the pose dict); a pose is `{eye {x y z} right {…} up {…} back {…}}` in Å, plus internal keys `_pos _quat _stepPos _stepQuat` (world space) for the chase damping; `cart_frame track u` → `{position right up forward}` in Å for drawing the cart.

- [ ] **Step 1: Write the failing test** `tests/t0/ride.tcl`: seat quaternions at stride within 1e-6 (compare `q` and `−q`, take the smaller); seat probes within 1e-6; for each physics entry, run `step` `steps` times from `{u 0}` and `testkit near <c>_u_<speed> $u $refU 1e-6`, `… _v_<speed> $v $refV 1e-6`, every trace point within 1e-6, and `testkit same <c>_end_<speed> $reachedEnd $refEnd` (open cases reach the end at speed 1.0); `cockpit_pose` and cold `chase_pose` at each `poses.u` within 1e-6 Å and 1e-6 on the unit vectors; a damped chase step with `dt 0.016666666666666666` moves the eye strictly between the previous eye and the cold-start eye.
- [ ] **Step 2:** `sh tests/run.sh ride` → FAIL.
- [ ] **Step 3:** Port `buildSeatFrames`, `sampleSeatFrame` (`W/src/rideCamera.js`), `stepCoasterPhysics` (`coasterMath.js` 500–563), the camera of `updateCartAndCamera` (`coasterScene.js` 1058–1113) without touch/motion look, converting positions with `track::to_angstrom`.
- [ ] **Step 4:** `sh tests/run.sh ride` → PASS.
- [ ] **Step 5:** Commit — "Seat frames, physics and camera poses".

### Task 7: Chains read from VMD

**Files:**
- Create: `P/lib/chain.tcl` (package `foldpark::chain`), `P/tests/t0/chain.tcl`, `P/tests/t1/chain_vmd.tcl`

**Interfaces:**
- Consumes: VMDKit `vmd sel`, `vmd scope`, `vmd residues`, `num`.
- Produces, `::foldpark::chain::`:
  - Pure: `geometric_ss residues isNucleic` → list of `HELIX|SHEET|LOOP|DNA` (`inferSecondaryStructureGeometric` with `dist3`, `dihedralDeg`); `ss_from_stride code isNucleic` (`H G I` → HELIX, `E B` → SHEET, else LOOP; nucleic → DNA); `hydro resName` → 0–1 (`getHydrophobicityNormalized` with the website's `KYTE_DOOLITTLE`); `structure chains` → `{center … chains …}` (center = mean of every chain's guide atoms, as `finalizeParsedStructure`).
  - VMD: `pieces m ?-frame now?` → list of `{key label count isNucleic}` in atom order, `key` `{chain A}` or `{segname PROA}`: by `chain`, except when a chain value is blank or shared by more than one `segname`, then by `segname`; only pieces with ≥ 8 guide residues. `read m ?-frame now?` → structure dict of all pieces (Task 5's shape), coordinates and `beta` at that frame, `ss` from STRIDE run for that frame.
  - Guide-atom selection text (constant `GUIDE`): `altloc "" A 1 and ((name CA and not resname CRO and (protein or resname <AA>)) or (resname CRO and name CA2) or (name "C4'" "C4\*" P and (nucleic or resname <NUC>)))`, `<AA>` = the 20 standard names, `HSD HSE HSP HID HIE HIP CYX ASH GLH LYN` and the website's `MODIFIED_AA_IN_CHAIN`; `<NUC>` = the website's `NUCLEIC_RESNAMES`. One guide atom per residue (`vmdkit vmd residues`), C4′ preferred over P; residues in atom order; a piece is nucleic when more than half its residues are.
  - Secondary structure without touching the user's: inside `read`, keep `structure` of all atoms (`vmdkit vmd keep_field m structure`), `mol ssrecalc m` at the frame, read the guide atoms' codes, `vmdkit vmd set_field` back at once; a piece where no residue has the backbone atoms N, C and O, or where STRIDE fails, gets `geometric_ss`.

- [ ] **Step 1: Write the failing tests.** t0 (`vmdkit stubs`): `chain_geometric_ss` equals `geometric_ss.json` for both inputs; `chain_hydro_ile` `1.0`, `chain_hydro_arg` `0.0`; `chain_pieces_by_segname`: a stub molecule with blank `chain` and segnames `PROA PROB` gives keys `{segname PROA} {segname PROB}`; `chain_pieces_short_dropped`: a 7-residue chain is not offered; `vmdkit stubs selections` empty afterwards. t1 (in VMD, each in `vmdkit sandbox check`): for `1MBN 1UBQ 1EMA 1AOI 1CLL 1UBQ_CA` the residues of `read` equal `parsed.json`'s per chain (`resName resSeq iCode` exactly, coordinates within 1e-3 Å) — named `chain_<pdb>_residues`; `chain_1ema_cro` (CRO 66 present, CA2's coordinates); `chain_1cll_calcium` (no residue named `CA`); `chain_1ubq_ca_geometric` (the CA-only model's `ss` equals `geometric_ss.json`); `chain_frame_and_ss_untouched`: 1UBQ with a second frame (`animate dup`, then that frame's coordinates moved by +5 Å in x), `read m -frame 1` gives x within 1e-3 of the first frame's + 5, and the `structure` of every atom and the reps' look (`vmdkit vmd look`) are the same before and after.
- [ ] **Step 2:** `sh tests/run.sh chain` and `VMD=… sh tests/run.sh chain_vmd` → FAIL.
- [ ] **Step 3:** Implement as the interface says.
- [ ] **Step 4:** Both runs → PASS.
- [ ] **Step 5:** Commit — "Chains read from VMD by the website's rules".

### Task 8: The track drawn in VMD, in four colours

**Files:**
- Create: `P/lib/colors.tcl` (package `foldpark::colors`), `P/lib/scene.tcl` (package `foldpark::scene`), `P/tests/t0/colors.tcl`, `P/tests/t1/scene.tcl`

**Interfaces:**
- Consumes: Tasks 5–7; VMDKit `vmd own`, `vmd owned`, `vmd overlay`, `vmd erase`, `vmd views`, `vmd set_views`, `vmd remove_owned`.
- Produces:
  - `::foldpark::colors::modes` → `ss rainbow hydro bfactor`; `::foldpark::colors::values track mode` → one entry per sample: a value in [0, 1] for value modes, the SS name for `ss`, `LIFT` on the lift; `::foldpark::colors::vmd value mode` → a VMD colour (`magenta yellow cyan purple silver`, or the id `33 + int(v*1023)`).
  - `::foldpark::scene::draw track ?-color ss?` → the track molecule's id: one owned molecule (`vmdkit vmd own foldpark/track`), named `FoldPark track <srcname>:<piece label>`, reused on rebuild, made with `mol new` and the user's top molecule put back, its four view matrices copied from the source molecule; rails and ties as overlay `rails` (one segment every `max(1, M/600)` samples, the downsampling `extractPDBSpaceCoaster` does, colour per segment start, consecutive equal colours sent once); `recolor mode`; `cart frame|""` (overlay `cart` in a second owned molecule `foldpark/cart`: body cylinder along forward from −0.6 to +0.6 Å at 0.35 Å up, radius 0.32, `orange`; nose sphere radius 0.32 at +0.6 Å; four wheel spheres radius 0.12 at ±0.45 Å forward and ±0.52 Å right, `silver`); `pair a b|""` (overlay `pair`: a cylinder radius 0.08 `orange` between two Å points, a sphere radius 0.6 at each); `clear` (erases the overlays and removes both owned molecules); `views` / `set_views` wrappers over every loaded molecule.

- [ ] **Step 1: Write the failing tests.** t0 `colors.tcl`: per case and mode, `values` at stride equal the fixture's `colors` within 1e-6 (`""`/`null` on the lift); `colors::vmd 0.0 rainbow` is `33`, `1.0` is `1056`, `HELIX ss` is `magenta`. t1 `scene.tcl` (each in `vmdkit sandbox check … -changes` allowing only the owned molecules): `scene_draw_1mbn` (track molecule named as above, top molecule unchanged, the number of cylinders drawn `2 × segments + ceil(segments/2)` from `graphics $t list`); `scene_rebuild_reuses` (second `draw` keeps the same id); `scene_recolor_bfactor` (no `magenta` left, colour ids in 33–1056); `scene_clear_leaves_vmd_as_found`.
- [ ] **Step 2:** Runs → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `sh tests/run.sh colors` and `VMD=… sh tests/run.sh scene` → PASS.
- [ ] **Step 5:** Commit — "Track drawn in VMD with four colour modes".

### Task 9: The ride player

**Files:**
- Create: `P/lib/player.tcl` (package `foldpark::player`), `P/tests/t1/player.tcl`

**Interfaces:**
- Consumes: Tasks 6, 8; `vmdkit vmd listen`.
- Produces, `::foldpark::player::`: `load track srcMol` (stops any ride first; keeps the overview view saved before any ride); `board`, `pause`, `resume`, `restart`, `overview` (leave the ride: timer off, cart erased, every molecule's view, `display projection`, `nearclip`, `farclip` put back exactly as before `board`), `seek u`, `speed x` (0.2–3.5, else `{FOLDPARK VALUE}`), `camera cockpit|chase|overview` (`overview` while boarded: the saved view, the cart still drawn and moving), `tick dt` (one step: physics, camera applied to every loaded molecule with the Global Constraints matrices, cart drawn in chase and overview cameras, `display update`; at the end of an open track it pauses), `status` → `{state idle|built|riding|paused u v camera cockpit speed 0.65 resIdx … label …}`, `on cmd` / `off token` (listeners called with `tick`, `state`, `stop` events and the status), `unload` (overview, then forget the track). The timer: `after 30`, `dt` from `clock milliseconds` clamped to [0, 0.1] s; never `update`. When the source or a FoldPark molecule is deleted (`vmdkit vmd listen`), `unload` and `scene::clear`.

- [ ] **Step 1: Write the failing tests** `tests/t1/player.tcl` (in VMD; ticks driven by `tick` directly, the timer off): `player_board_sets_view` (after `board` and `tick 0.1`, molecule 0's `rotate_matrix` rows equal the cockpit pose's `right up back`); `player_overview_puts_back` (rotate the view with `rotate y by 30` before `board`; after `overview` the four matrices of every molecule, projection and both clips equal what they were); `player_open_track_stops_at_end` (open track, `speed 3.5`, `tick 0.1` until `status` says `paused`, `u` is 1); `player_seek_pauses`; `player_delete_midride` (`mol delete` the source while riding: state `idle`, no FoldPark molecule left, view and display as before `board`, no background error raised — `interp bgerror` captured); `player_rebuild_while_riding` (`load` a new track while riding: the ride stops, `overview` afterwards restores the original pre-ride view, not a ride view); each wrapped in `vmdkit sandbox check`.
- [ ] **Step 2:** `VMD=… sh tests/run.sh player` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** → PASS.
- [ ] **Step 5:** Commit — "Ride player: board, cameras, speed, overview put back".

### Task 10: Contacts and guided stops

**Files:**
- Create: `P/lib/contacts.tcl` (package `foldpark::contacts`), `P/lib/tour.tcl` (package `foldpark::tour`), `P/tests/t0/contacts_tour.tcl`

**Interfaces:**
- Consumes: Task 5.
- Produces:
  - `::foldpark::contacts::coords residues` → flat list `x y z …`; `partners xyz index ?cutoff 8?` → indices (`contactPartners`); `map xyz ?-progress ""?` → `{bins B cutoff 8 pairs P occupied <list of B·B 0/1, row major>}` (`buildContactMap`, the grid search).
  - `::foldpark::tour::label chain residue` (`Ala 23`; nucleic `DA 5`); `sites track` → dict resIdx → sampleMeta entry with `residue`; `stops track` → list of `{u label kind title text partnerU partnerLabel}` (`buildTourStops`, protein and nucleic branches, `contactStop` with cutoff 8, numbers formatted with thousands separators as `toLocaleString('en-US')`).

- [ ] **Step 1: Write the failing test** `tests/t0/contacts_tour.tcl`: per case `map` equals `contacts.rows` exactly and `pairs` equals; `stops` equal the fixture's (labels, kinds, titles, texts exactly; `u` within one sample spacing `1/M`; partner fields).
- [ ] **Step 2:** `sh tests/run.sh contacts_tour` → FAIL.
- [ ] **Step 3:** Port `W/src/contactMapMath.js` and `W/src/tourStops.js` (protein and nucleic branches).
- [ ] **Step 4:** → PASS.
- [ ] **Step 5:** Commit — "Contact map and guided stops, as the website chooses them".

### Task 11: The tour runner and the `foldpark` command

**Files:**
- Create: `P/lib/guide.tcl` (package `foldpark::guide`), `P/tests/t0/guide.tcl`, `P/tests/t1/command.tcl`
- Modify: `P/foldpark.tcl`, `P/docs/commands.md`, `P/tests/t0/foldpark.tcl`

**Interfaces:**
- Consumes: Tasks 7–10.
- Produces:
  - `::foldpark::guide::` (the runner of `W/src/guidedRide.js`): `start ?number 1? ?partner 0?`, `visit i ?other 0?`, `next`, `back`, `travel` (Ride ▶), `skip`, `pair` (toggle to the partner), `end`, `advance prevU` (called by the player after each tick; visits the target stop when reached), `state` → `{active index count partner target stop}`, `on cmd` / `off token`. It drives `player::pause`, `seek`, `camera` (`overview` at the first, contact and last stops, `chase` otherwise and while travelling) and `scene::pair`.
  - The command `foldpark`, subcommands: `build ?-mol top? ?-piece ""? ?-smoothing 0.62? ?-loops 1.45? ?-closed 1? ?-color ss?` (a `vmdkit spec`; `-piece` a label from `pieces`, `""` the first; returns the track molecule id; the refusal text when there are no pieces), `pieces ?mol?`, `ride` (board), `pause`, `resume`, `restart`, `overview`, `seek u`, `speed x`, `camera mode`, `color mode`, `tour start|next|back|ride|skip|pair|end`, `contacts` (the map dict of the current track), `clear`, `status`, `gui`. Each documented in `docs/commands.md` (`vmdkit spec doc` for `build`).

- [ ] **Step 1: Write the failing tests.** t0 `guide.tcl` (with fake player and scene procs recording calls): `guide_start_visits_first_wide` (camera `overview`, seek to stop 1's `u`, paused), `guide_travel_then_advance` (after `travel`, `advance` with `u` past stop 2 visits stop 2 with camera `chase`), `guide_pair_toggles`, `guide_end_clears_pair`. t0 `foldpark.tcl`: `foldpark speed 9` → `{FOLDPARK VALUE}`; `foldpark camera sideways` → `{FOLDPARK VALUE}`. t1 `command.tcl`: `build_1ubq_end_to_end` (build, ride, 30 ticks, overview: VMD as found except the track molecule); `build_refuses_no_chain` (a molecule of 3 waters from `vmdkit sandbox new_molecule`: the exact refusal text, VMD as found); `build_piece_by_label` (`-piece "chain I"` on 1AOI builds a nucleic track: every non-lift sample's `ss` is `DNA`).
- [ ] **Step 2:** Runs → FAIL.
- [ ] **Step 3:** Implement; `foldpark build` runs synchronously (scripts wait); the window runs it in a job (Task 12).
- [ ] **Step 4:** `sh tests/run.sh` and `VMD=… sh tests/run.sh` → all PASS, lint clean.
- [ ] **Step 5:** Commit — "Tour runner and the foldpark command".

### Task 12: The FoldPark window

**Files:**
- Create: `P/lib/gui.tcl` (package `foldpark::gui`), `P/tests/t2/window.tcl`
- Modify: `P/foldpark.tcl` (menu registration: `vmd_install_extension foldpark ::foldpark::gui::show "Visualization/FoldPark"`, only when Tk and VMD's command are there, as DihedralView does)

**Interfaces:**
- Consumes: Task 11's command and the player/guide listeners; VMDKit `window`, `molpick`, `theme`, `fonts`, `tip`, `toolbar`, `job`.
- Produces: `::foldpark::gui::show` → the toplevel `.foldpark`; `::foldpark::gui::progress_u x` (a click's `x` on the bar → `u`, for tests).

The window, as the spec's sketch: **Track** (molecule chooser `vmdkit molpick`, piece combobox from `foldpark pieces` with `(protein · 153 res)`, smoothing 0–1 and helix loops 0–2.4 sliders, Return to start check, Colour menu `Structure / Rainbow (N → C) / Hydrophobicity / B-factor / pLDDT`, Build); **Ride** (Board, Pause/Resume, Restart, Overview, Camera menu `Cockpit / Chase / Overview`, Speed slider 0.2–3.5 step 0.05, a canvas progress bar with the cart's place, stop pins, click and drag to seek, the current residue and SS on its right); **Guided tour** button and the stop card (`Stop 02 / 05`, title, label, text, Back, Next, Ride ▶, Skip to <title>, Jump to <partner>, Finish tour) shown while a tour runs; **Contact map** check opening Task 13's window. Build runs in `vmdkit job start … -host FoldPark` with the toolbar ring showing progress; the window's controls are disabled while it runs. Changing the colour recolours without rebuilding; changing smoothing, loops or Return to start rebuilds on Build only. Space, R and Esc bound on `.foldpark`. Closing the window: `foldpark overview`, stop jobs, keep the track drawn.

- [ ] **Step 1: Write the failing test** `tests/t2/window.tcl` (in tclsh with Tk and stubs, and in VMD with a window): `window_registers_menu` (stubs' `vmd_install_extension` calls contain `Visualization/FoldPark`); `window_has_parts` (the widgets named above exist); `window_progress_click_seeks` (`progress_u` of the bar's middle is 0.5 within one pixel); `window_space_pauses` (`event generate .foldpark <space>` toggles `status` between riding and paused); `window_close_midride` (destroy during a ride: state not `riding`, views put back, no background error); `window_build_disables_controls` (while the job runs, Build is disabled).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `sh tests/run.sh` and `VMD=… sh tests/run.sh` → PASS.
- [ ] **Step 5:** Commit — "FoldPark window".

### Task 13: The contact map window

**Files:**
- Create: `P/lib/contactview.tcl` (package `foldpark::contactview`), `P/tests/t2/contactview.tcl`

**Interfaces:**
- Consumes: `contacts::map`, `contacts::partners`, `tour::sites`, player listeners.
- Produces: `::foldpark::contactview::show` / `hide`; toplevel `.foldpark_contacts`: a 384 × 384 canvas, the map as one Tk photo (`B` bins, each bin a square, filled bins in the theme's `ink`, the diagonal band visible), the current position as a gold circle radius 6.5 px on the diagonal, its partners as pink squares (`#fb71aa`, `max(6, min(10, unit))` px) at `(index + 0.5)·size/n`, a line under it: `ALA 23 · 3 contacts`, `1 contact`, or `Scenic return · outside the structure` on the lift; `Computing contacts…` while the map's job runs (`vmdkit job`); a click seeks to the clicked row's residue (`tour::sites` → `u`).

- [ ] **Step 1: Write the failing test** `tests/t2/contactview.tcl`: `contactview_line_counts` (at a residue with 3 partners the line reads `… · 3 contacts`); `contactview_lift_line`; `contactview_click_seeks` (a click at row k seeks to the `u` of residue k); `contactview_hidden_by_default` (`.foldpark_contacts` does not exist after `gui::show`).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** All suites, both runners → PASS; lint clean.
- [ ] **Step 5:** Commit — "Contact map window".

### Task 14: Docs, release check, a real ride

**Files:**
- Modify: `P/README.md` (install: add the folder to `auto_path` and `package require foldpark` in `~/.vmdrc`; open from Extensions → Visualization → FoldPark; the commands; what differs from the website: VMD's secondary structure, VMD's colour scale, no VR, audio, scenery, chromosomes yet), `P/CHANGELOG.md` (0.1.0), `P/docs/decisions/0002-reference-is-the-website.md` (the fixtures, how to remake them after the website changes)

- [ ] **Step 1:** `sh tests/run.sh` and `VMD=/Applications/VMD2.app/Contents/Resources/bin/vmd sh tests/run.sh`: every suite PASS, lint nothing. Also run the t1 suites in the user's `vmd` (`/Users/deb0054/software/VMD2.app/Contents/vmd2/bin/vmd`) and record the result in `CHANGELOG.md`.
- [ ] **Step 2:** In VMD with a window: load 1MBN, open FoldPark, Build, Board, switch cameras, ride a full lap, run the guided tour to the end, open the contact map, Overview. Save one picture per camera (`render snapshot`) to `docs/gallery/` and look at them: the rails sit on the cartoon, the cockpit faces along the track, the chase view shows the cart.
- [ ] **Step 3:** Commit — "Docs and 0.1.0".

## Self-review notes

- Spec coverage: track parity (Tasks 3–6), drawing and colours (8), ride and cameras (6, 9), contact map (10, 13), guided stops (10–12), scriptable command (11), menu (12), atoms/chains/SS calls (7), non-goals honoured (no chromosome branch, a single switch in Task 5), anti-goals (sandbox checks in every t1/t2 suite; jobs for build and map; parity fixtures).
- Tasks 3–6 depend on each other's exact names; Tasks 7–13 each consume the Interfaces blocks above.
