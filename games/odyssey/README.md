# Odyssey

A ship is lost in the blood, and its air is running out. Follow its track down a vessel,
shrink into a red cell, breathe the oxygen its hemoglobins carry, and tow the ship home.

Six legs, two ways through the middle, three difficulties, about three and a half minutes.

![Inside the red cell, through the crowd of hemoglobins](docs/gallery/crowd.jpg)

## Play

Odyssey is one of the [VMD games](../../README.md). In their folder:

```sh
vmd -e games/odyssey/play.tcl
```

Or put their folder on Tcl's `auto_path`, `package require odyssey`, then
Extensions → Visualization → Odyssey.

| Key | |
|---|---|
| ← → ↑ ↓ | steer: each press is a push of the jets |
| D or Space | act: recover, send a decoy, take oxygen, hook up Kite, brake at a narrow opening |
| F, B | faster, slower |
| G | Focus: more time for what is ahead, while you have a charge |
| P | pause, and go on |
| I | the lab: the game's molecules, to turn and look into |
| 1 2 3 | Cadet, Pilot, Ace, at the title and the result |
| N, C | sound, calm |
| Enter or D | go on: start, end a pause, a card or the result |
| Esc | back to the panel; a flight pauses |

In the lab, the arrows turn the molecule, F and B bring it nearer and farther, 1 2 3 choose
another, D or Space plays the turn, and I, Enter, P or Esc go back.

The keys work in the panel, and in VMD's 3D window, whose first key gives the panel the
keyboard. Enter and Space work only in the panel: VMD does not give them away.

The screen says what comes next and what to do about it, and an arrow points the way to it.

- **Air** is the time you have. What is left of a leg's air is carried on, in part.
- **Gold** for a leg: its objective met without a hit.
- **Focus** starts with one charge, and holds up to three. Every two objectives give another,
  and what is left is kept for the next leg.
- **Medals**: bronze for both crews home, silver with four gold legs, gold with all six and
  none flown twice.

**Calm** (C) keeps the view still, turns off every flash, and makes the way into the cell a
fade.

A **game controller** (an Xbox controller, or another that macOS knows) needs macOS and
nothing to install: tick it in the panel. It is tested only with a stand-in, not with a real
controller. If it goes, or is turned off, during a flight, the game pauses.

| Controller | |
|---|---|
| left stick, or the cross | steer (in the lab, turn) |
| A | act, and go on |
| Y | go on |
| B, Menu | pause |
| X | the lab |
| LB, RB | Focus |
| LT, RT | slower, faster |

| | |
|---|---|
| ![The title](docs/gallery/title.jpg) | ![In the vessel](docs/gallery/vessel.jpg) |
| The title: choose a difficulty, try the jets. | Down the vessel, after Kite's loggers. |
| ![Shrunk](docs/gallery/shrink.jpg) | ![Kite on the cable](docs/gallery/scene.jpg) |
| 1500 times smaller, inside the red cell. | Kite, found and on the cable. |
| ![The lab](docs/gallery/lab.jpg) | ![The result](docs/gallery/result.jpg) |
| The lab: a hemoglobin turns as its oxygen leaves. | Both crews home: the medal, and a fact with its source. |

## What is true, and what is arcade

The molecules are real: hemoglobin without oxygen (PDB 2HHB) and with it (2DN1). They stand
as close as in a red cell, and at the same scale as each other. One half of a hemoglobin
does turn by 14 degrees against the other when the oxygen leaves. After each rescue the
game tells one fact with its source: `docs/facts.md`.

The rest is arcade: a ship, a free way through the crowd, hemoglobins that stand still, the
openings and rings, drones, breathing the oxygen, the flow, the colours.

## Where it runs

Made and tested in VMD 2.1.0a4 and 2.0.1rc5 on a Mac; what needs no VMD is tested in Tcl 8.6
and 9 too. Where pictures take long the crowd is thinned by itself. Sound needs macOS. Not
tried on Linux or Windows.

## Commands and tests

`docs/commands.md` describes every command.

```sh
sh tests/run.sh odyssey                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh odyssey   # inside VMD too
```

The rules are those of the game's first version, held to it by recorded flights. The
sounds are made by `sounds/make_sounds.py`, the files in `structures/` by `tools/make_structures.py` from the Protein Data Bank's. MIT License
(`LICENSE`).
