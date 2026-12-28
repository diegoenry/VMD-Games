# Changelog

What concerns all the games, newest first. Each game has its own changelog.

## 2026-12-27

- Of VMDKit 1.9.0 the repository carries what the games, their tests and their tools use:
  105 of the release's 160 files, 0.6 MB of 2.7, each as released. `tools/kit_needs.txt`
  names that part, `tools/kit.tcl trim` takes out the rest after a copy, and the rules
  suite fails when a file is there that nothing uses (`docs/decisions/0003`).

## 2026-12-26

- Kinesin Quest, a seventh game (`games/kinesinquest`): a platformer in 2D, four levels so far,
  for a controller or the keyboard.
- `shared/arcade` has three parts more, for a game in a window of its own: the window, its
  canvas and its clock; and `paint.py`, for drawing pictures. The other games do not use them.

## 2026-12-25
- Games open together that take the 3D window's keys (RaceTrack, Virus Assembler, Kinesin
  Run, Odyssey) give them back in any order: a game closed never keeps a key
  (`shared/hotkeys.tcl` keeps, for each key, the games holding it).
- A letter let go with Shift held is let go (`shared/arcade/keyboard.tcl`): its next press acts.

## 2026-12-23

- A key of the 3D window that was given another command during a game keeps it afterwards
  (`shared/hotkeys.tcl`).
- Reading a game controller is a part of `shared/arcade`, for Odyssey and Drug Invaders. Odyssey
  no longer needs Apple's developer tools for it.
- Odyssey's and Drug Invaders' windows are `.odyssey2` and `.druginvaders2`: they open beside
  the games' first versions.
- The tests delete no folder, and the runner empties old results instead of deleting them.

## 2026-12-22

- Drug Invaders, a sixth game (`games/druginvaders`): in 2D, for a controller or the keyboard.
- Odyssey, a fifth game (`games/odyssey`).
- The arcade parts it has in common with Kinesin Run are in `shared/arcade`, and Kinesin
  Run uses them there; it plays as before (`docs/decisions/0002`).

## 2026-12-21

- Kinesin Run, a fourth game (`games/kinesinrun`).

## 2026-12-18

- RaceTrack, Virus Assembler and FoldPark in one repository, with their histories.
- One copy of VMDKit 1.9.0, of FoldPark's vectors, curves, cars and chain reader
  (RaceTrack had renamed copies), of the code that takes the 3D window's keys, and of
  the tests' runner and structures (`docs/decisions/0001`).
