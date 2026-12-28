# Working on Kinesin Quest

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game. Shared code it uses: the parts `command`, `canvas`,
`fx`, `loop`, `pad`, `records`, `sound` and `window` of `shared/arcade` (with Drug Invaders).
It uses nothing of VMDKit.

```
kinesinquest.tcl     the package and its commands (namespace ::kinesinquest)
play.tcl             starts it from VMD's command line, or in wish
lib/level.tcl        the maps, drawn with letters              (pure Tcl)
lib/rules.tcl        one step of a level; says what happened   (pure Tcl)
lib/story.tcl        the signs and the facts                   (pure Tcl)
lib/drive.tcl        the screens and the keys; no Tk
lib/view.tcl         the level near the camera, and effects
lib/hud.tcl          gauges and cards
lib/records.tcl pad.tcl sound.tcl canvas.tcl gui.tcl   the shared parts, and what is this game's
art/, sounds/        made by tools/make_art.py and sounds/make_sounds.py
tests/               sh tests/run.sh kinesinquest, in the repository
```

- Measures are units, 48 to a tile, y down; the field is 1280 x 720 whatever the window's size.
- The rules say what happens, the others only listen. A new event goes into the list at the top of
  `lib/rules.tcl` and into `SOUNDS` in `lib/sound.tcl`.
- `tests/pilot.tcl` plays a level by itself. After a change of a jump or a map, run
  `tests/t0/first.tcl` (level 1) and `tests/t0/levels.tcl` (the others): the pilot must finish with its
  cargo, and every hidden cargo must still be reachable. The pilot shows that a level can be done, not
  that it is fun or fair.
- A sentence that says something true has its row in `docs/facts.md`, word for word.
- Never `update`: a test uses `update idletasks`, the game waits with `after`.
- Closed, the window is withdrawn, never destroyed: VMD's Extensions menu keeps its name for good.
