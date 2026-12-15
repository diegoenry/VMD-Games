# RaceTrack for VMD — design

2026-12-15. Approved in conversation ("That sounds right, proceed"). The
layout was chosen after the builder check ("Let's try C but keep the
others in mind"). Calls the owner did not make themselves are marked
*(call)*.

## What it is, and why

RaceTrack is a second game beside FoldPark. FoldPark rides a protein's
chain as a roller coaster. RaceTrack unfolds a protein chain into a flat
race stage with bumps, which you drive yourself against the clock.

The chain's own structure becomes the road:

- helices are chicanes;
- strands are straights;
- loops bend the way the chain bends;
- the road dips where the chain is buried and climbs where it is exposed.

The protein's features are the challenges:

- gaps in the model become jumps;
- flexible regions become swaying, slippery road;
- mutations you name become gates to steer through.

It is for fun and for teaching, like FoldPark. By driving the chain, a
player feels a helix's rhythm, a gap in a model, a floppy loop, and where
the mutations sit. It uses FoldPark's five cars.

## Goals

- Build a stage from a loaded protein chain in a few seconds.
- Drive one car with the keyboard (throttle, brake, steer) from the first
  residue to the last. Runs are timed, and the best run is kept.
- Make each challenge from the structure's own data:
  - gaps from missing residues;
  - flexibility from the B-factor, pLDDT, or motion in a loaded
    trajectory;
  - mutations from a list the player types (K48R).
- Offer chase and cockpit cameras, as in FoldPark.
- Stopping gives back the user's view and display exactly.
- Make every action in the window a console command too.
- Keep the layout replaceable, so that the two other layouts considered
  (below) can be added later behind the same interface.

## Non-goals (first version)

- The other layouts: the fold's outline with bridges (A) and the loosened
  outline (B). Without them there are no closed laps.
- Rival cars, a ghost of the best run, sound, multiplayer.
- Gamepads and wheels.
- Driving from VMD's 3D window (VMD keeps its keys).
- FoldPark's scenery settings. A plain ground plane is enough for now.
- Nucleic acids and chromosomes: RaceTrack races proteins.
- Racing part of a chain. A long chain gives a long stage (12 m of road a
  residue).
- Mutations from a second loaded molecule or from a mutational-scan file
  (considered below; later).
- A RaceTrack drive and a FoldPark ride at the same time. Both set every
  molecule's view each tick.

## Anti-goals (failures even if it works)

- Changing the user's molecules, representations, colours or views and
  leaving them changed.
- Blocking VMD. The window never calls `update` (VMDKit trap T-TK4).
- Clashing with FoldPark when both are installed in one VMD.
- A stage that cannot be driven:
  - a gap that cannot be jumped;
  - a turn the road overlaps itself on;
  - a gate that cannot be reached.

## Constraints

- **The kit.**
  - Built on VMDKit 1.9.0, like FoldPark.
  - The plugin carries an exact copy of the kit in `vendor/vmdkit`, never
    edited (the kit's `docs/plugins.md`).
  - Made with the kit's scaffold (`tools/scaffold.tcl plugin RaceTrack`,
    in `/Users/deb0054/work/VMDKit-plugin-projects/VMDKit`).
- **Tests.**
  - Pure Tcl at run time.
  - Tests run in Tcl 8.6, Tcl 9 and VMD.
  - The test VMD is
    `/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd`
    (2.1.0a3). Never fall back to another VMD silently.
  - Tests never touch the user's files (`VMDKIT_HOME` inside `tests/out`).
- **Files.** Never run `rm`. Temporary files go in the scratchpad, and
  unwanted files are moved there with `mv`.
- **Git.**
  - Commit only when the owner says so; never push. Commits end with the
    Co-Authored-By line.
  - Folder: `/Users/deb0054/work/vmd-plugin-projects/VMD-RaceTrack`, a git
    repository of its own *(call)*.
  - The design and the plan are on `main`; the build goes on a branch.
- **Command and errors.** The command is `racetrack`. Its errors are
  `{RACETRACK USAGE|VALUE|STATE}`.
- **Licence.**
  - BSD 3-Clause, the scaffold's default.
  - The copied FoldPark pieces keep their notices:
    - `LICENSE-FoldPark` (the website, MIT);
    - `LICENSE-three.js` (MIT);
    - FoldPark for VMD's own BSD 3-Clause notice.
  - The README credits FoldPark (contessotolab.org/foldpark,
    github.com/contessoto/Foldpark) for the cars.

## Approaches considered

**The layout** (chosen by the owner: C, with A and B kept in mind).

Flattened onto its best-fit plane and smoothed, a compact protein's
outline is a tangle:

| Protein | Crossings | Road within a road's width of another stretch |
|---|---|---|
| ubiquitin (1UBQ) | 11 | 79% |
| GFP (1EMA) | 58 | 93% |
| myoglobin | 7 | 46% |
| calmodulin | 14 | 40% |

A road along that outline cannot stay flat. The three options:

- **A. The outline, multi-level.** At each crossing, the stretch that is
  higher in the protein goes over. Faithful to the fold, but ubiquitin
  becomes a spaghetti junction and GFP a tower.
- **B. The loosened outline.** Push apart the stretches that run side by
  side, and keep the crossings as bridges. Flatter, but the fold's shape is
  only loosely kept, GFP keeps its 58 bridges, and it is the riskiest to
  build.
- **C. The unfolded stage.** Lay the road out from the chain's local shape,
  point to point. Flat, with no bridge ever. The fold's outline is gone;
  its local structure is what you drive. **Chosen.**

**Where the mutations come from** (chosen by the owner: a typed list).

- **A typed list** (`K48R A28V`). Works with any structure. **Chosen.**
- **A second loaded molecule**, compared residue by residue. Both must be
  loaded and line up.
- **A mutational-scan results file**, with a score per mutation (the
  VMD-DeepMutationalScanning plugin exports these). This gives mutations a
  strength. Later.

**How RaceTrack reuses FoldPark's pieces** *(call)*.

- **Require FoldPark installed.** The simplest, but the two plugins can
  then only be installed together. Tcl also loads one version of a package
  per VMD, the highest it finds, so a newer FoldPark would silently change
  RaceTrack.
- **Copy the pieces in, renamed.** **Chosen.** A tool copies them, renaming
  `::foldpark::` to `::racetrack::fp::`, and records where they came from.
  A test checks that the copies are unedited. RaceTrack installs on its
  own, and the copy is refreshed deliberately.
- **Move them into VMDKit.** The right home once a third plugin needs
  them, but it needs a kit release first.

## The design

### Units

- The world is in the website's unit, called *m* (FoldPark's ride scale).
  It is drawn in VMD at 1/1.65 Å per m, as FoldPark draws. The cars are
  therefore FoldPark's size: about 2.6 m long, 1.4 m wide and 1.5 m high.
- Each residue is 12 m of road.

### The stage (layout `stage`)

The layout is a procedure with one interface:

```
layout::stage residues options → a stage
```

The stage it returns has:

- the centre line, sampled every 1 m: points, headings, curvature and
  height;
- each sample's residue;
- the features: gaps, flexible stretches and gates.

Later layouts (A, B) return the same thing. The option `-layout` takes
only `stage` for now.

1. **Residues.**
   - The guide atoms (α carbons) of the chosen protein chain are read with
     FoldPark's chain reader, copied in.
   - The reader gives residues in order, with name, number, coordinates,
     B-factor and secondary structure (STRIDE). It leaves out ligands
     written in the chain.
   - Chains under 8 residues are refused, as are nucleic-acid chains.
2. **Heading.** The road heads along +x and turns residue by residue. Each
   residue's 12 m of road turns smoothly by the residue's turn, spread over
   its length:
   - **Strand** (SHEET): no turn. A strand is a straight.
   - **Helix** (HELIX): a chicane. The road weaves ±3 m about its line,
     with one full weave every 3.6 residues (a helix turn, 43 m), for the
     whole helix. It enters and leaves the weave over one residue.
   - **Loop** (LOOP, and anything else): the chain's own bend.
     - The bend is 180° minus the α-carbon angle at the residue (between
       the residues before and after).
     - The bend is signed by the dihedral at the residue (α carbons i−1 to
       i+2), halved, and at most 45°.
     - The first and last residues do not turn.
3. **No overlap, by construction.**
   - The stage's heading (before a helix's weave) stays within ±45° of +x.
     Where a loop's turn would take it beyond, that turn is mirrored. A
     mirrored turn of at most 45° always lands back inside ±45°.
   - The number of mirrored turns is kept in the stage's notes.
   - A helix's weave adds at most 24° (atan(3 m × 2π / 43 m)), so the
     road's own heading stays within ±70°.
   - Any two points more than 40 m apart along the road are therefore at
     least 40 m × cos 70° ≈ 13.7 m apart. That is more than the road's
     width plus 3 m (9.6 m), so the stage never meets itself and needs no
     bridge.
   - A test checks this on every test structure, along with a tightest
     radius of at least 14 m. A loop's turn spread evenly over its 12 m
     gives at least 15.3 m, and a chicane at least 15.7 m. Any other
     spread must still keep 14 m.
4. **Height.** The road dips where the chain is buried and climbs where it
   is exposed *(call: a teaching twist)*.
   - Burial is a residue's number of α carbons within 10 Å.
   - The most buried residues (the 90th percentile of burial) sit at
     −2.5 m, and the most exposed (the 10th percentile) at +2.5 m, linear
     between.
   - The heights are smoothed over 3 residues, with no slope steeper than
     12%.
5. **Ends.**
   - A start line (chequered) is at the first residue, after 40 m of
     straight starting grid.
   - A finish line is at the last residue, then 80 m of straight run-off
     ending at a barrier.
6. **Road.**
   - Three lanes of 2.2 m, 6.6 m in all, flat across.
   - Coloured by secondary structure along its length, in VMD's Structure
     colours (*call*: the same colours as FoldPark's rails).
   - White lane dashes, red-and-white kerbs, and a residue marker (the
     residue's name and number, small) every 10 residues *(call)*.
7. **Placement.**
   - The stage's floor is the plane of the protein's two largest principal
     axes. +x is the largest axis, and up is the smallest.
   - The start line is under the protein's centre, 10 Å below its lowest
     atom along "up", so the protein floats above the starting grid.
   - A grey-green ground plane lies under the whole stage.

### The challenges

**Gaps.**

- **Detection.** A gap is two consecutive residues whose α carbons are more
  than 4.2 Å apart.
- **Missing residues.** The jump in residue numbers when it is above 1,
  else the distance divided by 3.8 Å, minus one.
- **Road.** The road breaks for 8 m plus 2.5 m per missing residue, at most
  24 m. A 12 m ramp rising at 10° comes before the break; the landing is
  at road height. The road there is straight (the missing residues have no
  shape).
- **Flight.** The car flies ballistically along the road's line, with
  gravity 9.8 m/s². It lands if it clears the break, and falls otherwise.
- **After a fall.** The car is put back 60 m before the ramp, stopped,
  with 2 s added.
- **Tests on the numbers.** Full throttle from that restart point clears
  the longest break (24 m). A car at 10 m/s does not clear the shortest
  (8 m). The builder adjusts the ramp angle if the physics below needs it.

**Flexible regions.**

- **Flexibility.** Each residue gets a flexibility *f* from 0 to 1, by the
  option `-flex`:
  - `bfactor`: (B − median) / (90th percentile − median) over the chain,
    clipped to 0–1.
  - `plddt`: (80 − pLDDT) / 40, clipped. Predicted models keep pLDDT in
    the B-factor column.
  - `trajectory`: each residue's RMSF over the molecule's frames, after
    fitting the chain's α carbons to the first frame, normalised as for
    B-factor.
  - `none`.
- **`auto`** (the default) *(call)*:
  - `trajectory` when the molecule has more than one frame;
  - else `plddt` when the molecule's file name looks like a predicted
    model: it starts `AF-`, or contains (case ignored) `alphafold`,
    `colabfold`, `esmfold`, `boltz`, `chai`, `_unrelaxed_`, `_relaxed_`
    or `ranked_`;
  - else `bfactor`.
  - `racetrack status` and the window say which source was used.
  - With all B-factors equal (as in the test copy of 1MBN), there are no
    flexible stretches.
- **Stretches.** *f* is smoothed over 3 residues. A flexible stretch is two
  or more residues with *f* ≥ 0.4.
- **Sway.** In a flexible stretch, the road sways.
  - Without a trajectory, it follows a travelling wave: height amplitude
    1.5 m × *f*, period 2 s, phase advancing 0.5 rad per residue.
  - With a trajectory, each residue's height follows its own
    displacement along "up" from its mean, frame by frame. The frames play
    at 8 per second and loop. The displacements are scaled by 12 m / 3.8 Å
    and clipped to ±2.5 m.
- **Grip.** Grip there is 1 − 0.6 *f* of the normal grip. The car rides the
  swaying surface.

**Mutations.**

- **Format.** `K48R`: the wild-type one-letter code, the residue number,
  then the mutant one-letter code. Mutations are separated by spaces or
  commas, and apply to the chain raced.
- **Refusals.** `{RACETRACK VALUE}`, naming the actual residue (e.g. "48 is
  LYS (K), not A"), when:
  - the residue is not in the chain;
  - the wild-type letter does not match;
  - either letter is not one of the 20 amino acids;
  - the same residue is given twice.
- **Gates.** Each mutation is a gate at its residue's place: two posts
  2.6 m apart and a crossbar at 3 m, with the label (`K48R`) above.
  - **Lane** *(call: a teaching twist)*. The lane tells the change in
    hydrophobicity (Kyte–Doolittle, FoldPark's scale):
    - left lane if the mutant is more hydrophobic by more than 1.0;
    - right lane if it is more polar by more than 1.0;
    - centre lane otherwise.
  - **Judging.** A gate is judged when the car crosses its place:
    - through it: 1 s off, and the gate turns green;
    - outside its posts: 2 s added, and the gate turns red.
  - **Moved gates.** A gate on a gap's break moves to the landing side; a
    gate on a ramp moves to just before it.

### Driving

Controls, in the RaceTrack window:

| Key | Does |
|---|---|
| ↑ or W | throttle |
| ↓ or S | brake |
| ← → or A D | steer |
| Space | pause, go on |
| C | next camera |
| R | back to the starting grid, a new run |
| Esc | stop (the user's view back) |

**Keys** are held, not pressed once. The window keeps a set of held keys:

- A KeyRelease followed within 30 ms by a KeyPress of the same key is the
  system's auto-repeat, and the key stays held. This covers both X11's
  press-and-release repeats and Aqua's press-only repeats.
- Losing focus releases every key.
- The hold logic is a pure state machine, tested without Tk.

**Car state:**

- *s*, the distance along the centre line;
- *d*, the offset across the road (+ right);
- *v*, the speed (≥ 0);
- in a jump, its height and vertical speed.

**Physics**, each tick, with dt at most 0.05 s:

- **Speed.** Throttle adds 7 m/s², up to 32 m/s. The brake takes off
  14 m/s². Rolling takes off 1.2 m/s² whenever the throttle is off.
- **Steering** moves *d* at up to 5 m/s, scaled by min(*v*, 12)/12.
- **Corners.**
  - The demand is *v*²κ, κ being the road's signed curvature at *s*.
  - Grip is 9 m/s² times the stretch's grip.
  - Demand above grip pushes the car outward by the difference, as a
    lateral acceleration.
  - That lateral speed decays at 0.5 per second, and steering corrects it.
  - About 11 m/s is the limit at a 14 m radius, so braking before a bend
    matters.
- **Leaving the road.** More than 3.6 m off the centre line (half the road
  plus 0.3 m), the car is put back on the centre line, stopped, with 2 s
  added.
- **Height.** The car follows the road's height and slope, sway included.
- **Runs.**
  - A run starts at the first throttle on the starting grid and ends at the
    finish line.
  - Its time is the clock time spent driving (pauses excluded), plus
    penalties, minus gate bonuses.
  - After the finish line, the car coasts to a stop in the run-off.
  - R starts a new run. The last five runs and the best are kept per
    stage; a rebuild clears them.

### Cameras and the display

- **The cameras:**
  - **chase**: 7 m behind the car, 2.8 m above, looking 6 m ahead,
    smoothed as in FoldPark's chase camera;
  - **cockpit**: at the driver's eye;
  - **overview**: the user's own view; the car still drives.
- **During driving**, every molecule's view is set from the camera's pose
  (FoldPark's `player::View` method), with:
  - perspective;
  - a near clip that sees the car;
  - a far clip of at least 400 m.
- **Saved and put back.**
  - The user's views, projection and clips are saved when driving starts.
  - They are put back on stop, on Esc, when the window closes, on
    `racetrack clear`, and when the source or the road is deleted.
  - A molecule loaded during the drive gets the road's saved view.
- **FoldPark.** One at a time: starting a drive first ends a FoldPark ride,
  if one is going (`foldpark overview`, when FoldPark is loaded), which
  puts the user's view back first. A FoldPark ride started during a drive
  is not supported, and the README says so (FoldPark is not changed).

### Drawing in VMD

- **Molecules.** Owned through VMDKit's `vmdkit vmd own` and `overlay`,
  host `RaceTrack`:
  - **road**: "RaceTrack road ⟨molecule⟩:⟨chain⟩". Its graphics are the
    road surface (triangles), the lanes, the kerbs, the grid, the start
    and finish lines, the run-off barrier, the ramps, the gates, the
    residue markers and the ground.
  - **car**: FoldPark's car, drawn once in its own frame. It is placed by
    its molecule's view each tick, never redrawn (FoldPark's `seat_car`,
    ported).
- **What is redrawn.**
  - Flexible stretches are drawn under graphics ids of their own and
    redrawn each tick. Nothing else is.
  - A gate is redrawn when it turns green or red.
  - A rebuild reuses the road molecule and redraws it whole.
- **Views.** The road and the car are seen in the source molecule's view
  (FoldPark's `follow`, ported). The user's top molecule and views are left
  as they were.
- **Tick.**
  - 60 per second (`after`, 16 ms).
  - Each tick does the physics, the sway redraw, the car's seat, the views
    from the pose, and `display update`.
  - Budget: at most 6 ms of Tcl per tick on 1UBQ with sway, measured.
  - A failing tick is logged and stops the drive (FoldPark's `Beat`).

### Commands

`racetrack` is an ensemble, with errors `{RACETRACK USAGE|VALUE|STATE}`.
Each command has a section in `docs/commands.md`.

| Command | Does |
|---|---|
| `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-layout stage?` | build and draw the stage; returns the road molecule |
| `racetrack pieces ?mol?` | the chains a molecule offers |
| `racetrack drive` | start, or go on |
| `racetrack pause` | |
| `racetrack stop` | the user's view back; the car stays where it is |
| `racetrack reset` | the car back on the starting grid, stopped, for a new run |
| `racetrack camera chase\|cockpit\|overview` | |
| `racetrack car ?name?` | comet, pulse, nova, skylark or orbit |
| `racetrack runs` | the last runs and the best |
| `racetrack status` | state, s, d, v, run time, camera, car, flex source, mutations |
| `racetrack input ?key on\|off?` | the held keys, for scripts and tests |
| `racetrack clear` | everything RaceTrack made deleted, VMD as found |
| `racetrack gui` | the window |
| `racetrack version` | |

- `-color` is `ss` (the default) or `flex` (the flexibility along VMD's
  colour scale) *(call)*.
- A molecule that is RaceTrack's own is refused as a source, as in
  FoldPark, as is one with no coordinates.

### The window

The window is made with VMDKit's window, toolbar and status. It is listed
under VMD's Extensions › Visualization › RaceTrack.

- **Stage**: Molecule, Chain, Flexibility (Auto, B-factor, pLDDT,
  Trajectory, None), Mutations (an entry), Colour, Build. The build runs as
  a background job with progress, as in FoldPark's window.
- **Drive**: Drive/Pause, New run, Stop, Camera, Car.
- **Run board**: This run, Last, Best, Speed, and the flexibility source
  used.
- **Keys.** A line names the keys. Pressing Drive gives the window the
  keyboard, and a note says the keys work while this window is in front.
- **Following the console.** `racetrack camera` or `racetrack car` typed
  there shows in the menus.

### FoldPark's pieces, copied

`tools/foldpark_copy.tcl <FoldPark folder>` copies these from a FoldPark
checkout into `lib/fp/`:

- `lib/vec.tcl`, `lib/curve.tcl`, `lib/carts.tcl` and `lib/chain.tcl`;
- `LICENSE` (as `LICENSE-FoldPark-for-VMD`), `LICENSE-FoldPark` and
  `LICENSE-three.js`.

It renames as it copies:

- `::foldpark::` becomes `::racetrack::fp::`;
- the packages `foldpark::x` become `racetrack::fp::x`;
- `FOLDPARK` error codes become `RACETRACK`.

It writes `lib/fp/FROM.json`, with FoldPark's commit and each output
file's sha256. A rules test checks the copies against it; they are never
edited by hand. The commit copied is the head of FoldPark's `foldpark-vmd`
branch when the build starts (`f2cac14` or later).

The car seating (`seat_car`, `follow`) and the camera pose
(`player::View`, the chase smoothing) are ported by hand into RaceTrack's
own files, each with a comment naming its FoldPark origin. They sit in
FoldPark files that do much else, so they are not copied whole.

### Tests

**T0, pure.**

- **The stage**, on every test structure (1UBQ, 1MBN, 1EMA, 1CLL, 1AOI's
  protein chain, 1UBQ_CA):
  - no two points more than 40 m apart along the road are within 9.6 m;
  - the tightest radius is at least 14 m;
  - the stage's heading stays within ±45°, and the road's within ±70°;
  - strands are straight (under 1° of turn a residue);
  - helices weave ±3 m (±1) with a period of 3.6 residues;
  - a loop's turn takes its dihedral's sign, unless mirrored;
  - bumps stay within ±2.5 m, and slopes within 12%;
  - buried residues sit lower on average than exposed ones;
  - the grid, the finish and the run-off are in place.
- **Gaps**: their length; the ramp; the jump made from the restart point
  and missed at 10 m/s.
- **Flexibility**: each source; `auto`'s choice, including the predicted
  models' names; the stretches.
- **Mutations**: parsed; refused with the actual residue; laned by
  hydrophobicity; moved off breaks and ramps.
- **Physics**:
  - throttle, brake, rolling and steering;
  - sliding in a bend (a steady state at the grip limit);
  - leaving the road;
  - height;
  - runs, with bonuses and penalties, and pauses excluded.
- **Keys**: the hold state machine, with auto-repeat both ways and focus
  lost.
- **The copy** is unedited (`FROM.json`).

**T1, in VMD.**

- A build on 1UBQ:
  - draws one owned road molecule;
  - keeps the top molecule and the views;
  - leaves VMD as found apart from that molecule (VMDKit sandbox).
- A rebuild reuses the molecule.
- A 1UBQ with residues 10–12 deleted has a gap with a ramp.
- 1UBQ with mutations gives gates on their lanes, and bad mutations are
  refused.
- A multi-frame molecule made in the test sways with its trajectory.
- A tick redraws only the flexible stretches' graphics.
- Drive and stop put back the views, the projection and the clips.
- Deleting the source mid-drive ends the drive with no background error.
- `racetrack clear` leaves VMD as found.
- With FoldPark loaded in the same VMD, both build and ride. Neither
  changes the other's procedures, and a drive ends FoldPark's ride first.
- The tick budget is measured and reported.

**T2, the window**, in tclsh with Tk and VMDKit's stubs, and in VMD with
a window:

- its parts;
- keys held and released through real Tk events;
- Drive, Pause and Stop;
- the run board after a run driven by `racetrack input`;
- closing mid-drive puts back the view, with no background error.

### Starting numbers

| What | Value |
|---|---|
| road per residue | 12 m |
| helix chicane | ±3 m, one weave every 3.6 residues |
| loop turn | half the bend, signed by the dihedral, ≤ 45° a residue |
| heading | the stage's within ±45° (beyond, the turn is mirrored); the road's, with the weave, within ±70° |
| tightest turn | 14 m radius |
| road | 3 lanes × 2.2 m |
| height | burial: −2.5 m (buried) to +2.5 m (exposed); slope ≤ 12% |
| grid, run-off | 40 m, 80 m |
| gap break | 8 m + 2.5 m per missing residue, ≤ 24 m |
| ramp | 12 m at 10° |
| restart after a fall | 60 m before the ramp, +2 s |
| flexible | *f* ≥ 0.4 over 2+ residues; sway 1.5 m × *f*, 2 s, 0.5 rad a residue; 8 frames/s |
| grip | 9 m/s² × (1 − 0.6 *f*) |
| speed | up to 32 m/s; throttle 7, brake 14, rolling 1.2 m/s² |
| steering | 5 m/s across, full from 12 m/s |
| leaving the road | more than 3.6 m off the centre: back on it, +2 s |
| gates | 2.6 m wide; through −1 s, missed +2 s |
| chase camera | 7 m behind, 2.8 m above, 6 m ahead |
| tick | 16 ms; ≤ 6 ms Tcl |

The builder may tune any of these after driving the stage. Each change
goes in the changelog with its reason, and every tested property above
must still hold.

## Left to the builder

- The stage's data structures (sampled lists, as in FoldPark's track).
- How the heading is spread over a residue, and how the chicane enters and
  leaves.
- The chase camera's smoothing constant.
- The road's triangle counts and the materials.
- The run board's layout.
- The order of tasks in the plan, provided the stage and its tests come
  before the drawing, and the drawing before the window.

## Later

- Layouts A (the fold's outline, multi-level) and B (the loosened outline)
  behind `-layout`. Either would bring back closed laps.
- Mutations from a second molecule or a mutational-scan file.
- A ghost of the best run, rival cars, sound, FoldPark's scenery.
- Racing part of a long chain.

## Calls made in this design (not the owner's)

- The folder and repository, and the branch for the build.
- Copying FoldPark's pieces renamed, rather than requiring FoldPark.
- How the chain's shape becomes the road: helices weave, strands go
  straight, loops take half their bend, and turns are mirrored at ±45°.
- Height from burial.
- The placement under the protein.
- Every number above.
- The gate's lane by hydrophobicity.
- `-flex auto`'s rule, including predicted models by file name.
- `-color flex`.
- The residue markers.
- The keys.
- One drive or ride at a time.
