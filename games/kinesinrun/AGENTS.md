# Working on Kinesin Run

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game. Shared code it uses: `shared/hotkeys.tcl`, and
the parts of `shared/arcade` (each placed in this game's own namespace, where its state is;
with Odyssey): command, stage, records, sound, bits, screen, clock, keyboard, panel, track,
view. It uses nothing of VMDKit (`docs/decisions/0003`).

```
kinesinrun.tcl       the package and its commands (namespace ::kinesinrun)
play.tcl             starts it from VMD's command line
lib/course.tcl       the circuits, the path, the facts        (pure Tcl)
lib/rules.tcl        one step of the game; says what happened (pure Tcl)
lib/track.tcl        a run kept, for the replay               (pure Tcl)
lib/camera.tcl       where the eye is                         (pure Tcl)
lib/records.tcl      the best runs and the choices
lib/drive.tcl        the clock, the states, the keys
lib/stage.tcl        VMD's settings taken and put back; the game's molecules
lib/scene.tcl        the track, the cell, the runner, the objects
lib/effects.tcl      sparks, dust, trail, flashes
lib/hud.tcl          what the screen says
lib/sound.tcl        what is heard
lib/gui.tcl          the panel
sounds/, art/        the sounds and the script that makes them; the background
tests/               sh tests/run.sh kinesinrun, in the repository
```

- The rules say what happens, the others only listen: a mute or calm game is the same run.
- **Never `display update` in a tick**: `docs/decisions/0002-vmd-draws.md`.
- `graphics delete all` forgets a molecule's material: set it again after each emptying.
- `tests/fixtures/` holds the runs of the game's first version, as `tools/record_today.tcl`
  recorded them (that version is not in this repository); the rules must give the same.
