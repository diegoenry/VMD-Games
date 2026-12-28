# Odyssey's commands

```tcl
package require odyssey
```

A rescue in the blood that shrinks into a red cell, in VMD's window. Each command has a
section headed by its call: `tests/t0/rules.tcl` fails when a command has none, or a
section names no command.

```tcl
odyssey gui           ;# the panel, which has the keyboard
odyssey play 1        ;# the title, at the easiest difficulty
odyssey press go      ;# fly
odyssey stop          ;# VMD as it was
```

Errors are `{ODYSSEY USAGE}` (a call written wrong), `{ODYSSEY VALUE}` (a value refused) and
`{ODYSSEY STATE}` (no game is open).

## `odyssey play ?difficulty?`

Opens the game at its title, at difficulty 1 (Cadet), 2 (Pilot) or 3 (Ace); without one, the
difficulty flown last, at first 2. While it is open the game has VMD's camera, background,
lights, fog and the keys of the 3D window; the molecules loaded are hidden. All of it is put
back by `odyssey stop`, however the game ends.

## `odyssey press action`

Does what a key does: `left`, `right`, `up`, `down`, `act`, `faster`, `slower`, `focus`, `go`,
`pause`, `lab`, `1`, `2` or `3`. An action that means nothing at the moment does nothing.

## `odyssey pause`

Stops a flight where it is, or goes on with it; in the lab, goes back. Elsewhere it does
nothing.

## `odyssey stop`

Closes the game and leaves VMD as it was found. Without a game, nothing but the controller's
helper ends.

## `odyssey status`

Where the game is, a dict. `state` is `closed`, `title`, `flight`, `paused`, `scene`, `card`,
`lab`, `replay` or `result`; unless closed, there are also `difficulty` (1 to 3), `leg` (1 to
6), `s` and `length` (how far Finch is in the leg, and how far it goes), `air` (seconds),
`shields`, `charges` (of Focus), `done` and `quota` (of the leg's objective), `golds`,
`retries`, `score`, `medal`, `sound` (`on`, `off`, or `none` where it cannot play),
`gamepad` and `calm`.

## `odyssey sound ?on|off?`

Turns the sounds and the music on or off, and returns which it is. Kept for the next time.
Sound needs macOS; elsewhere the game is silent and says everything on the screen.

## `odyssey calm ?on|off?`

On, the view neither shakes nor zooms, nothing flashes, and the way into the cell is a fade.
The flights are the same. Kept for the next time.

## `odyssey gamepad ?on|off?`

Starts or ends the helper that listens to a game controller, and returns its state: `off`,
`starting`, `waiting` (no controller yet), `connected` or `failed`. It needs macOS. It ends with the game; when it ends, or the controller goes, in a flight the game pauses.

## `odyssey records ?clear?`

The best rescue at each difficulty, a dict: difficulty → `score`, `medal`, `route` and
`retries`. A better medal is better, then more points. `clear` forgets them. They are in
`Odyssey/records.json` in `~/.vmdkit` (or in the folder `VMDKIT_HOME` names).

## `odyssey gui`

Opens the panel and returns its window. Closing the panel closes the game.

## `odyssey version`

The version.
