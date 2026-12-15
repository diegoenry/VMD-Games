# RaceTrack for VMD — design

2026-12-15. Approved in conversation ("That sounds right, proceed").
Calls the owner did not make themselves are marked *(call)*.

## What it is, and why

A second game beside FoldPark. FoldPark rides a protein's chain as a
roller coaster. RaceTrack flattens a protein chain into a race circuit that
you drive yourself, against the clock. The protein's own features are the
challenges:

- gaps in the model become jumps;
- flexible regions become swaying, slippery road;
- mutations you name become gates to drive through.

It is for fun and for teaching, like FoldPark. A player feels what a gap
in a model or a floppy loop is by driving over one, and learns where the
mutations sit by steering through them. It uses FoldPark's five cars.

## Goals

- Build a circuit from a loaded protein chain in a few seconds. Seen from
  above, the circuit traces the outline of the fold.
- Drive one car with the keyboard: throttle, brake, steer. Laps are timed
  and the best lap is kept.
- The three challenges above, each made from the structure's own data:
  - gaps from missing residues;
  - flexibility from the B-factor, from pLDDT, or from motion in a loaded
    trajectory;
  - mutations from a list the player types (K48R).
- Chase and cockpit cameras, as in FoldPark. Stopping gives back the user's
  view and display exactly.
- Every command in the window is also a console command.

## Non-goals (first version)

- Rival cars, a ghost of the best lap, sound, multiplayer.
- Gamepads and wheels. Driving from VMD's 3D window (VMD keeps its keys).
- FoldPark's scenery settings. A plain ground plane is enough for now.
- Nucleic acids and chromosomes. RaceTrack races proteins.
- Mutations from a second loaded molecule or from a mutational-scan file
  (considered below; later).

## Anti-goals (failures even if it works)

- Changing the user's molecules, representations, colours or views and
  leaving them changed.
- Blocking VMD. The window never calls `update` (VMDKit trap T-TK4).
- Clashing with FoldPark when both are installed in one VMD.
- A circuit that cannot be driven: a gap that cannot be jumped, a turn the
  road overlaps itself on, a gate that cannot be reached.

## Constraints

- Built on VMDKit 1.9.0, like FoldPark. The plugin carries an exact copy of
  the kit in `vendor/vmdkit`, which is never edited (the kit's
  `docs/plugins.md`). It is made with the kit's scaffold
  (`tools/scaffold.tcl plugin RaceTrack`, in
  `/Users/deb0054/work/VMDKit-plugin-projects/VMDKit`).
- Pure Tcl at run time. Tests run in Tcl 8.6, Tcl 9 and VMD. The test VMD is
  `/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd`
  (2.1.0a3); never fall back to another VMD silently.
- Tests never touch the user's files (`VMDKIT_HOME` inside `tests/out`).
- Never run `rm`. Temporary files go to the scratchpad; unwanted files are
  moved there with `mv`.
- Commit only when the owner says so; never push. Commits end with the
  Co-Authored-By line.
- The command is `racetrack`, and its errors are
  `{RACETRACK USAGE|VALUE|STATE}`.
- Licence: BSD 3-Clause, the kit's default (the scaffold's). The copied
  FoldPark pieces keep their notices: `LICENSE-FoldPark` (the website,
  MIT), `LICENSE-three.js` (MIT), and FoldPark for VMD's own BSD 3-Clause
  notice. The README credits FoldPark (contessotolab.org/foldpark,
  github.com/contessoto/Foldpark) for the cars.
- Folder: `/Users/deb0054/work/vmd-plugin-projects/VMD-RaceTrack`, a git
  repository of its own *(call)*. This design and the plan are committed on
  `main`; the build goes on a branch.

## Approaches considered

**Where the mutations come from** (chosen by the owner: a typed list).

- **A typed list** (`K48R A28V`). Works with any structure. Chosen.
- **A second loaded molecule**, compared residue by residue. Both must be
  loaded and line up.
- **A mutational-scan results file**, with a score per mutation (the
  VMD-DeepMutationalScanning plugin exports these). Gives mutations a
  strength. Later.

**How RaceTrack reuses FoldPark's pieces** *(call)*.

- **Require FoldPark installed.** The simplest, but the two plugins can
  then only be installed together. Tcl also loads one version of a
  package per VMD, the highest it finds, so a newer FoldPark would silently
  change RaceTrack.
- **Copy the pieces in, renamed.** Chosen. A tool copies them, renaming
  `::foldpark::` to `::racetrack::fp::`, and records where they came from.
  A test checks that the copies are unedited. RaceTrack installs on its
  own, and the copy is refreshed deliberately.
- **Move them into VMDKit.** The right home once a third plugin needs
  them, but it needs a kit release first.

**How the circuit is laid out** *(call, as proposed)*.

- **Flatten onto the best-fit plane.** Chosen: the circuit traces the fold.
- **Unroll the chain into a rally stage** from its local turns. This loses
  the fold's shape and gives no closed lap.
- **Keep it 3D with banking.** That is FoldPark's ride.

## The design

### Units and scale

- **World units.** The world is in the website's unit, called *m*, which
  is FoldPark's ride scale. It is drawn in VMD at 1/1.65 Å per m, as
  FoldPark draws, so the cars are FoldPark's size: about 2.6 m long, 1.4 m
  wide and 1.5 m high.
- **Scale.** The protein is scaled so that one residue step (3.8 Å) is
  12 m of road. The circuit is then about twice the size of the protein's
  footprint.

### The circuit

1. **Residues.** The guide atoms (α carbons) of the chosen protein chain are
   read with FoldPark's chain reader, copied in. This gives residues in
   order, with name, number, coordinates, B-factor and secondary
   structure (STRIDE), and leaves out ligands written in the chain. Chains
   under 8 residues are refused, as are nucleic-acid chains.
2. **Plane.** The best-fit plane comes from a principal-component analysis
   of the guide atoms: its normal *n* is the smallest axis, and *n* is "up"
   in the race world. Each residue gets 2D coordinates on the plane (the
   two largest axes) and a height (its offset along *n*).
3. **Smoothing.** The 2D path is smoothed so that helices become runs, not
   curls: a Gaussian over residues with σ 1.5, window ±4. It is resampled
   every 1 m of road.
4. **Turns.** The road never turns tighter than a 14 m radius (about two
   road widths). Where it does, the path is relaxed locally, by repeated
   local smoothing, until it doesn't. A test checks this on every test
   structure.
5. **The lap.** A smooth curve (Hermite) runs from the last residue back
   to the first, along their tangents. The start/finish line is at the
   first residue.
6. **Bumps.** Residue heights are scaled into gentle bumps no higher than
   ±2.5 m, smoothed, with no slope steeper than 12%.
7. **Passing over itself.** Where the road comes within the road width plus
   3 m of an earlier stretch, the later stretch rises over it. This is
   measured in 2D, between samples more than 40 m apart along the road. It
   covers both crossings and stacked stretches running side by side. The
   later deck stands at least 6 m above the earlier deck's surface, with
   ramps no steeper than 12%. Overlapping lifts merge (the higher wins). A
   third passage rises over the second, and so on.
8. **Road.** Three lanes of 2.2 m, 6.6 m in all, flat across. It is
   coloured by secondary structure along its length, in VMD's Structure
   colours (*call*: the same colours as FoldPark's rails). It has white
   lane dashes, red-and-white kerbs and a chequered start line.
9. **Placement.** The circuit lies on a plane below the protein: 10 Å below
   its lowest atom along *n*, centred under it. The protein stays as the
   user shows it, floating above the infield. A grey-green ground plane
   lies just under the road.

### The challenges

**Gaps.**

- A gap is two consecutive residues whose α carbons are more than 4.2 Å
  apart. The number of missing residues is the jump in residue numbers
  when that is above 1, else the distance divided by 3.8 Å, minus one.
- The road breaks there for 8 m plus 2.5 m per missing residue, at most
  24 m. A 12 m ramp rising at 10° comes before the break; the landing is at
  road height.
- The car flies ballistically along the path, with gravity 9.8 m/s². It
  lands if it clears the break; otherwise it falls. A car that falls is put
  back 60 m before the ramp, stopped, with 2 s added.
- The values must satisfy two tests: full throttle from that restart
  point clears the longest break (24 m), and a car at 10 m/s does not
  clear the shortest (8 m). The builder adjusts the ramp angle if the
  physics below needs it.

**Flexible regions.**

- Each residue gets a flexibility *f* from 0 to 1, from one of these
  sources (option `-flex`):
  - `bfactor`: (B − median) / (90th percentile − median) over the chain,
    clipped to 0–1.
  - `plddt`: (80 − pLDDT) / 40, clipped; predicted models keep pLDDT in the
    B-factor column.
  - `trajectory`: each residue's RMSF over the molecule's frames, after
    fitting the chain's α carbons to the first frame, normalised as for
    B-factor.
  - `none`.
- `auto` (the default) takes `trajectory` when the molecule has more than
  one frame, else `bfactor`. If the B-factors are all equal (as in the
  test copy of 1MBN), there are no flexible stretches.
- *f* is smoothed over 3 residues. A flexible stretch is two or more
  residues with *f* ≥ 0.4.
- In a flexible stretch the road sways. Without a trajectory, it follows a
  travelling wave: height amplitude 1.5 m × *f*, period 2 s, phase
  advancing 0.5 rad per residue. With a trajectory, each residue's height
  follows its own displacement along *n* from its mean, frame by frame. The
  frames play at 8 per second and loop. Displacements are scaled like the
  bumps and clipped to ±2.5 m.
- Grip there is 1 − 0.6 *f* of the normal grip. The car rides the swaying
  surface.

**Mutations.**

- Mutations are given as `K48R` (wild-type one-letter code, residue
  number, mutant one-letter code), separated by spaces or commas, in the
  chain raced.
- A mutation is refused (`{RACETRACK VALUE}`, naming the actual residue,
  e.g. "48 is LYS (K), not A") when:
  - the residue is not in the chain;
  - the wild-type letter does not match;
  - either letter is not one of the 20 amino acids;
  - the same residue is given twice.
- Each mutation is a gate at its residue's place on the road: two posts
  2.6 m apart and a crossbar at 3 m, with the label (`K48R`) above it.
  - The gate's lane tells the change in hydrophobicity (Kyte–Doolittle,
    FoldPark's scale): left lane if the mutant is more hydrophobic by more
    than 1.0, right lane if it is more polar by more than 1.0, centre lane
    otherwise *(call: a teaching twist)*.
  - Driving through a gate takes 1 s off the lap and turns it green.
    Passing it outside its posts adds 2 s and turns it red. A gate is
    judged when the car crosses its place.
- Gates on a gap's break move to the landing side; gates on a ramp move to
  just before it.

### Driving

Controls, in the RaceTrack window:

| Key | Does |
|---|---|
| ↑ or W | throttle |
| ↓ or S | brake |
| ← → or A D | steer |
| Space | pause, go on |
| C | next camera |
| R | back to the start, laps cleared |
| Esc | stop (the user's view back) |

**Keys.** The keys are held, not pressed once. The window keeps a set of
held keys:

- A KeyRelease followed within 30 ms by a KeyPress of the same key is the
  system's auto-repeat, and the key stays held. This handles both the
  press-and-release repeats of X11 and the press-only repeats of Aqua.
- Losing focus releases every key.
- The hold logic is a pure state machine, so it can be tested without
  Tk.

**Car state.** The car has:

- *s*, the distance along the road's centre line;
- *d*, the offset across the road (+ right);
- *v*, the speed (≥ 0);
- whether it is in the air (in a jump: height and vertical speed).

**Physics**, each tick with dt at most 0.05 s:

- **Speed.**
  - Throttle adds 7 m/s², up to 32 m/s.
  - The brake removes 14 m/s².
  - Rolling removes 1.2 m/s² whenever the car isn't under throttle.
- **Steering.** Steering moves *d* at up to 5 m/s, scaled by min(*v*, 12)/12,
  so that a stopped car does not slide sideways.
- **Corners.** The demand is *v*²κ, where κ is the road's signed curvature
  at *s*. Grip is 9 m/s² × (the stretch's grip). Demand above grip pushes
  the car outward by (demand − grip) as lateral acceleration. The car keeps
  that lateral speed until steering corrects it; lateral speed decays
  0.5 per second. A car at full speed slides wide in the tightest turns
  (about 11 m/s is the limit at 14 m), so braking before corners matters.
- **Leaving the road.** More than 3.6 m off the centre line (half the
  road plus 0.3 m), the car is put back on the centre line, stopped, with
  2 s added.
- **Height.** The car follows the road's height and slope, including sway.
- **Laps.**
  - A lap is timed from the start line back to it.
  - Its time is the clock time spent driving (pauses excluded), plus
    penalties, minus gate bonuses.
  - The last five laps and the best are kept per circuit; a rebuild clears
    them.
  - Time starts at the first throttle.

### Cameras and the display

- **chase**: 7 m behind the car, 2.8 m above, looking 6 m ahead, smoothed
  as in FoldPark's chase camera.
- **cockpit**: at the driver's eye.
- **overview**: the user's own view; the car still drives.
- **During driving**, every molecule's view is set from the camera's pose,
  with perspective, a near clip that sees the car, and a far clip that
  reaches the whole circuit. This is FoldPark's method (`player::View`).
- **Saving and restoring.** The user's views, projection and clips are
  saved when driving starts. They are put back on stop, on Esc, when the
  window closes, on `racetrack clear`, and when the source or the road is
  deleted. A molecule loaded during the drive gets the road's saved view.

### Drawing in VMD

**Molecules.** RaceTrack owns these molecules, through VMDKit's
`vmdkit vmd own` and `overlay`, host `RaceTrack`:

- **road**: "RaceTrack road ⟨molecule⟩:⟨chain⟩". Graphics: the road
  surface (triangles), the lanes, the kerbs, the start line, the bridges'
  pillars, the ramps, the gates and the ground.
- **car**: FoldPark's car, drawn once in its own frame. It is placed by its
  molecule's view each tick, never redrawn (FoldPark's `seat_car`, ported).

**What is redrawn.**

- Flexible stretches are drawn under graphics ids of their own and redrawn
  each tick; nothing else is.
- A gate is redrawn when it turns green or red.
- A rebuild reuses the road molecule, redrawing it whole.

**Views.** The road and car are seen in the source molecule's view
(FoldPark's `follow`, ported). The user's top molecule and views are left as
they were.

**Tick.** 60 per second (`after`, 16 ms). Each tick does physics, the sway
redraw, seating the car, the views from the pose, and `display update`.

- Budget: at most 6 ms of Tcl per tick on 1UBQ with sway, measured.
- A failing tick is logged and stops the drive (FoldPark's `Beat`).

### Commands

`racetrack` is an ensemble, with errors `{RACETRACK USAGE|VALUE|STATE}`.
Each command has a section in `docs/commands.md`.

| Command | Does |
|---|---|
| `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss?` | build and draw the circuit, returns the road molecule |
| `racetrack pieces ?mol?` | the chains a molecule offers |
| `racetrack drive` | start, or go on |
| `racetrack pause` | |
| `racetrack stop` | the user's view back; the car stays where it is |
| `racetrack reset` | the car back to the start, stopped; laps cleared |
| `racetrack camera chase\|cockpit\|overview` | |
| `racetrack car ?name?` | the car: comet, pulse, nova, skylark or orbit |
| `racetrack laps` | the last laps and the best |
| `racetrack status` | state, s, d, v, lap, camera, car, flex source, mutations |
| `racetrack input ?key on\|off?` | the held keys, for scripts and tests |
| `racetrack clear` | everything RaceTrack made deleted, VMD as found |
| `racetrack gui` | the window |
| `racetrack version` | |

`-color` is `ss` (the default) or `flex` (the flexibility along VMD's
colour scale) *(call)*. A molecule that is RaceTrack's own is refused as a
source, as in FoldPark.

### The window

The window is made with VMDKit's window, toolbar and status. It appears
under VMD's Extensions › Visualization › RaceTrack.

- **Circuit**: Molecule, Chain, Flexibility (Auto, B-factor, pLDDT,
  Trajectory, None), Mutations (an entry), Colour, Build. The build runs as
  a background job with progress, as in FoldPark's window.
- **Drive**: Drive/Pause, Reset, Stop, Camera, Car. A lap board shows
  This lap, Last and Best, plus Speed. A line names the keys.
- **Focus.** Pressing Drive gives the window the keyboard. A note says the
  keys work while this window is in front.
- **Following the console.** The window follows the console: a
  `racetrack camera` or `racetrack car` typed there shows in the menus.

### FoldPark's pieces, copied

`tools/foldpark_copy.tcl <FoldPark folder>` copies these files from a
FoldPark checkout into `lib/fp/`:

- `lib/vec.tcl`, `lib/curve.tcl`, `lib/carts.tcl`, `lib/chain.tcl`;
- `LICENSE` (as `LICENSE-FoldPark-for-VMD`), `LICENSE-FoldPark` and
  `LICENSE-three.js`.

It renames as it copies:

- `::foldpark::` becomes `::racetrack::fp::`;
- package names `foldpark::x` become `racetrack::fp::x`;
- `FOLDPARK` error codes become `RACETRACK`.

It writes `lib/fp/FROM.json` with FoldPark's commit and each output
file's sha256. A rules test checks the copies against it; the files are
never edited by hand. The commit copied is the head of FoldPark's
`foldpark-vmd` branch when the build starts (`f2cac14` or later).

The car seating (`seat_car`, `follow`) and the camera pose
(`player::View`, the chase smoothing) are ported by hand into RaceTrack's
own files, with a comment naming their FoldPark origin. They are not
copied, because they sit in files that do much else.

### Tests

**T0, pure:**

- the plane and the 2D layout;
- smoothing, and the minimum radius on every test structure;
- the closing curve;
- bumps within ±2.5 m and slopes within 12%;
- overlaps raised 6 m over the lower deck, ramps within 12%, three decks;
- gaps: their length, the ramp, and the jump made from the restart point
  and missed at 10 m/s;
- flexibility from each source, and the stretches;
- mutations parsed, refused with the actual residue, and laned by
  hydrophobicity;
- physics: throttle, brake, rolling, steering, sliding in a corner (a
  steady state at the grip limit), leaving the road, height, laps with
  bonuses and penalties, pauses excluded;
- the key-hold state machine: auto-repeat both ways, focus lost;
- the copy unedited (`FROM.json`).

**T1, in VMD:**

- a build on 1UBQ draws one owned road molecule, with the top molecule and
  views kept, and leaves VMD as found apart from that molecule (VMDKit
  sandbox);
- a rebuild reuses the molecule;
- a 1UBQ with residues 10–12 deleted has a gap with a ramp;
- 1UBQ with mutations gives gates on their lanes, and bad ones are refused;
- a multi-frame molecule, made in the test, sways with its trajectory;
- a tick redraws only the flexible stretches' graphics;
- drive and stop put back views, projection and clips;
- deleting the source mid-drive ends the drive with no background error;
- `racetrack clear` leaves VMD as found;
- FoldPark loaded in the same VMD: both build and ride, and neither
  changes the other's procedures;
- the tick budget is measured and reported.

**T2, the window** (tclsh with Tk and VMDKit's stubs, and VMD with a
window):

- its parts;
- keys held and released through real Tk events;
- Drive, Pause and Stop;
- the lap board after laps driven by `racetrack input`;
- closing mid-drive puts back the view with no background error.

### Starting numbers

| What | Value |
|---|---|
| road per residue | 12 m |
| smoothing | Gaussian σ 1.5 residues, ±4 |
| tightest turn | 14 m radius |
| road | 3 lanes × 2.2 m |
| bumps | ±2.5 m, slope ≤ 12% |
| clearance over itself | 6 m; overlap within width + 3 m, samples > 40 m apart |
| gap break | 8 m + 2.5 m per missing residue, ≤ 24 m |
| ramp | 12 m at 10° |
| restart after a fall | 60 m before the ramp, +2 s |
| flexible | *f* ≥ 0.4 over 2+ residues; sway 1.5 m × *f*, 2 s, 0.5 rad per residue; 8 frames/s |
| grip | 9 m/s² × (1 − 0.6 *f*) |
| speed | up to 32 m/s; throttle 7, brake 14, rolling 1.2 m/s² |
| steering | 5 m/s across, full from 12 m/s |
| leaving the road | more than 3.6 m off the centre: back on it, +2 s |
| gates | 2.6 m wide; through −1 s, missed +2 s |
| chase camera | 7 m behind, 2.8 m above, 6 m ahead |
| tick | 16 ms; ≤ 6 ms Tcl |

The builder may tune any of these after driving the circuit. Each change
goes in the changelog with its reason, and every tested property above
must still hold.

## Left to the builder

- The data structures for the circuit (sampled arrays, as in FoldPark's
  track).
- How the overlap search is done: a spatial grid is suggested.
- The exact relaxation used for the minimum radius.
- The chase camera's smoothing constant.
- The road's triangle counts and the materials used.
- The lap board's layout.
- The order of tasks in the plan, provided the circuit and its tests come
  before the drawing, and the drawing before the window.

## Calls made in this design (not the owner's)

- The folder and repository, and the branch for the build.
- Copying FoldPark's pieces renamed, rather than requiring FoldPark.
- The circuit's placement under the protein.
- Every number above.
- A gate's lane chosen by the change in hydrophobicity.
- `-color flex`.
- `-flex auto`'s rule.
- The keys.
