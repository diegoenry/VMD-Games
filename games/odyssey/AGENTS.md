# Working on Odyssey

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game. Shared code it uses: `shared/hotkeys.tcl`, and the parts of `shared/arcade` (each placed in this game's own namespace,
where its state is): command, stage, records, sound, bits, screen, clock, keyboard, panel, pad,
track, view. It uses nothing of VMDKit (`docs/decisions/0004`).

```
odyssey.tcl          the package and its commands (namespace ::odyssey)
play.tcl             starts it from VMD's command line
lib/legs.tcl         the legs and how they are laid out       (pure Tcl)
lib/rules.tcl        one step of a leg; says what happened    (pure Tcl)
lib/rescue.tcl       six legs: score, medals, Focus           (pure Tcl)
lib/track.tcl        a leg kept, for the replay               (pure Tcl)
lib/camera.tcl       where the eye is                         (pure Tcl)
lib/story.tcl        every word of the game, the facts        (pure Tcl)
lib/records.tcl      the best rescues and the choices
lib/drive.tcl        the clock, the states, the keys
lib/stage.tcl        VMD's settings taken and put back; the game's molecules
lib/world.tcl        what is seen of a state: the worlds and the way between them
lib/vessel.tcl       the vessel, its wall and its cells
lib/cell.tcl         the red cell: the crowd, the obstacles, the oxygen
lib/craft.tcl        Finch, Kite, the equipment, the rings
lib/lab.tcl          the molecules to look at
lib/effects.tcl      sparks, streaks, flashes
lib/hud.tcl          what the screen says
lib/sound.tcl        what is heard
lib/pad.tcl          what the buttons of a game controller do
lib/gui.tcl          the panel
structures/, sounds/ the molecules and the sounds; tools/ and sounds/ have what makes them
tests/               sh tests/run.sh odyssey, in the repository
```

- The world is the rules' space: x right, y up, forward is -z. A thing at s is at z = -s.
- The rules say what happens, the others only listen: a mute or calm game is the same flight.
- **Never `display update` in a tick**: `docs/decisions/0002-vmd-draws.md`.
- The crowd is one bead a residue, copied by `mol addinstance`; see `docs/decisions/0003-the-crowd.md`.
- `graphics delete all` forgets a molecule's material: set it again after each emptying.
- `tests/fixtures/` holds flights of the game's first version, as `tools/record_today.tcl`
  recorded them (that version is not in this repository); the rules must give the same.
