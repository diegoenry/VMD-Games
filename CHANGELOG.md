# Changelog

What concerns all the games, newest first. Each game has its own changelog.

## 2026-12-27

- What two games wrote alike is in `shared/` once (a game plays as before):
  - `shared/vec.tcl` (`vmdgames::vec`): add, sub, mul, addscaled, dot, cross, len, dist2,
    dist. They were in `shared/foldpark/vec.tcl`, in Virus Assembler's `lib/vec.tcl`
    (`along` there is `addscaled` now), in the arcade part `view` and in the chain reader.
  - `shared/arcade`: a part `command` (a game's command: version, stop, press, release,
    pause, sound, calm, gamepad, records, gui, and what is said when it is asked wrongly), `fx` (sparks, rising
    words, the shake and the banner of a game on a canvas), `panel` (now also Stop, the best
    run, sound, calm, the keys' bind tag); `clock` and `loop` have the closing, the state
    and the choices of a drive; `canvas` tells Tk of a move only; `vmdgames::arcade::launch`
    starts a window game from a script. Drug Invaders had its own clock, canvas and window:
    it uses `loop`, `canvas` and `window`, as Kinesin Quest does.
  - `shared/foldpark/kit.tcl` (`foldpark::kit`): VMDKit's errors said as the game's, a
    molecule found by its name, the build run as a job, the listeners, a timer's step:
    FoldPark and RaceTrack each had them. A car as graphics items is `foldpark::carts::items`.
  - `shared/hotkeys.tcl`: `keeper` (a game's able, take, put_back: RaceTrack and Virus
    Assembler each had them), `below` and `tagged` (every part of a window hears the game's
    keys first: five panels each had the walk).
- Drug Invaders, Kinesin Run, Odyssey and Kinesin Quest use nothing of VMDKit any more, nor
  does `shared/arcade`: Tcl, Tk and VMD's own commands. `shared/arcade` has what they took
  from the kit: a line in VMD's console (`vmdgames::arcade::say`), files read and written,
  the records' JSON (part `records`), and a part `panel` for a panel of buttons. The records
  are where they were (`~/.vmdkit/<game>/records.json`). The tests still run in the kit's
  harness.
- Faster pictures in every game, the same ones: each game's changelog has the times. VMD
  has a script procedure in the place of Tcl's `lassign`, ten times slower (1 to 5 µs a
  call): code that runs for each picture, or in a loop of a build, no longer calls it
  (`AGENTS.md`, "Code that runs for each picture").
- `shared/arcade`: a colour is found in a dict (`stage`); a disc's triangles and a text's
  width are kept from one picture to the next (`screen`); sparks of one colour say it once
  (`bits`); no `lassign` in `view`, `bits`, `screen`, `track`.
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
