# `racetrack` — its commands

```tcl
package require racetrack
```

Unfold a protein chain into a race stage and drive it against the clock. Each command has a section headed by its call: `tests/t0/rules.tcl`
fails when an exported command has none, or a section names no command.

A script builds a stage and clears it:

```tcl
set m [mol new 1ubq.pdb waitfor all]
racetrack build -mol $m -mutations "K48R I23K"   ;# the stage drawn under the structure
racetrack drive                                   ;# the camera behind the car
racetrack input throttle on                       ;# (the window's ↑ key)
racetrack stop                                    ;# the view as it was
racetrack clear                                   ;# VMD as it was
```

Errors are `{RACETRACK USAGE}` (a call written wrong), `{RACETRACK VALUE}`
(a value refused) and `{RACETRACK STATE}` (nothing built yet).

## `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-layout stage?`

**Build a stage.** Unfold a protein chain of a molecule loaded in VMD into a race stage and draw it under the structure. Returns the number of the road's molecule.

| Option | Default | |
|---|---|---|
| `-mol` | `top` | **Molecule** (a molecule: top, its number or its name). The molecule whose chain is raced. |
| `-piece` |  | **Chain** (text). The chain or segment to race, as racetrack pieces labels it (chain A, segment PROA); empty: the first protein chain. |
| `-mutations` |  | **Mutations** (text). Mutations to drive through as gates, like K48R A28V (the residue's letter, its number, the new letter), separated by spaces or commas. |
| `-flex` | `auto` | **Flexibility** (one of `auto` (Auto), `bfactor` (B-factor), `plddt` (pLDDT), `trajectory` (Trajectory), `none` (None)). Where the road sways and slips: from a trajectory's motion, the pLDDT of a predicted model, the B-factor, or nowhere. Auto: the trajectory when there are frames, pLDDT for a file named like a predicted model, else the B-factor. |
| `-color` | `ss` | **Colour** (one of `ss` (Structure), `flex` (Flexibility)). The road's colours: secondary structure (VMD's Structure colours) or flexibility (VMD's colour scale). |
| `-layout` | `stage` | **Layout** (one of `stage` (Stage)). How the chain is laid out: an unfolded stage from the first residue to the last. |

The chain becomes a road 12 m a residue (drawn at 1/1.65 Å a metre, the
size of FoldPark's cars), from a 40 m starting grid to an 80 m run-off.
Strands are straights, helices weave (one weave a helix turn), and loops
bend the way the chain bends. The road dips where the chain is buried and
climbs where it is exposed. A gap in the model (α carbons more than 4.2 Å
apart) is a ramp and a jump of 8 m and 2.5 m a missing residue, at most 24 m.
The stage lies 10 Å under the protein, in its plane, and is seen in the
protein's view, so it stays under it as you turn it.

A mutation is a gate at its residue: left lane when the new residue is more
hydrophobic (Kyte–Doolittle, by more than 1), right lane when it is more
polar, centre lane otherwise. A mutation whose residue is not in the chain,
or is another amino acid, is refused before anything is drawn
(`{RACETRACK VALUE}`: `A48R: residue 48 is LYS (K), not A`).

The road is drawn in a molecule of RaceTrack's own (`RaceTrack road
<molecule>:<chain>`), reused when you build again; flexible stretches, when
there are any, in two more (`RaceTrack flex …` at rest, `RaceTrack sway …`
the stretches near the car, swaying). Mutations may name MD residue names
by their amino acid (HSD, HIE, … are H; MSE is M). A residue with an
insertion code cannot be named: the first residue with that number is
taken. RaceTrack's own
molecules are refused as a source, as is a molecule with no coordinates yet
and a chain of fewer than 8 residues.

## `racetrack pieces ?mol?`

The chains a molecule offers to race: a list of `{key label count
isNucleic}`, one a chain or segment. A label is what `racetrack build
-piece` takes.

## `racetrack drive`

Start driving, or go on after `racetrack pause`. The car waits on the
starting grid, 10 m before the start line; the clock starts at the first
throttle. Every molecule's view follows the car (the chase or cockpit
camera); the views, the projection and the clips as they were are put back
by `racetrack stop`. A FoldPark ride going on is left first: both move every
molecule's view. `{RACETRACK STATE}` before a build.

In the window, the keys drive: ↑ or W throttle, ↓ or S brake, ← → or A D
steer, Space pause, C the next camera, R a new run, Esc stop. From a
script, `racetrack input` holds them.

The car: throttle 7 m/s² up to 32 m/s, brake 14, rolling 1.2 when the
throttle is off. A bend asks v²/r of the road's grip (9 m/s², 40% less at
the most flexible): a car too fast for it slides out. More than 3.6 m off
the centre line, or short of a jump's landing: back on the road, stopped,
2 s added. A gate driven through takes 1 s off; one passed outside its posts
adds 2 s.

## `racetrack pause`

Pause the drive: the car and the clock stop, the camera stays.
`racetrack drive` goes on.

## `racetrack stop`

Stop driving: the views, the projection and the clips as they were before
`racetrack drive`. The car stays where it was; `racetrack drive` goes on
from there.

## `racetrack reset`

The car back on the starting grid, stopped, the gates open again: a new
run. The runs driven are kept.

## `racetrack camera ?chase|cockpit|overview?`

The camera: `chase` (behind and above the car), `cockpit` (the driver's
eye) or `overview` (your own view: the car drives in it). With none, the
current one.

## `racetrack car ?name?`

The car: one of FoldPark's five, `comet`, `pulse`, `nova`, `skylark`,
`orbit`. With none, the current one.

## `racetrack runs`

The runs driven on this stage: `{last {t …} best t}`, the last five newest
first, in seconds (the clock, the penalties, less the gate bonuses).
Building again clears them.

## `racetrack status`

Where the drive is: a dict of `state` (`idle`, `ready`, `driving`,
`paused`, `stopped`), `camera`, `car`, `s` (m along the road), `d` (m across,
+ right), `v` (m/s), `time` (s, the run's), `finished`, `best`, `flex` (the
flexibility used: `bfactor`, `plddt`, `trajectory` or `none`), `mutations`
and `length` (m).

## `racetrack input ?action on|off?`

The driving actions held: `throttle`, `brake`, `left`, `right`. With an
action and `on` or `off`, holds or lets it go. The window's keys hold
them; a script can too.

## `racetrack gui`

The window: build a stage, drive it, and the run board.

## `racetrack clear`

Everything RaceTrack made deleted (the road and the car), VMD as it found it.

## `racetrack version`

RaceTrack's version.
