# RaceTrack for VMD Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A VMDKit plugin, `racetrack`, that unfolds a protein chain into a flat race stage with bumps, jumps at gaps, swaying flexible road and mutation gates, and lets the user drive a FoldPark car along it against the clock.

**Architecture:**
- **Pure Tcl modules.** These hold the game: the stage, the features, the physics and the keys. They are tested in tclsh 8.6, tclsh 9 and VMD (T0).
- **VMD modules.** These read the molecule (source), draw the road and the car (road), run the drive (drive) and add the window (gui). They are tested in VMD (T1) and in Tk (T2).
- **FoldPark's pieces.** vec, curve, carts and chain are copied in, renamed to `::racetrack::fp::`, by a tool, and a rules test checks the copy.

**Tech Stack:** Tcl 8.6/9, VMD 2.1.0a3, VMDKit 1.9.0 (`vendor/vmdkit`), VMDKit testkit.

**Spec:** `docs/superpowers/specs/2026-12-15-racetrack-design.md`

## Global Constraints

- **Repository and branch.** Repository `/Users/deb0054/work/vmd-plugin-projects/VMD-RaceTrack`. Build on branch `racetrack-v1`, never on `main`. Never push.
- **Commits.** Each commit ends with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- **Files.**
  - Never run `rm`, and never `git clean`.
  - Temporary files go in `/private/tmp/claude-502/s/118444374440/scratchpad`, and unwanted files are moved there with `mv`. (The test runner's own `fresh` step deletes its old verdict files: that is the runner's, not ours.)
- **VMDKit.**
  - VMDKit 1.9.0. `vendor/vmdkit` is never edited.
  - `vmdkit need RaceTrack 1.9`.
  - The kit's lint finds nothing: `tclsh8.6 vendor/vmdkit/tools/lint.tcl .`.
- **The window never calls `update`** (T-TK4); tests use `::plugintest::settle`.
- **Tests never touch the user's files.** `VMDKIT_HOME` stays inside `tests/out`.
- **The test VMD** is `/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd`. Never fall back to another.
  - Full run: `VMD=<that vmd> sh tests/run.sh`.
  - A suite alone: `VMD=<vmd> sh tests/run.sh <suite>`.
- **Command and errors.** The command is `racetrack`, an ensemble whose subcommands map to `::racetrack::cmd_<name>`. Errors are `{RACETRACK USAGE|VALUE|STATE}`.
- **Units.**
  - World unit m.
  - Drawn at `SCALE 1.65` m per Å: an Å coordinate is m / 1.65.
  - 12 m of road per residue.
- **Licence.** BSD 3-Clause, held by "the RaceTrack authors". The copied FoldPark files keep their notices. The README credits FoldPark (https://contessotolab.org/foldpark/, https://github.com/contessoto/Foldpark, MIT).

## Review Focus

1. **A chain with an insertion code, or residue numbers that go backward.** The stage, the gaps and the mutation lookup must all use list order, not numbers, for adjacency. Test: `stage_numbers_backward` in Task 3.
2. **A stage whose source molecule is deleted mid-drive.** The drive ends, the views come back, and there is no bgerror. Test in Task 9.
3. **Building again while driving.** The drive stops first, the views come back, and the run board is cleared. Test `command_rebuild_while_driving` in Task 10.
4. **A protein with HETATM residues and waters in its chain.** Only amino-acid residues are raced. The copied chain reader already leaves out ligands; Task 7 tests it on `1UBQ_GLU`.
5. **Huge chains (GFP and larger).** The build stays within seconds, and the tick within budget, because only the flexible stretches are redrawn. Measured in Task 12.

---

## File structure

| File | Package | Responsibility |
|---|---|---|
| `racetrack.tcl` | `racetrack` | the ensemble, specs, `cmd_*`, Rethrow |
| `lib/fp/*.tcl` | `racetrack::fp::vec`, `::curve`, `::carts`, `::chain` | FoldPark's copies; never edited |
| `lib/fp/FROM.json` | — | FoldPark commit + sha256 per copied file |
| `tools/foldpark_copy.tcl` | — | the copy tool |
| `lib/stage.tcl` | `racetrack::stage` | pure: placement, headings, centre line, heights, gaps, lookup |
| `lib/features.tcl` | `racetrack::features` | pure: flexibility, stretches, sway, mutations, gates |
| `lib/physics.tcl` | `racetrack::physics` | pure: the car step, flight, penalties, runs |
| `lib/keys.tcl` | `racetrack::keys` | pure: the held-key state machine |
| `lib/source.tcl` | `racetrack::source` | VMD: residues, frames and file name of a molecule's chain |
| `lib/road.tcl` | `racetrack::road` | VMD: the road and car molecules, drawing, sway redraw, car seat |
| `lib/drive.tcl` | `racetrack::drive` | VMD: the tick, cameras, views saved and restored |
| `lib/gui.tcl` | `racetrack::gui` | the window |
| `tests/residues.tcl` | — | test helper: residues from a PDB file without VMD |

**The data passed between modules.** Every residue is a dict with these keys:

- `name` (three letters), `num`, `ins`;
- `xyz` (Å);
- `ss` (HELIX, SHEET or LOOP);
- `b` (B-factor).

---

### Task 1: The plugin, its runner, and FoldPark's pieces copied

**Files:**
- Create (by the scaffold, copied in): every file the scaffold makes.
- Create: `tests/in_tk.tcl`, plus the t1/t2 loops in `tests/run.sh` (from FoldPark's `tests/run.sh` and `tests/in_tk.tcl`, renamed).
- Create: `tools/foldpark_copy.tcl`, `lib/fp/`, `LICENSE-FoldPark`, `LICENSE-three.js`, `lib/fp/LICENSE-FoldPark-for-VMD`.
- Create: `tests/residues.tcl`, `tests/data/` (FoldPark's six PDBs copied).
- Modify: `pkgIndex.tcl`, `tests/t0/rules.tcl`, `README.md`, `CHANGELOG.md`.
- Test: `tests/t0/rules.tcl`, `tests/t0/residues.tcl`.

**Interfaces:**
- Produces:
  - packages `racetrack::fp::vec 0.1.0`, `racetrack::fp::curve 0.1.0`, `racetrack::fp::carts 0.1.0`, `racetrack::fp::chain 0.1.0`;
  - `rtest::residues file ?chain?` → a list of residue dicts. Its `ss` comes from HELIX/SHEET records, else from `::racetrack::fp::chain::geometric_ss`.

- [ ] **Step 1: Branch, then scaffold.**
  1. `git switch -c racetrack-v1`.
  2. In VMDKit, run `tclsh8.6 tools/scaffold.tcl plugin RaceTrack -in <scratchpad>/scaf2 -tag v1.9.0 -title "Unfold a protein chain into a race stage and drive it against the clock."`.
  3. `cp -R` its contents (dotfiles too) into the repository.
  4. Run `sh tests/run.sh`.

  Expected: `ALL GREEN` or `GREEN, NOT COMPLETE` (no VMD given).

- [ ] **Step 2: The runner's tiers.** Add FoldPark's t1 and t2 loops, `in_tk`, and `in_vmd`'s fourth argument (`-dispdev "${4:-text}"`) to `tests/run.sh`. Copy `tests/in_tk.tcl`. Then run `VMD=<vmd> sh tests/run.sh`.

  Expected: green; the t0 suites run in tcl86, tcl9 and vmd.

- [ ] **Step 3: Write the failing rules test** in `tests/t0/rules.tcl`, named `copy_unedited`. For each file in `lib/fp/FROM.json`'s `files`, check that the sha256 of `lib/fp/<file>` equals the recorded one (use `vmdkit files sha256`, or what the kit offers; read the vmdkit skill). Also:
  - `FROM.json` records `commit` as 40 hex characters;
  - no copied `.tcl` file contains `foldpark::` or `FOLDPARK`.

  Run `sh tests/run.sh rules`. Expected: FAIL (there is no FROM.json).

- [ ] **Step 4: Write `tools/foldpark_copy.tcl <foldpark-folder>`.**
  - It copies `lib/vec.tcl`, `lib/curve.tcl`, `lib/carts.tcl` and `lib/chain.tcl` to `lib/fp/`, applying `string map` in this order:
    1. `::foldpark::` → `::racetrack::fp::`;
    2. `foldpark::` → `racetrack::fp::`;
    3. `FOLDPARK` → `RACETRACK`.
  - It copies `LICENSE` to `lib/fp/LICENSE-FoldPark-for-VMD`, and `LICENSE-FoldPark` and `LICENSE-three.js` to the repository's top folder.
  - It writes `FROM.json` with `{source, commit (git rev-parse HEAD in the FoldPark folder), copied (UTC time), files {name sha256}}`.
  - Then run it on `/Users/deb0054/work/vmd-plugin-projects/FoldPark/VMD-FoldPark` and add the four packages to `pkgIndex.tcl` above the VMDKit block.

  Expected: `sh tests/run.sh rules` PASS. `grep -c foldpark lib/fp/*.tcl` prints only comment and URL lines (the copied comments may name FoldPark; the test checks only `foldpark::` and `FOLDPARK`).

- [ ] **Step 5: Write the failing `tests/t0/residues.tcl`.**
  - 1UBQ chain A has 76 residues; residue 1 is MET; `num` runs 1..76.
  - The HELIX records give residues 23–34 `ss HELIX`, and residue 2 is SHEET.
  - 1UBQ_CA has 76 residues, with `ss` from `geometric_ss` (any of HELIX, SHEET or LOOP).
  - 1AOI chain A gives only protein residues.

  Run it. Expected: FAIL (no `rtest::residues`).

- [ ] **Step 6: Write `tests/residues.tcl`.**
  - It reads ATOM CA lines with altloc ' ' or 'A', the first of each `(chain, resSeq, iCode)`, and residue names among the 20 amino acids.
  - It reads `ss` from the HELIX (columns 22–25 and 34–37, chain at 20) and SHEET (chain 22, 23–26, 34–37) records.
  - If the file has neither, it uses `geometric_ss` (read its argument form in `lib/fp/chain.tcl`).
  - `b` is columns 61–66.

  Expected: PASS.

- [ ] **Step 7: Write the docs.**
  - README: what it is, the FoldPark credit (with both URLs and the MIT licence) for the cars and the chain reader, and "one drive or FoldPark ride at a time".
  - CHANGELOG: `0.1.0 (unreleased)`.
  - Run lint: `tclsh8.6 vendor/vmdkit/tools/lint.tcl .`. Expected: findings=0.
- [ ] **Step 8: Commit:** "RaceTrack: the plugin, its runner, and FoldPark's pieces copied".

---

### Task 2: The stage's layout (headings and centre line)

**Files:** Create `lib/stage.tcl`; Test `tests/t0/stage.tcl`.

**Interfaces:**
- Consumes: residue dicts (Task 1); `::racetrack::fp::vec::*`.
- Produces, in `::racetrack::stage`:
  - `placement xyzs` → `{origin ex ey ez}` (Å, unit vectors):
    - the principal axes of the α carbons;
    - `ex` is the largest axis, `ez` the smallest (up), and `ey = ez × ex`;
    - `origin = c + ez·(min((p−c)·ez) − 10) − ex·(GRID/SCALE)`, where c is the centroid.
  - `plane placement xyz` → `{u v w}` m: `(xyz−origin)·(ex,ey,ez)·SCALE`.
  - `to_world placement {x y z}` → Å.
  - `layout residues` → a stage dict, with keys:
    - `length` (m);
    - `xs ys ths ks` (one entry per metre, sample i at s=i, s from 0 at the grid's start): x, y, heading (rad, 0 = +x), signed curvature (1/m, + = left turn);
    - `res`: the residue index per sample, or −1 on the grid, run-off and gap sections;
    - `kind`: grid|road|ramp|break|runoff;
    - `rs`: a residue's centre s, by index;
    - `start`, `finish`, `gaps` (empty until Task 3), `notes` (dict, `mirrored N`).
  - `at stage s` → `{x y th k kind res}`, interpolated (s clamped to 0..length).
  - Constants: `SCALE 1.65`, `STEP 12.0`, `GRID 40.0`, `RUNOFF 80.0`, `TURN_MAX 45°`, `BASE_MAX 45°`, `WEAVE_A 3.0`, `WEAVE_L 43.2`, `RADIUS_MIN 14.0`, `HALF 3.3`.

- [ ] **Step 1: Write the failing tests in `tests/t0/stage.tcl`**, over all six structures (1AOI chain A):
  - `stage_far_apart`: for every pair of samples i, j with |i−j| > 40, the distance is ≥ 9.6. (Check with a grid hash of cell 10 m, not O(n²).)
  - `stage_radius`: max |k| ≤ 1/14.0.
  - `stage_base_heading` (the heading before the weave, from a `layout` debug key `bths`): within ±45°. `stage_heading`: `ths` within ±70°.
  - `stage_strands_straight`: on samples whose residue is SHEET (and not at a helix's edge), |k| < 1°/12 m.
  - `stage_helix_weave`, on 1MBN's longest helix: the lateral offset from the helix's base line has a peak-to-peak of 6.0 ± 0.5 m, and its number of weaves is round(L/43.2).
  - `stage_loop_sign`: on 1UBQ, for each LOOP residue r whose turn was not mirrored, the sign of the integrated heading change over its span equals the sign of the CA dihedral (r−1, r, r+1, r+2).
  - `stage_ends`: `start == 40`; `finish == length − 80`; `kind` is grid on [0,40) and runoff after the finish.
  - `stage_placement`: on 1UBQ, `ez` is the smallest axis (the variance along ez is the least); `plane` of the centroid has u = 40 ± 0.01 and v = 0; every atom has w ≥ 10·1.65 m.

  Run `sh tests/run.sh stage`. Expected: FAIL.

- [ ] **Step 2: Implement `placement`, `plane` and `to_world`.** The PCA is a 3×3 symmetric Jacobi (or the kit's, if `vmdkit` has one: look in the vmdkit skill first).

- [ ] **Step 3: Implement `layout`** with this algorithm (decided here; the spec leaves the spread to the builder):
  1. **Turn per residue r** (0-based, n residues):
     - It is 0 for r = 0 and r = n−1, for helix residues, and for residues beside a gap (Task 3; until then, none).
     - SHEET: 0.
     - LOOP: `bend = 180° − angle(CA r−1, r, r+1)`, then `t = min(bend/2, 45°)`, signed by the dihedral (r−1..r+2). At r = n−2, use the previous dihedral's sign.
  2. **Base heading.** h starts at 0. For each residue: if |h + t| > 45°, then t ← −t and `mirrored` += 1. The turn is spread evenly over the residue's 12 m.
  3. **Base path.** Integrate the base heading at 1 m steps: 40 m straight grid, then residues, then 80 m run-off.
  4. **Helix weave.** For each run of HELIX residues of road length L (≥ 12 m):
     - `n = max(1, round(L/43.2))`, `λ = L/n`, `a = min(3.0, λ²/592)`;
     - lateral offset `w(u) = a·(1 − cos(2πu/λ))`, for u from the run's start, to the left of the base line.
     - Ruling (to the ledger): the weave is one-sided, 0..2a, so that it starts and ends with zero offset and zero slope. Peak-to-peak 2a = 6 m, as "±3 m".
  5. **Final values.** `ths` and `ks` are central differences of the final points; s is resampled to stay at 1 m along the final path (the weave lengthens it slightly; resample by arc length).

- [ ] **Step 4: Implement `at`** (linear between ⌊s⌋ and ⌈s⌉). Run the tests. Expected: PASS on all six structures.
- [ ] **Step 5: Commit:** "Stage: the chain unfolded into a road".

---

### Task 3: Heights, gaps and ramps

**Files:** Modify `lib/stage.tcl`; Test `tests/t0/stage.tcl` (add).

**Interfaces:**
- Produces:
  - stage keys `hs` (base height per sample, m) and `gaps` (a list of dicts `{after r, missing n, ramp s0, lip s1, land s2, len L}`);
  - `burial residues` → a count per residue (α carbons within 10 Å, itself excluded);
  - `gap_after residues` → the indices r where residue r and r+1 are more than 4.2 Å apart;
  - `height stage s` → base height;
  - constants `BUMP 2.5`, `SLOPE 0.12`, `BREAK0 8.0`, `BREAK_PER 2.5`, `BREAK_MAX 24.0`, `RAMP 12.0`, `RAMP_DEG 6.0`.
- Ruling (to the ledger): `RAMP_DEG` is 6°, not the spec's starting 10°. At 10°, a car at 10 m/s clears 8.5 m and so the shortest break (8 m), which breaks the spec's test. At 6° it clears 6.2 m, and full throttle from the restart point clears 29.8 m (> 24). The spec lets the builder adjust the angle.

- [ ] **Step 1: Write the failing tests:**
  - `stage_bumps`: |hs| ≤ 2.5 everywhere, and |Δh| ≤ 0.12 per metre, except on ramps.
  - `stage_burial`: on 1UBQ, the mean hs at the 25% most buried residues' centres < the mean at the 25% least buried.
  - `stage_gap_found`: a 1UBQ with residues 10–12 dropped (list order) has one gap, `after` 8 (0-based: residue 9 is index 8), `missing 3`, and `len = 8 + 7.5 = 15.5`.
  - `stage_gap_missing_by_distance`: two residues numbered consecutively but 11.4 Å apart give `missing 2`.
  - `stage_gap_shape`: in the gap section, kind is ramp on [s0, s1) and break on [s1, s2); s1 − s0 = 12; height rises tan 6° per metre on the ramp; the road is straight (k = 0) through the section; the residues beside the gap have turn 0.
  - `stage_gap_cap`: 20 missing residues give len 24.
  - `stage_numbers_backward`: residues whose numbers go 5, 6, 3, 4 (a renumbered chain) with CA–CA 3.8 Å make no gap.
  - `stage_far_apart` and `stage_radius` still hold on the gapped 1UBQ.

  Expected: FAIL.

- [ ] **Step 2: Implement.**
  - **Heights.** Burial → percentiles p10, p90 → height `2.5 − 5·(b − p10)/(p90 − p10)`, clipped to ±2.5 (buried low). Smooth over 3 residues (mean of r−1, r, r+1). Interpolate along s between residue centres. Then enforce the slope by a forward pass and a backward pass, each clamping Δh to 0.12 per metre.
  - **Gaps.** Missing = number jump − 1 when the numbers are consecutive in order and the jump is > 1; else `round(d/3.8) − 1`, at least 0. Insert after residue r's span:
    - the ramp: 12 m straight, with height h_r + tan(6°)·u;
    - the break: L m straight, its height interpolated linearly from the lip to h_{r+1}.
    - In the heading pass, the turns of residues r and r+1 are 0.

  Expected: PASS, and the Task 2 tests still pass.

- [ ] **Step 3: Commit:** "Stage: bumps from burial, jumps at gaps".

---

### Task 4: Flexibility, sway and mutations

**Files:** Create `lib/features.tcl`; Test `tests/t0/features.tcl`.

**Interfaces:**
- Consumes: residue dicts; the stage (`rs`, `res`); `::racetrack::fp::chain::hydro resName`.
- Produces, in `::racetrack::features`:
  - `auto_source frames filename` → `trajectory | plddt | bfactor`:
    - frames > 1 → trajectory;
    - else plddt if the file's tail starts `AF-`, or contains (case ignored) alphafold, colabfold, esmfold, boltz, chai, `_unrelaxed_`, `_relaxed_` or `ranked_`;
    - else bfactor.
  - `flex values source` → f per residue (0..1), smoothed over 3. Sources:
    - `bfactor` and `trajectory`: values are B or RMSF, normalised (v − median)/(p90 − median), clipped; if p90 == median, all 0.
    - `plddt`: (80 − v)/40, clipped.
    - `none`: zeros.
  - `stretches f` → `{{first last} …}`: runs of 2 or more residues with f ≥ 0.4.
  - `rmsf frames` (a list of frames, each a list of xyz Å, already fitted) → a list.
  - `displacements frames up` → per frame, per residue: ((p − mean)·up)·SCALE, clipped to ±2.5 m.
  - `sway stage f t ?disp?` → a dict sample-index → height offset, for the stretches' samples only:
    - with no disp: `1.5·f_r·sin(2π·t/2 − 0.5·r_frac)`, where r_frac is the fractional residue index at the sample;
    - with disp: frame `floor(t·8) mod nframes`, residue values interpolated along s.
  - `grip f_r` → `1 − 0.6·f_r`.
  - `mutations text residues` → a list of dicts `{label wt num mut index lane d}`; lane is left|centre|right, and d is −2.2|0|2.2.
  - `gates mutations stage` → a list of dicts `{label s d state}` (state `open`), with s = the residue's centre.

- [ ] **Step 1: Write the failing tests:**
  - `flex_auto`:
    - (5 frames, x.pdb) → trajectory;
    - (1, AF-P12345-F1-model_v4.pdb) → plddt;
    - (1, `fold_boltz_model_0.cif`) → plddt;
    - (1, 1UBQ.pdb) → bfactor;
    - (1, `Chairs.pdb`) → plddt (documented: a name containing "chai"; the test pins the rule as written).
  - `flex_bfactor`: values {10 10 10 10 30 50} → median 10, p90 50 (nearest-rank) → raw {0 0 0 0 0.5 1}, then smoothed over 3.
  - `flex_equal`: all-equal B → all 0, and no stretches (1MBN's case).
  - `flex_plddt`: {90 80 60 40} → {0 0 0.5 1} before smoothing.
  - `flex_stretches`: f {0 .5 .5 0 .9 0 .4 .4 .4} → {{1 2} {6 8}}.
  - `rmsf_known`: 2 frames, one residue at x = 0 and 2 → rmsf 1.0.
  - `sway_only_stretches`: no key outside the stretches; at t = 0.5 the amplitude ≤ 1.5·f.
  - `sway_trajectory`: displacement frame k is used at t = k/8 (mod n).
  - `mut_parse`: "K48R, A28V" on 1UBQ → two, labels K48R and A28V, index 47 and 27.
  - `mut_refuse`, each `{RACETRACK VALUE}` with its message:
    - "X48R" → "X is not an amino acid";
    - "A48R" → "48 is LYS (K), not A";
    - "K999R" → "999 is not in the chain";
    - "K48R K48A" → "48 is given twice".
  - `mut_lane`, on Kyte–Doolittle: K→I (−3.9→4.5) left; I→K right; K→R (−3.9→−4.5) centre.
  - `gates_at_residues`: the gate's s == `rs` of the residue, and its kind is road.

  Expected: FAIL.

- [ ] **Step 2: Implement.** Use a one-letter ↔ three-letter table for the 20 amino acids.
- [ ] **Step 3: Run.** Expected: PASS. **Commit:** "Features: flexibility, sway, mutation gates".

---

### Task 5: The car's physics and the runs

**Files:** Create `lib/physics.tcl`; Test `tests/t0/physics.tcl`.

**Interfaces:**
- Consumes: the stage (`at`, `height`, `gaps`, `start`, `finish`, `length`); f per residue, through a grip callback.
- Produces, in `::racetrack::physics`:
  - `new stage` → a car dict: `{s 30 d 0 v 0 u 0 air 0 z 0 vz 0 clock 0 started 0 penalty 0 bonus 0 finished 0 gates {} events {}}`. The car starts at s 30, on the grid, 10 m before the start line.
  - `step car input stage dt gripcmd` → a car dict:
    - `input` is a dict `{throttle 0|1 brake 0|1 steer -1|0|1}`, with steer −1 = left;
    - `gripcmd` is a command prefix called with s, returning the grip factor;
    - the `events` of the dict returned list this step's events: `{off}`, `{fall}`, `{jump}`, `{land}`, `{gate label through|missed}`, `{finish time}`.
  - `time car` → `clock + penalty − bonus`.
  - `restart_s stage s` → `max(0, ramp_s0 − 60)` for the gap in which s fell.
  - Constants: `DT_MAX 0.05`, `VMAX 32`, `THROTTLE 7`, `BRAKE 14`, `ROLL 1.2`, `STEER 5`, `STEER_FULL 12`, `GRIP 9`, `SLIDE_DECAY 0.5`, `OFF 3.6`, `G 9.8`, `PENALTY 2`, `GATE_BONUS 1`, `GATE_MISS 2`, `GATE_HALF 1.3`.
- **The rules, in this order per step** (dt clamped to 0.05):
  1. `started` becomes 1 at the first throttle. The clock runs while started and not finished.
  2. **In the air:**
     - s += v·cos θ·dt, z += vz·dt, vz −= G·dt (θ = RAMP_DEG at take-off; the horizontal speed is v·cos θ, kept).
     - If s ≥ land and z ≤ height(s): land (z = height, air 0, v kept), event land.
     - If s < land and z < height(land) − 0.5: fall → s = restart_s, v = u = d = 0, penalty += 2, event fall.
  3. **On the ground:**
     - a = 7·throttle − 14·brake − 1.2·(1 − throttle); v = clamp(v + a·dt, 0, 32).
     - Grip g = 9·grip(s). Demand q = v²·k(s). If |q| > g: u += (|q| − g)·(−sign k)·dt. The outward side of a left turn is right, which is +d.
     - u ·= exp(−0.5·dt).
     - d += (steer·5·min(v, 12)/12 + u)·dt.
     - s += v·dt; z = height(s).
     - Crossing a lip (s0 < lip ≤ s): air = 1, vz = v·sin θ, event jump.
     - |d| > 3.6: d = u = v = 0, penalty += 2, event off.
  4. **Gates:** each gate crossed (s_prev < gate.s ≤ s), not yet judged: through if |d − gate.d| ≤ 1.3 (bonus += 1), else missed (penalty += 2).
  5. **Finish:** crossing `finish` → finished = 1, event `{finish [time car]}`. After the finish, throttle is ignored and the car rolls. At `length`, v = 0.

- [ ] **Step 1: Write the failing tests** (on a synthetic straight stage made by a helper, `straight_stage L ?gaps?`, plus 1UBQ):
  - `phys_throttle`: from rest, 1 s of throttle in 0.01 s steps → v = 7 ± 0.05; capped at 32.
  - `phys_brake_roll`: v 20, 1 s of brake → 6; 1 s coasting → 18.8.
  - `phys_steer_scaled`: v = 0 → d unchanged; v = 12, steer right 0.5 s → d = 2.5.
  - `phys_slide`: on a constant-curvature stage (radius 14), v held at 20 by throttle → |u| > 0 and d grows outward; at v = 10 (q = 7.1 < 9), u stays 0.
  - `phys_slip_flex`: grip 0.4 at v = 10 on radius 14 → u ≠ 0.
  - `phys_off`: d = 3.5, steer right → event off, penalty 2, d 0, v 0.
  - `phys_jump_made`: full throttle from `restart_s` of a 24 m break → event jump, then land, no fall.
  - `phys_jump_missed`: arriving at the lip at 10 m/s (set v and s, then steps without throttle on the ramp) over an 8 m break → fall, s == restart_s, penalty 2.
  - `phys_gates`: d at the gate's d → through, bonus 1; d off by 2 → missed, penalty 2; each judged once.
  - `phys_run_time`: with 2 s of penalties and 1 s of bonus, `time` = clock + 1; the clock doesn't run before the first throttle.
  - `phys_finish`: crossing the finish gives an event with the time; afterwards throttle does nothing; v = 0 at `length`.
  - `phys_dt_clamped`: step with dt 1.0 moves as with 0.05.

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run.** Expected: PASS. **Commit:** "Physics: drive, slide, jump, gates, runs".

---

### Task 6: Held keys

**Files:** Create `lib/keys.tcl`; Test `tests/t0/keys.tcl`.

**Interfaces:**
- Produces, in `::racetrack::keys`:
  - `new` → a state;
  - `press state keysym ms` → a state;
  - `release state keysym ms` → a state;
  - `held state ms` → a sorted list of actions held;
  - `input state ms` → `{throttle brake steer}`, as Task 5 takes it;
  - `blur state` → a state with nothing held.
  - The map: `Up w W` → throttle; `Down s S` → brake; `Left a A` → left; `Right d D` → right. Other keysyms are ignored.
  - `REPEAT_MS 30`: a release is pending for 30 ms; a press of the same action within that time cancels it (X11 auto-repeat). A press while already held changes nothing (Aqua).

- [ ] **Step 1: Write the failing tests:**
  - `keys_hold`: press Up at 0 → held throttle at 10 and at 500.
  - `keys_x11_repeat`: press 0, release 100, press 110 → held at 120; release 300 → still held at 320, not held at 331.
  - `keys_aqua_repeat`: presses at 0, 40, 80 and a release at 100 → not held at 131.
  - `keys_both_steer`: Left and Right held → steer 0.
  - `keys_blur`.
  - `keys_wasd`: `w` → throttle.
  - `keys_unknown`: `x` ignored.

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run.** Expected: PASS. **Commit:** "Keys: held keys through auto-repeat".

---

### Task 7: Reading the source molecule (VMD)

**Files:** Create `lib/source.tcl`; Test `tests/t1/source.tcl`.

**Interfaces:**
- Consumes: `::racetrack::fp::chain::structure_of` and `pieces`; `::racetrack::features::rmsf`, `displacements`; `::racetrack::stage::placement`.
- Produces, in `::racetrack::source`:
  - `read m piece` → `{residues {…} file <filename tail> frames N placement {…} label "<m>:<piece label>"}`.
    - Residues come in the chosen piece's order, protein only.
    - It refuses `{RACETRACK VALUE}` for: a nucleic piece ("races proteins only"), under 8 residues, a molecule of RaceTrack's own, or no coordinates (FoldPark's `Molid` checks, ported).
  - `frames m residues` → a list of frames of α-carbon xyz, each fitted to frame 0 with `measure fit` (the selection made and deleted in the same proc, `vmdkit vmd sel` if the kit offers a borrowing form).

- [ ] **Step 1: Write the failing T1 tests:**
  - `source_1ubq`: 76 residues, `ss` has HELIX and SHEET, `frames 1`, and the file is `1UBQ.pdb`.
  - `source_ligand`: on 1UBQ_GLU (made as in FoldPark's chain_vmd test: copy that helper), still 76.
  - `source_refusals`: a nucleic piece of 1AOI → VALUE; 1UBQ with only 6 residues (made with `mol fromsels`) → VALUE; a molecule with no frames → VALUE.
  - `source_frames`: a 1UBQ given 3 frames by `animate dup` and a moved residue 10 (frame 2 moved by 2 Å along x) → `frames` gives 3 frames, and features::rmsf at residue 9 > 0.5.
  - `source_kept`: the top molecule and every view are unchanged (VMDKit sandbox `check … -changes`).

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run** `VMD=<vmd> sh tests/run.sh source`. Expected: PASS. **Commit:** "Source: a chain's residues and frames from VMD".

---

### Task 8: Drawing the road and the car (VMD), and `racetrack build`

**Files:**
- Create: `lib/road.tcl`.
- Modify: `racetrack.tcl` (`build`, `pieces`, `clear`, `version`), `docs/commands.md`.
- Test: `tests/t1/road.tcl`, `tests/t0/racetrack.tcl` (the pages).

**Interfaces:**
- Consumes: the stage, the features, and the source's placement; `::racetrack::fp::carts::parts`.
- Produces, in `::racetrack::road`:
  - `draw stage placement opts` → the road's molid. It is owned via `vmdkit vmd own … -host RaceTrack` and named "RaceTrack road <label>". One overlay item group each: `surface`, `lanes`, `kerbs`, `ends`, `ramps`, `ground`, `markers`, `gate<k>`, `flex<k>`. `opts` is a dict of `color ss|flex`, `f` and `stretches`.
  - `redraw_flex road stage placement sway` replaces the `flex<k>` groups only.
  - `gate road k state` redraws `gate<k>` (open: white, through: green, missed: red).
  - `car name` draws the car molecule (owned, "RaceTrack car"), once per name, porting FoldPark's `scene::cars`/`CarItems`.
  - `seat frame` places it (port of `seat_car`, with a comment naming FoldPark `lib/scene.tcl` `seat_car`).
  - `follow m` (port of `scene::follow`/`SameView`).
  - `clear` deletes the owned molecules.
- **What a build does.** `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-layout stage?`:
  - read the source;
  - lay out the stage;
  - compute the flexibility and the gates;
  - draw;
  - return the road molid.
  - `-layout` accepts `stage` only (spec `choice`).
  - The state is kept in `::racetrack::State` (a dict: stage, placement, features, gates, source molid, label, flex source).
- Ruling (to the ledger): `ss` colours the road with the VMD colour ids FoldPark's rails use for Structure (read them from FoldPark `lib/colors.tcl`). The surface is drawn as triangle strips per secondary-structure run, coloured by `graphics color`.

- [ ] **Step 1: Write the failing T1 tests:**
  - `road_build_one_molecule`: after `racetrack build -mol $ubq`, `vmdkit vmd owned` lists one RaceTrack molecule (the road); the top molecule and views are kept; the VMDKit sandbox shows no other change.
  - `road_rebuild_reuses`: the same molid on a second build.
  - `road_gap_ramp`: on the gapped 1UBQ, the `ramps` group is not empty.
  - `road_gates`: `-mutations "K48R I23K"` gives groups `gate0` and `gate1`; `-mutations "A48R"` → `{RACETRACK VALUE}` and no molecule made.
  - `road_redraw_flex_only`: counting graphics ids before and after `redraw_flex` → the ids outside `flex*` are unchanged.
  - `road_clear`: `racetrack clear` leaves VMD as found (sandbox).
  - `road_car`: `car comet` makes the car molecule; seating it at a frame keeps the other molecules' views.
  - T0 pages: `vmdkit lint pages ::racetrack docs/commands.md racetrack` passes for build, pieces, clear and version.

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run.** Expected: PASS, lint findings=0. **Commit:** "Road: the stage drawn in VMD; racetrack build".

---

### Task 9: Driving (VMD)

**Files:**
- Create: `lib/drive.tcl`.
- Modify: `racetrack.tcl` (`drive`, `pause`, `stop`, `reset`, `camera`, `car`, `runs`, `status`, `input`), `docs/commands.md`.
- Test: `tests/t1/drive.tcl`.

**Interfaces:**
- Consumes: Tasks 4, 5, 6 and 8.
- Produces, in `::racetrack::drive`:
  - `start`, `pause`, `stop`, `reset`;
  - `step dt`: one tick by hand, for tests;
  - `camera mode` (chase|cockpit|overview);
  - `car name`;
  - `runs` → `{last {…} best t}`;
  - `status` → a dict `{state idle|driving|paused|stopped s d v time camera car flex mutations}`;
  - `input action on|off` (sets the held actions directly; the window's key machine feeds the same).
  - The tick is `after 16`; each tick is `step` with the measured dt. A failing tick logs "RaceTrack: …" and stops (port of FoldPark's `Beat`).
- **The views.**
  - Saved at start (port of `player::SavedDisplay`) and put back on stop, Esc, window close, clear, and when the source or road molecule is deleted (a `vmd_trajectory`/`molecule` trace via `vmdkit vmd listen`, if the kit offers it; else check at each tick).
  - Each tick sets the pose (port of `player::View`), in perspective, with a near clip that sees the car and a far clip of at least 400 m.
- **The cameras.**
  - chase: 7 m behind, 2.8 m above, looking 6 m ahead, smoothed (port of FoldPark's chase smoothing);
  - cockpit: at the driver's eye (FoldPark's cockpit offset);
  - overview: the views are not touched.
- **FoldPark.** `start` ends a FoldPark ride first: if `::foldpark` exists and `[dict get [foldpark status] state]` is riding or paused, call `foldpark overview`. Read FoldPark's `foldpark status` keys before coding; this ends its ride and puts the view back.

- [ ] **Step 1: Write the failing T1 tests:**
  - `drive_views_back`: build, start, 30 steps of 0.016 with throttle on, stop → every molecule's view, projection and clips are as before (compare `molinfo … get {center_matrix rotate_matrix scale_matrix global_matrix}`, `display projection`, `display nearclip`/`farclip`).
  - `drive_moves`: after 2 s of throttle steps, status v ≈ 14 and s ≈ 30 + 14.
  - `drive_run_recorded`: set the car near the finish (an internal `set_car` helper for tests), throttle → `runs` has one, and best == last.
  - `drive_source_deleted`: deleting the source mid-drive → state stopped, views back, and no bgerror (a test `bgerror` hook counts them).
  - `drive_sway_ticks`: on 1UBQ with a fake B-factor stretch (set `beta` on residues 8–12 before the build), a step changes only the flex groups.
  - `drive_foldpark_first`: with FoldPark on auto_path (its folder), `foldpark build`, `foldpark ride`, then `racetrack drive` → FoldPark's state is not riding, and RaceTrack's is driving. Skip (`testkit skip`) if the FoldPark folder is absent.
  - `drive_camera_overview`: views untouched while driving in overview.

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run.** Expected: PASS. **Commit:** "Drive: the tick, cameras, views kept".

---

### Task 10: The commands, complete

**Files:** Modify `racetrack.tcl`, `docs/commands.md`; Test `tests/t1/command.tcl`, `tests/t0/racetrack.tcl`.

**Interfaces:** the spec's command table, exactly. Each command has its section headed by the call.

- [ ] **Step 1: Write the failing tests:**
  - `command_usage`: wrong arguments → `{RACETRACK USAGE}` for each command.
  - `command_state`: `drive` with no stage → `{RACETRACK STATE}` "build a stage first".
  - `command_camera_bad`: → VALUE.
  - `command_car_list`: `racetrack car` with no argument returns the current car; a bad name → VALUE, naming the five.
  - `command_rebuild_while_driving`: build again while driving → the drive stops first, the views come back, runs are cleared, and the state is idle.
  - `command_status_flex`: the flex source used is reported (`bfactor` for 1UBQ).
  - `command_input`: `racetrack input` with no argument lists the held actions; `input throttle on` then a step moves the car.
  - pages lint for every command.

  Expected: FAIL where a command is missing.

- [ ] **Step 2: Implement. Step 3: Run.** Expected: PASS. **Commit:** "Commands: the whole set, documented".

---

### Task 11: The window

**Files:**
- Create: `lib/gui.tcl`.
- Modify: `racetrack.tcl` (`gui`), `pkgIndex.tcl`, and the VMD menu registration (as FoldPark's `foldpark.tcl` does it: `vmd_install_extension racetrack racetrack_tk "Visualization/RaceTrack"`, guarded).
- Test: `tests/t2/window.tcl`.

**Interfaces:**
- Consumes: Task 10's commands only. The window calls `racetrack …`, never the modules' procedures, except `keys::*` for its key handling.
- Produces: `::racetrack::gui::open` → the toplevel path, `.racetrack`.
- **The parts:**
  - **Stage**: Molecule, Chain, Flexibility, Mutations, Colour, Build. The build runs as a VMDKit job, as FoldPark's window does.
  - **Drive**: Drive/Pause, New run, Stop, Camera, Car.
  - **Run board**: This run, Last, Best, Speed, Flexibility used.
  - **A keys line** and the note "Keys work while this window is in front."
- **The bindings:**
  - `<KeyPress>` and `<KeyRelease>` on the toplevel feed `keys::press` and `release` with `[clock milliseconds]`.
  - `<FocusOut>` → blur.
  - A 16 ms poll pushes `keys::input` to `racetrack input`.
  - Space, c, r and Escape act on KeyPress, ignored while already held.
  - Drive gives the window focus.
- **Following the console:** traces on the drive's camera and car variables update the menus.

- [ ] **Step 1: Write the failing T2 tests:**
  - `window_parts`: the widgets exist.
  - `window_keys`: `event generate .racetrack <KeyPress-Up>`, settle 50 → `racetrack input` lists throttle; KeyRelease, settle 50 → empty.
  - `window_x11_repeat`: release and press 10 ms apart → still held.
  - `window_drive_buttons`: Drive, Pause and Stop invoke and the status follows.
  - `window_board`: after a run driven by `racetrack input` and steps, the board shows Last and Best.
  - `window_close_mid_drive`: destroying the window during a drive → the views are back, with no bgerror.
  - `window_follows_console`: `racetrack camera cockpit` → the menu shows Cockpit.
  - (In tclsh, VMD's commands come from the kit's stubs, as in FoldPark's window suite: copy its setup.)

  Expected: FAIL.

- [ ] **Step 2: Implement. Step 3: Run** `VMD=<vmd> sh tests/run.sh window`. Expected: PASS in tk86, tk9 and t2. **Commit:** "Window: build, drive, the run board".

---

### Task 12: Budget, coexistence and finish

**Files:** Modify `README.md`, `CHANGELOG.md`, `docs/commands.md`; Test `tests/t1/budget.tcl`, `tests/t1/together.tcl`.

- [ ] **Step 1: Write the tests:**
  - `budget_tick`: on 1UBQ with a sway stretch, the mean `time {racetrack::drive::step 0.016}` over 120 steps is reported with `testkit note`, and must be ≤ 6000 µs. On 1EMA the build time is noted, and must be ≤ 10 s.
  - `together_procs`: load FoldPark and RaceTrack in one VMD → no procedure of `::foldpark` is redefined by RaceTrack (compare `info body` before and after loading), and both `build`.
- [ ] **Step 2: Run the full suite:** `VMD=<vmd> sh tests/run.sh` and the lint. Expected: green, findings=0.
- [ ] **Step 3: Play it.** Open VMD with a window, load 1UBQ, run `racetrack gui`, build, drive one run. Take a snapshot (`render snapshot` into the scratchpad) of the chase camera and look at it. Tune the numbers if it plays badly; each change goes to the CHANGELOG with its reason.
- [ ] **Step 4: Commit:** "RaceTrack 0.1.0: measured, documented".
