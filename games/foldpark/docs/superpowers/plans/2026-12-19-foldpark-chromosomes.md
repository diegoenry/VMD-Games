# Chromosome Rides Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** FoldPark opens `.ndb` chromosome models and rides them, and bead models already in VMD, as the website does.

**Architecture:** A new module, `lib/chromosome.tcl`, turns an `.ndb` file or a bead molecule into the structure dict the track builder already takes, with `isChromosome 1` and a `scale`. The website's chromosome branches are ported at the places the protein code already stands. What is drawn is sized by the track's `scale`; the user's coordinates are never changed.

**Tech Stack:** Tcl 8.6/9, VMDKit 1.9.0, VMD 2.1a1; Node 22 and the Foldpark web app (`W` below) for fixtures only.

**Spec:** `games/foldpark/docs/superpowers/specs/2026-12-19-foldpark-chromosomes-design.md`

Paths are from `games/foldpark/` unless they begin with `shared/` or `tests/data/` (the repository's). `W` is `FoldPark/Foldpark`, beside the repository. Tests run from the repository's folder.

## Global Constraints

- Commit only if the owner has allowed commits for this plan; never push. Otherwise leave each task's work uncommitted and skip its commit step.
- `vendor/` and `shared/foldpark/chain.tcl` are not changed. `W` is read, never changed.
- Pure Tcl; no window calls `update`; builds run in the window's job with progress.
- Every existing fixture and protein test passes unchanged, but for the two that assert "planned for a later version" (named in Tasks 2 and 5).
- No data from the Nucleome Data Bank in the repository: test models are synthetic.
- The user's molecule, coordinates, VMD colours, materials and settings are left as they are.
- A bead has resname `CHR`; compartment in `name` and `type`; bead number in `resid`; bp start and end in `beta` and `occupancy`; nm × 10 = Å; the chromosome in `segname`.
- A piece is 4 or more consecutive beads. Display bead spacing 3.8. Contact cutoff 2 × the median spacing.
- Colours: A1 red, A2 orange, B1 cyan, B2 blue, B3 violet, B4 mauve, A red, B blue, other gray, lift silver. `A` or `B` with another number takes A's or B's.
- Errors have code `{FOLDPARK VALUE}`, `{FOLDPARK USAGE}` or `{FOLDPARK STATE}`.
- Each new Tcl file begins with FoldPark's credit and `LICENSE-FoldPark`, as `lib/tour.tcl` does.

## Review Focus

- **A file that is not a chromosome model** (a PDB file renamed, an empty file): refused with a message naming the file, no molecule left behind. Task 5.
- **Beads all at one point**, so that the median spacing is 0: refused as having no track, not a division by zero. Task 1.
- **The owner's reader's molecule**: types empty, segname `replica`, every bead in chain `A`: one piece, all NA, rides. Task 5.
- **A protein built after a chromosome, or the reverse**: the colour mode and smoothing kept from the last one must not refuse the build. Tasks 5 and 7.
- **A trajectory moved to another frame**: the build reads the frame shown, not the first. Task 5.

## Files

| File | Responsibility |
|---|---|
| `lib/chromosome.tcl` (new) | `.ndb` text to beads; beads to runs; bead molecules; compartments and bp labels |
| `lib/track.tcl` | chromosome control points, sampling, scale |
| `lib/ride.tcl` | the chromosome's seat |
| `lib/contacts.tcl`, `lib/tour.tcl`, `lib/colors.tcl` | cutoff, stops and labels, compartment mode |
| `lib/scene.tcl`, `lib/scenery.tcl`, `lib/player.tcl` | sizes by scale, compartment rails, labels |
| `foldpark.tcl`, `lib/gui.tcl`, `lib/contactview.tcl` | `foldpark open`, the button, texts |
| `tools/reference_chromosomes.mjs` (new) | synthetic models and the website's answers for them |
| `tests/t0/chromosome.tcl`, `tests/t1/chromosome.tcl` (new) | the tests of the above |

---

### Task 1: Reading `.ndb` text, and the reference fixtures

**Files:**
- Create: `lib/chromosome.tcl`, `tools/reference_chromosomes.mjs`, `tests/t0/chromosome.tcl`
- Create (written by the tool): `tests/data/synthetic_{walk,short,loop,split}.ndb`, `tests/fixtures/chrom_*.json`
- Modify: `pkgIndex.tcl`, `tests/fixtures.tcl`, `tools/README.md`

**Interfaces:**
- Produces, in `::foldpark::chromosome::`
  - `parse text ?file?` → `{title T polymers {name {BEAD …} …}}`; a BEAD is `{resSeq type x y z startBp endBp}`, bp `""` when absent, coordinates as in the file, a chain's break an empty BEAD `{}`
  - `compartment type` → the label (`0`–`6` → A1 A2 B1 B2 B3 B4 NA; `""` → NA; else itself)
  - `structure polymers` → `{center {x y z} scale s chains {CHAIN …}}`. CHAIN as `chain.tcl` makes it, `isNucleic 0 isChromosome 1`, key `{chromosome <label>}`; its residues `{resName <compartment> resSeq iCode "" x y z ss CHROMATIN bFactor 0.0 index startBp endBp}`, in the coordinates given
- Produces, in the tests: `::fptest::chromosomes` → fixture names; `::fptest::chromosome name` → the structure parsed from that fixture's `.ndb`

- [ ] **Step 1: Write `tools/reference_chromosomes.mjs`**, taking `--web` as `reference_tracks.mjs` does and reusing its method (patched copy of `coasterMath.js`, `'three'` redirected, `'./contactMapMath.js'` resolved). It writes four models from its own seeded `rand`:
  - `walk`: `chr1`, 320 beads of 50 kb from bp 1, step about 1 nm, compartments in blocks of 11 to 40 cycling A1 B1 A2 B3 NA B2 B4; beads 201–210 missing, so two pieces
  - `short`: 6 beads, no bp, types `0`–`5`
  - `loop`: 40 beads, the last where the first is
  - `split`: 60 beads in OpenMiChroM's fixed columns, chain written `A   1`

  For `walk` and `loop`, smoothing 0, 0.62 and 0.90, each closed and open; for `short` and `split`, 0.90 closed. Each fixture holds what `case_*.json` holds (input without residues, control, track, probes, seat, poses, physics, cruise, `colors.rainbow`, contacts, stops), and also `parsed` (id, and per bead `[resSeq, compartment, startBp, endBp]`), `scale` (3.8 ÷ the median spacing of the file), `nativeEndU`, and `compartment` per strided sample.

- [ ] **Step 2: Run it.** `node tools/reference_chromosomes.mjs --web W`. Expected: 14 fixtures, each line with its M and stops; `git -C W status -s` empty.

- [ ] **Step 3: Write the failing tests** in `tests/t0/chromosome.tcl`:

```tcl
foreach c [::fptest::chromosomes] {
    set s [::fptest::chromosome $c]
    set ref [::fptest::json chrom_$c.json]
    testkit same ${c}_pieces [lmap h [dict get $s chains] {dict get $h id}] [lmap p [dict get $ref parsed] {dict get $p id}]
    testkit near ${c}_scale [expr {[dict get $s scale] / [dict get $ref scale]}] 1.0 1e-9
}
set C ::foldpark::chromosome
testkit same types [lmap t {0 6 A1 {} B2} {${C}::compartment $t}] {A1 NA A1 NA B2}
testkit err malformed {${C}::parse "CHROM  1 A1 X\n" bad.ndb} "bad.ndb: line 1: *" {FOLDPARK VALUE*}
testkit err not_ndb {${C}::parse "ATOM      1  CA  ALA A   1\n" a.ndb} "a.ndb: no CHROM records*" {FOLDPARK VALUE*}
set same [lrepeat 5 {resSeq 1 type A1 x 1 y 1 z 1 startBp {} endBp {}}]
set k 0; set same [lmap b $same {dict set b resSeq [incr k]; set b}]
testkit err one_point {${C}::structure [list chr1 $same]} "*no track to ride*" {FOLDPARK VALUE*}
testkit same crlf [${C}::parse [string map {\n \r\n} $walkText]] [${C}::parse $walkText]
testkit same first_model_only [${C}::parse "$walkText\nMODEL 2\n$walkText"] [${C}::parse $walkText]
```

  and, for `walk`, each bead's `[resSeq, compartment, startBp, endBp]` the same as `parsed`.

- [ ] **Step 4: Run to see it fail.** `sh tests/run.sh foldpark chromosome`. Expected: RED, `foldpark::chromosome` not found.

- [ ] **Step 5: Implement** `parse`, `compartment`, `structure` from `W/src/chromosome.js` (`parseNDBText`, `finishStructure`, `makeBead`), the center the mean of the kept beads. Coordinates are not scaled or moved: `center` and `scale` carry it. Runs shorter than 4, or with no distance above 0, are dropped. Add the package line.

- [ ] **Step 6: Run to see it pass**, in both Tcls: `GREEN, NOT COMPLETE` (no VMD).

- [ ] **Step 7: Commit** "FoldPark reads chromosome models in NDB text".

### Task 2: The track

**Files:**
- Modify: `lib/track.tcl` (`world`, `build`, `sample`, `to_angstrom`)
- Test: `tests/t0/chromosome.tcl`, `tests/t0/track.tcl`

**Interfaces:**
- Consumes: the structure of Task 1
- Produces, in `::foldpark::track::`
  - `chromosome_points rawPoints smoothing ?progress?` → `{controlPoints … ctrlMeta …}`
  - `unit track` → the structure's Å in one ride Å: 1 ÷ scale, 1.0 for a protein
  - the track dict gains `scale`; a chromosome's also `nativeEndU`, `genomicKnots` and `curve`
  - `sample` gives the bead under the cart, `meta` with `resIdx`, `resFloat`, `isLift`, `ss` CHROMATIN or LIFT

- [ ] **Step 1: Write the failing tests.** For each chromosome fixture, the assertions and tolerances `tests/t0/track.tcl` makes of `case_*.json` (M, length, ds, points, tangents, normals, resIdx, isLift, bend speeds, probes), plus control count and points, and `nativeEndU` within 1e-9. Then:

```tcl
testkit near to_angstrom_first [::fptest::maxdiff [list [${T}::to_angstrom $t [lindex [dict get $t rawPoints] 0]]] [list $firstBeadXYZ]] 0 1e-6
testkit same protein_unit [${T}::unit $proteinTrack] 1.0
```

  In `tests/t0/track.tcl`, remove `chromosome_refused` and the lines that make `chrom`.

- [ ] **Step 2: Run to see it fail.** `sh tests/run.sh foldpark chromosome track`. Expected: "chromosome rides are planned".

- [ ] **Step 3: Implement** from `W/src/coasterMath.js`: `buildChromosomeControlPoints`; in `buildCoasterTrack` the divisions, `nativeEndU`, `numSamples` (`min(16384, max(320, ceil(2.2·length), 3·nRes))`) and the lift rule; in `sampleTrackAtU` the `genomicKnots` branch. `keepSpan` recurses 28 deep at most. `round_corners` is called with radius 4.8 and shift 1.28 bead steps. World coordinates are `(r − center) · WORLD_SCALE · scale`; `to_angstrom` divides by both. A structure without `scale` has 1.0. The "within 1 Å" refusal is for proteins only.

- [ ] **Step 4: Run to see it pass**, with `track control ride` too: no protein number moves.

- [ ] **Step 5: Measure, with nothing else running:** a 5,000-bead synthetic walk built in tclsh 8.6, its time, M and longest gap between progress ticks noted with `testkit note`. The gap must be under 250 ms, as the 3,060-residue test there demands of its own; add ticks where it is not. Report the build time before going on.

- [ ] **Step 6: Commit** "FoldPark's track along a chromosome".

### Task 3: The seat and the ride

**Files:** Modify `lib/ride.tcl`; test `tests/t0/chromosome.tcl`

**Interfaces:**
- Consumes: the track of Task 2
- Produces: `seat_at track frames progress ?lookAhead?` with `lookAhead` `""` by default: 0.55 for a protein, 1.0 for a chromosome. An explicit 0 stays 0.

- [ ] **Step 1: Write the failing tests:** seat quaternions and probes, cockpit and chase poses, physics and cruise against each fixture, with the tolerances `tests/t0/ride.tcl` uses. A pose's `eye` is compared in the website's scaled space: `(eye − center) · scale`.
- [ ] **Step 2: Run to see it fail.** `sh tests/run.sh foldpark chromosome`. Expected: the seat's assertions fail.
- [ ] **Step 3: Implement** `buildSeatFrames`' span (1.35 + 0.9 · smoothing) and `sampleSeatFrame`'s cubic blend, from `W/src/rideCamera.js`.
- [ ] **Step 4: Run to see it pass**, with `ride`.
- [ ] **Step 5: Commit** "FoldPark's seat on a chromosome".

### Task 4: Contacts, stops, labels and colours

**Files:** Modify `lib/contacts.tcl`, `lib/tour.tcl`, `lib/colors.tcl`, `lib/chromosome.tcl`; test `tests/t0/chromosome.tcl`

**Interfaces:**
- Produces
  - `contacts::cutoff xyz isChromosome` → 8, or twice the median spacing; `contacts::map xyz ?-cutoff 8? ?-progress …?`
  - `tour::residue_label chain residue` → for a bead `17.20–17.25 Mb`, or `Bead 12`
  - `chromosome::interval residue` → `17,200,001–17,250,000 bp`, or `Bead 12`
  - `colors::modes ?track?` → with no track all five, `{ss rainbow hydro bfactor compartment}`; for a chromosome `{compartment rainbow}`; for another `{ss rainbow hydro bfactor}`
  - `colors::default track` → `compartment` or `ss`
  - `colors::values track compartment` → the compartment per sample, LIFT on the lift; `colors::vmd value compartment` → the colour's name

- [ ] **Step 1: Write the failing tests:** contacts (cutoff ÷ 10 against the website's nm, bins, pairs, rows), stops (u, label, kind, title, text, partners, word for word), rainbow and compartment values, against each fixture. Then:

```tcl
testkit same colours [lmap t {A1 A2 B1 B2 B3 B4 A B A7 NA LIFT} {::foldpark::colors::vmd $t compartment}] \
    {red orange cyan blue violet mauve red blue red gray silver}
testkit same label_kb [::foldpark::tour::residue_label {isChromosome 1 isNucleic 0} {resSeq 3 startBp 5001 endBp 10000}] "0.005–0.010 Mb"
testkit same label_none [::foldpark::tour::residue_label {isChromosome 1 isNucleic 0} {resSeq 12 startBp {} endBp {}}] "Bead 12"
testkit same modes [::foldpark::colors::modes $track] {compartment rainbow}
testkit err wrong_mode {::foldpark::colors::values $track hydro} "*must be one of compartment, rainbow" {FOLDPARK VALUE*}
```

- [ ] **Step 2: Run to see it fail.** `sh tests/run.sh foldpark chromosome`.
- [ ] **Step 3: Implement** from `W/src/contactMapMath.js`, `tourStops.js` and `chromatinStyle.js`. The stop's "× the median bead spacing" is `2·d ÷ cutoff`. `Add` takes a test of the site in place of only a secondary structure.
- [ ] **Step 4: Run to see it pass**, with `contacts_tour colors guide`.
- [ ] **Step 5: Commit** "FoldPark's contacts, stops and colours on a chromosome".

### Task 5: Chromosomes in VMD: `foldpark open`, `pieces`, `build`

**Files:**
- Modify: `lib/chromosome.tcl`, `foldpark.tcl`, `docs/commands.md`
- Test: `tests/t1/chromosome.tcl` (new), `tests/t1/command.tcl`

**Interfaces:**
- Produces
  - `chromosome::open_file path` → the new molecule's number, named after the file
  - `chromosome::is_beads mol`; `chromosome::pieces mol` → `{key label count isNucleic isChromosome}` each; `chromosome::structure_of mol` at the frame shown, with `mol`
  - `foldpark open file` → the molecule's number
  - `foldpark pieces`: every piece has `isChromosome`
  - `foldpark build -color` takes `auto` too, the new default: `colors::default` of the track. `-smoothing` takes `auto`, the new default: 0.90 for a chromosome, else 0.62

- [ ] **Step 1: Write the failing tests** in `tests/t1/chromosome.tcl`, in `vmdkit sandbox` checks as `tests/t1/command.tcl`:
  - `open_walk`: one molecule more, 310 atoms, the first and last atoms' `{name type resname resid segname beta occupancy}` as written, the coordinates the file's × 10, the top molecule and every view as they were but for the new one
  - `pieces_walk`: `{{chr1 (1–200)} {chr1 (211–320)}}`, `isChromosome 1`
  - `exact_bp`: a bead starting at 248,900,001 keeps it in `structure_of`, though `beta` does not
  - `reader_molecule`: 10 atoms with resname CHR, name BEAD, type `""`, chain A, segname `replica`: one piece labelled `chromosome`, all NA, `foldpark build` succeeds
  - `frame_shown`: two frames, the second built when shown
  - `no_molecule_left`: `foldpark open` of a PDB file renamed `.ndb` is refused with the file's name, `molinfo list` unchanged
  - `protein_after_chromosome` and the reverse: both build with no options given
  - `wrong_colour`: `foldpark build -color hydro` on a chromosome is refused before the old track is taken away

  In `tests/t1/command.tcl` the refusal becomes `waters: no protein, nucleic-acid or chromosome chain to ride.`

- [ ] **Step 2: Run to see it fail.** `VMD=/Applications/VMD2.app/Contents/MacOS/VMD2 TIERS=t1 sh tests/run.sh foldpark chromosome command`.
- [ ] **Step 3: Implement.** The molecule: `mol new atoms N`, `animate dup`, the values set, consecutive beads bonded, `mol reanalyze`, one representation of its own drawn as small VDW beads coloured by `Type`. It is the user's molecule, not FoldPark's own: `foldpark clear` leaves it. Exact intervals are kept by molecule number, and forgotten when VMD says the molecule is gone. `Build` and `cmd_pieces` ask `is_beads` first, then `chain.tcl`. Label: the segname, or `chromosome` when it is empty or `replica`.
- [ ] **Step 4: Run to see it pass**, then all of t1.
- [ ] **Step 5: Document** `foldpark open file` and the new defaults in `docs/commands.md`; run `sh tests/run.sh foldpark rules`.
- [ ] **Step 6: Commit** "foldpark open: chromosome models in VMD".

### Task 6: Drawing at a chromosome's size

**Files:**
- Modify: `lib/scene.tcl`, `lib/scenery.tcl`, `lib/player.tcl`
- Test: `tests/t1/chromosome.tcl`

**Interfaces:**
- Consumes: `track::unit`, `colors::values`, `colors::vmd`
- Produces: every length drawn in Å is its present value × `track::unit`; nothing changes at 1.0

- [ ] **Step 1: Write the failing tests:** for `walk` with its coordinates as they are and again × 25 (so `unit` differs 25-fold):
  - the rails' gauge, NewTube radius, tie radius, the car's size and the scenery's extent are in the ratio 25
  - the rails have the same number of stand-ins in both
  - `compartment`: one pair of rails' representations per compartment present, `ColorID` the colour of Task 4, the lift silver; `colorinfo` the same before and after
  - no gap at a change of compartment: each stretch begins at the stand-in the last one ended at
  - `recolor rainbow` and back leaves the molecules it found
- [ ] **Step 2: Run to see it fail** (command as Task 5, suite `chromosome`).
- [ ] **Step 3: Implement.** The places are `RailItems`, `Rails`, `RailSamples`, `Tube`, `DrawPillars` and `pair` in `scene.tcl`; `Cars` in `player.tcl`; the three uses of `WORLD_SCALE` in `scenery.tcl`; and the ride's near and far clips. Where two compartments meet, a stand-in is doubled, so that both stretches reach it.
- [ ] **Step 4: Run to see it pass**, then `scene scenery player` in t1: proteins are drawn as before.
- [ ] **Step 5: Measure, with nothing else running**, in VMD with a window and a 5,000-bead synthetic model: the time to draw, the rails' atom count, and the mean frame time over 200 ticks in cockpit and chase. Aim: 30 frames a second. If it is slower, widen `RAIL_SPACING` for tracks longer than a limit you measure, and state the limit in a comment. Report the numbers. VMD's window opens on the owner's screen for this: say so first.
- [ ] **Step 6: Look at it:** render `walk` in overview and cockpit to the scratch folder and view the pictures: rails whole, cars on the rails, colours right.
- [ ] **Step 7: Commit** "FoldPark draws a chromosome's track at its size".

### Task 7: The window

**Files:**
- Modify: `lib/gui.tcl`, `lib/contactview.tcl`
- Test: `tests/t2/window.tcl`, `tests/t2/contactview.tcl`

**Interfaces:** Consumes `foldpark open`, `foldpark pieces`, `colors::modes`, `chromosome::interval`

- [ ] **Step 1: Write the failing tests:**
  - the **Open chromosome…** button calls `::foldpark::gui::OpenChromosome ?file?`; given a file it opens it without a dialog, and the molecule and first piece are chosen
  - the info line says `(chromosome · 200 beads)`; the Helix loops slider is disabled, and enabled again on a protein
  - the Colour menu holds Compartment and Rainbow for a chromosome, the four modes for a protein; the mode and smoothing last used are kept for each kind apart (0.90 and 0.62 at first)
  - the place reads `0.50–0.55 Mb · A1` (`Bead 3 · A1` without bp) and `Scenic return` on the lift; the progress bar has the compartments' colours
  - the contact map names beads by `interval` and says `beads` where it says residues
  - a malformed file shows its message in the window and leaves the window usable
- [ ] **Step 2: Run to see it fail.** `TIERS=t2 sh tests/run.sh foldpark window contactview`. Windows open on the screen: say so first.
- [ ] **Step 3: Implement**, the dialog `tk_getOpenFile` with types `{{Chromosome model} .ndb}` and `{{All files} *}`.
- [ ] **Step 4: Run to see it pass**, in tclsh and in VMD.
- [ ] **Step 5: Commit** "FoldPark's window opens and rides chromosomes".

### Task 8: Documents, and everything together

**Files:** Modify `README.md`, `CHANGELOG.md`, `AGENTS.md`, `tools/README.md`, and the repository's `README.md`

- [ ] **Step 1: Write.** In the README: chromosomes, how to open `.ndb`, and for `.cndb` that the owner's reader (`molfile_plugins/CNDB_hdf5_reader`) must be built first and reads only files with `replica…` groups. Take out every "planned for a later version". The changelog says what was added under Unreleased.
- [ ] **Step 2: Try the owner's data by hand**, nothing copied: `W/public/chromosomes/chr-model.ndb` opened and ridden; two frames of `Bcell_short.cndb` through a reader built in the scratch folder, built and ridden. View a picture of each.
- [ ] **Step 3: Run everything, nothing else going on:** `VMD=/Applications/VMD2.app/Contents/MacOS/VMD2 sh tests/run.sh`. Expected: `ALL GREEN`, RaceTrack and Virus Assembler included.
- [ ] **Step 4: Commit** "Chromosome rides, documented". Then, as it tests the committed tree, `sh vendor/vmdkit/tools/ci.sh`. Expected: `ci: passed`.
