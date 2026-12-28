# VMD games
VMD Games is a hobby project where we build games that run inside VMD (Visual Molecular Dynamics), using real molecular structures as the playing field. Race a car around a protein's backbone, assemble a virus shell from its own pieces, or ride a protein as a roller coaster (from Contessoto lab).

It's also a playground for mastering VMD's data structures, Tcl/Tk and Python/Tkinter interfaces, workflow design, clean contracts between modules, and 3D graphics, all while having lots of fun along the way... <b>after work hours</b>.

Games played on real molecular structures, inside VMD. Here's what we have so far:  

| Game | What you do | Licence |
|---|---|---|
| [RaceTrack](games/racetrack/README.md) | Race a car round a protein's chain, laid out as a closed circuit | MIT |
| [Virus Assembler](games/virusassembler/README.md) | Build a virus shell from its own pieces | MIT |
| [FoldPark](games/foldpark/README.md) | Ride a protein's backbone, or a chromosome, as a roller coaster | MIT |
| [Kinesin Run](games/kinesinrun/README.md) | Run a motor protein and its cargo along a microtubule, jumping what is in the way (drawn by the game, not read from a structure) | MIT |
| [Odyssey](games/odyssey/README.md) | Follow a lost ship down a blood vessel, shrink into a red cell, and tow it home through a crowd of hemoglobins | MIT |
| [Drug Invaders](games/druginvaders/README.md) | Fire the right drug at each protein coming down, and find another when a boss mutates; with a controller or the keyboard | MIT |
| [Kinesin Quest](games/kinesinquest/README.md) | Run, jump and shoot a motor protein's way to the synapse, small alone and big with its cargo; four levels, with a controller or the keyboard (drawn by the game) | MIT |

![On ubiquitin's helix, with the loop ahead](games/racetrack/docs/gallery/ubiquitin-loop.png)

## Install

Put this folder on Tcl's `auto_path`, then load the games you want. In `~/.vmdrc`:

```tcl
lappend auto_path /path/to/VMD-games
package require racetrack
package require virusassembler
package require foldpark
package require kinesinrun
package require odyssey
package require druginvaders
package require kinesinquest
```

Each game is then in **Extensions → Visualization**. The games need this whole folder:
one copied out of it does not load.

## What is where

```
pkgIndex.tcl      the one index: the games, the shared code, VMDKit
games/            a folder a game: its code, documents, tools and tests
shared/           the code more than one game uses
  vec.tcl         points and directions in space (every game)
  foldpark/       vectors, curves, cars, the chain reader, and what is done alike around
                  VMDKit (FoldPark, RaceTrack)
  hotkeys.tcl     the 3D window's keys, taken and given back; a panel's keys (RaceTrack,
                  Virus Assembler, FoldPark, Kinesin Run, Odyssey)
  arcade/         the command, clock, screen, window, sound, records and more of the
                  arcade games, which use nothing of VMDKit (Kinesin Run, Odyssey,
                  Drug Invaders, Kinesin Quest)
vendor/vmdkit/    what the games use of VMDKit 1.9.0, each file as released
tools/            what keeps that part (kit.tcl, kit_needs.txt)
tests/            the runner, what every suite starts with, the shared structures
```

## Tests

```sh
sh tests/run.sh                    # every game, in tclsh 8.6 and 9
sh tests/run.sh racetrack          # one game
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`).

## Licences

The games are MIT: each one's folder has its licence. What belongs to no game
(`shared/hotkeys.tcl`, `shared/vec.tcl`, `shared/arcade`, `tests/`, the index) is MIT too (`LICENSE`). `shared/foldpark` is
FoldPark for VMD's, and ports code of FoldPark and three.js, both MIT; their notices are
beside it. VMDKit keeps its own, BSD 3-Clause (`vendor/vmdkit/LICENSE`).
