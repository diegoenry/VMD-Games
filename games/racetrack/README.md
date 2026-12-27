# RaceTrack

Race round a protein, in VMD.

RaceTrack lays a protein chain out as a closed racing circuit under the
structure. Helices and strands are the straights, the loops between them are
the corners, and a long helix carries a real loop you drive round upside down.
You have a car, three rivals to beat, and a medal for each.

The carts in this plugin were ported to VMD from [FoldPark](https://contessotolab.org/foldpark/),
the Contessoto Lab's web app (source:
[github.com/contessoto/Foldpark](https://github.com/contessoto/Foldpark),
MIT License, Copyright (c) 2026 Foldpark contributors; see
[Credits and licences](#credits-and-licences)).

![On ubiquitin's helix, with the loop ahead](docs/gallery/ubiquitin-loop.png)

## The game

- **Race** from the lights to the line after the last lap, two to four minutes
  on most proteins.
- **Brake for the corners.** The road holds only so much. On the grass you crawl,
  and the fence takes most of your speed.
- **Take the run-up.** The engine does not pull in a loop: too slow at its
  foot, and you fall from it. The same goes for a jump.
- **Collect pickups.** They stand on the big hydrophobic residues and fill the
  boost. Space spends it.
- **Beat the rivals**, one see-through car at a time: *Flat-out* never brakes
  (bronze), *Careful* does (silver), *Expert* drives the inside line at the limit
  (gold). None of them boosts, so there is always time to be found.

Your best race on each circuit is kept between sessions, and once you have gold
you race against it.

| | |
|---|---|
| ![Up a loop, the rival alongside](docs/gallery/myoglobin-loop.png) | ![In the air at GFP's chromophore](docs/gallery/gfp-jump.png) |
| Up the loop on myoglobin's first helix, a rival alongside. It has six loops. | GFP's two jumps are on either side of its chromophore, three residues fused into one. |
| ![From the cockpit](docs/gallery/ubiquitin-cockpit.png) | ![The finish](docs/gallery/ubiquitin-finish.png) |
| From the cockpit. | The finish. |

## What the road says about the protein

| On the road | In the protein |
|---|---|
| a straight | a helix or a strand, 12 m a residue (less from 160 residues on) |
| a corner | a loop, turning by the real angle between the elements either side |
| a loop | a helix of 8 residues or more: the longer the helix, the larger |
| a jump | a break in the chain: mostly residues missing from the model |
| a dip, a hill | the chain buried, or exposed |
| soft road that sways and slips | a flexible stretch: the B-factor, a predicted model's pLDDT, or a trajectory's motion |
| a pickup | Val, Leu, Ile, Met, Phe or Trp, on the side its side chain points to |

Two maps on the screen show where you are, on the circuit and in the fold, and
a ball on the structure itself follows you from residue to residue.

Mutations you name (`K48L`) are made before the circuit is built. One to a big
hydrophobic residue adds a pickup, one away from it takes one. The mutant is
a circuit of its own with its own records, so you can find out which is faster.

**What is not true of the protein:**

- Its two ends are not joined. The start straight joins them.
- A corner may turn left where the chain turns right. The angle is the
  chain's, the side is chosen so that the road never meets itself.
- The ring adds its own 360° to the corners, shared among them.
- A few corners are gentler than the chain's, where the road would come too
  close to itself.

## Install

RaceTrack is one of the [VMD games](../../README.md): put their folder on Tcl's
`auto_path`, then load it. In `~/.vmdrc`:

```tcl
lappend auto_path /path/to/VMD-games
package require racetrack
```

## Use

Extensions → Visualization → RaceTrack opens the window. Choose a molecule and
a chain, Build, then Race.

| Key | |
|---|---|
| ↑ ↓ ← → or W S A D | throttle, brake, steer |
| Space | boost |
| P | pause, or go on; with no race on, a race |
| C | the next camera: chase, cockpit, overview |
| M | the maps on or off |
| R | a new race |
| Esc | stop, and your view back (the road stays until `racetrack clear`) |

The keys work in RaceTrack's window, except in the Mutations box, and during a
race in VMD's 3D window too, except Space: VMD cannot give it away. While a
circuit is being built, only the driving keys do something.

From the console or a script:

```tcl
set m [mol new 1ubq.pdb waitfor all]
racetrack build -mol $m -mutations "K48L"
racetrack rival expert    ;# once the rivals' races are worked out, in about a second
racetrack drive
racetrack stop            ;# your view back
racetrack records         ;# your best race here, and the rivals' times
racetrack clear           ;# VMD as it was
```

`docs/commands.md` describes every command.

While you race, RaceTrack has VMD's camera, sky, fog and its own keys. All of
it is put back when you stop (Esc, Stop, or `racetrack stop`), however the race
ended: at the finish it is kept, for another race. A FoldPark ride also
moves the camera, so starting a race ends a ride first. Starting a FoldPark ride
during a race is not supported.

## Where it runs

Made and tested in VMD 2.1 on a Mac; what needs no VMD is tested in Tcl 8.6
and 9 too. It has not been tried in VMD on Linux or Windows yet.

## Credits

RaceTrack drives the cars of **FoldPark**, the protein roller coaster by the
Contessoto lab (https://contessotolab.org/foldpark/, source
https://github.com/contessoto/Foldpark), MIT License, Copyright (c) 2026
Foldpark contributors (`LICENSE-FoldPark`). FoldPark's cars are drawn with
shapes from three.js (MIT, `LICENSE-three.js`).

The cars, the chain reader and their vector and curve helpers are FoldPark for VMD's
own files, which both games load from the repository's `shared/foldpark`. They are MIT
too (`shared/foldpark/LICENSE`).

RaceTrack is a VMD plugin built on VMDKit: the games carry one exact
copy of VMDKit 1.9.0, in the repository's `vendor/vmdkit`.

## Tests

In the repository's folder:

```sh
sh tests/run.sh racetrack                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh racetrack   # inside VMD too
```

They end with `ALL GREEN`. The licence
is MIT (`LICENSE`); the copy of VMDKit and the files in `shared/foldpark` keep
their own notices.
