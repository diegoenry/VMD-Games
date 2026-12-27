# Working on Drug Invaders

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game. Shared code it uses: the parts
`records`, `sound` and `pad` of `shared/arcade`.

```
druginvaders.tcl     the package and its commands (namespace ::druginvaders)
play.tcl             starts it from VMD's command line, or in wish
lib/targets.tcl      the proteins, their drugs, the bosses     (pure Tcl)
lib/stages.tcl       the nine stages, places and ways in       (pure Tcl)
lib/rules.tcl        one step of a run; says what happened     (pure Tcl)
lib/story.tcl        what is told of each, the levels          (pure Tcl)
lib/records.tcl      the best runs and the choices
lib/drive.tcl        the clock, the screens, the keys; no Tk
lib/pad.tcl          a game controller (shared/arcade/pad.tcl, pad.js)
lib/sound.tcl        what is heard
lib/art.tcl          the pictures, cut from a sheet
lib/view.tcl         the field: what is said again each picture stays
lib/hud.tcl          gauges, screens and cards
lib/gui.tcl          the window and the keyboard
art/, sounds/        what is seen and heard; tools/ and sounds/ have what makes them
tests/               sh tests/run.sh druginvaders, in the repository
```

- The field is 1280 x 720, y down, whatever the size of the window: only view and art know that.
- The rules say what happens, the others only listen: a mute or calm game is the same game.
  A new event is added to the list at the top of `lib/rules.tcl`, and heard in `lib/sound.tcl`.
- `tests/pilot.tcl` plays whole runs. After a change of a number in the rules, look at what it
  says of the three levels (`tests/t0/pilot.tcl` prints it).
- A sentence that says something true has its row in `docs/facts.md`, word for word.
- Never `update`: a test uses `update idletasks`, the game waits with `after`.
- Closed, the window is withdrawn, never destroyed: VMD's Extensions menu keeps its name for good.
