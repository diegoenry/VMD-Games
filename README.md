# RaceTrack

Unfold a protein chain into a race stage and drive it against the clock.

RaceTrack lays a protein chain out flat as a road, one residue every 12 m.
Helices are chicanes, strands are straights, and loops bend the way the chain
bends. The road dips where the chain is buried and climbs where it is exposed.
Gaps in the model are jumps, flexible regions sway and slip, and the
mutations you name are gates to steer through. You drive a car from the
first residue to the last, and the best run is kept.

## Credits

RaceTrack drives the cars of **FoldPark**, the protein roller coaster by the
Contessoto lab (https://contessotolab.org/foldpark/, source
https://github.com/contessoto/Foldpark), MIT License, Copyright (c) 2026
Foldpark contributors (`LICENSE-FoldPark`). FoldPark's cars are drawn with
shapes from three.js (MIT, `LICENSE-three.js`).

RaceTrack carries a renamed copy of four files of FoldPark for VMD (the
cars, the chain reader and their vector and curve helpers) in `lib/fp`. They
keep FoldPark for VMD's own BSD 3-Clause notice
(`lib/fp/LICENSE-FoldPark-for-VMD`). `lib/fp/FROM.json` names the commit they
were copied from. They are never edited by hand: `tools/foldpark_copy.tcl`
copies them again.

A VMD plugin built on VMDKit: it carries an exact copy of VMDKit 1.9.0 in
`vendor/vmdkit` (`VENDOR.json` names the release, its commit and every
file's SHA-256).

## Install

Put RaceTrack's folder itself on Tcl's `auto_path`, then load it. In
`~/.vmdrc`:

```tcl
lappend auto_path /path/to/RaceTrack
package require racetrack
```

(Its own folder, not the one above it: a folder above that also holds
VMDKit, or another plugin, would give Tcl their copies of the kit too.)

## Use

Extensions → Visualization → RaceTrack opens the window: choose a molecule
and a chain, name mutations if you like (`K48R I23K`), Build, then Drive.
The keys drive while the window is in front: ↑ or W throttle, ↓ or S brake,
← → or A D steer, Space pause, C the next camera (chase, cockpit, overview),
R a new run, Esc stop. The run board keeps the last runs and the best.

From the console or a script:

```tcl
set m [mol new 1ubq.pdb waitfor all]
racetrack build -mol $m -mutations "K48R I23K"
racetrack drive
racetrack input throttle on
racetrack stop            ;# your view back
racetrack clear           ;# VMD as it was
```

`docs/commands.md` describes every command.

What the road is made of:

- **Strands** are straights; **helices** weave, one weave a helix turn;
  **loops** bend the way the chain bends (at most 45°).
- **Buried** residues dip the road, **exposed** ones raise it (2.5 m at most,
  12% slopes at most).
- **Gaps** in the model (α carbons more than 4.2 Å apart) are a ramp and a
  jump: 8 m and 2.5 m a missing residue. Too slow and you fall short: back on
  the road, 2 s added.
- **Flexible** regions (the B-factor, a predicted model's pLDDT, or a
  trajectory's RMSF) sway under the car and hold it less in the bends.
- **Mutations** are gates: left lane when the new residue is more
  hydrophobic, right lane when it is more polar. Through: 1 s off. Missed:
  2 s on.

The stage lies 10 Å under the protein, in its plane, and is drawn at the
size of FoldPark's cars (1.65 m an ångström), so it is much longer than the
protein: the overview camera shows it in your own view, which you may turn.

One drive at a time: a RaceTrack drive and a FoldPark ride both move VMD's
camera. Starting a drive ends a FoldPark ride first. Starting a FoldPark ride
during a drive is not supported.

## Tests

```sh
sh tests/run.sh                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`). The licence
is MIT (`LICENSE`); the copy of VMDKit and the files in `lib/fp` keep their
own notices.
