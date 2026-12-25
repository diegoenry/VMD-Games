# Drug Invaders' commands

`package require druginvaders` gives one command, `druginvaders`. Its errors have the codes
`{DRUGINVADERS USAGE}`, `{DRUGINVADERS VALUE}` and `{DRUGINVADERS STATE}`.

## `druginvaders gui`

Opens the window, with the game at its title, and returns the window's name. It needs Tk: VMD
with its windows, or `wish`.

## `druginvaders play ?level?`

The same, at a level: 1 Cadet, 2 Pilot, 3 Ace; without one, the one played last.

## `druginvaders press name`

A key or button goes down, by what it does: `left`, `right`, `up`, `down`, `X`, `Y`, `A`, `B`,
`dodge`, `blast`, `go`, `start`, `back`, `pause`, `sound`, `calm`. A direction or one of the
four buttons is held until it is released. `go` is Enter's and `start` the controller's Menu:
both go on, and `start` pauses a wave too, as `pause` does; `pause` also goes on from a pause.

## `druginvaders release name`

It goes up again.

## `druginvaders stop`

Closes the game and its window.

## `druginvaders status`

A dictionary: `state` (`closed`, `title`, `brief`, `play`, `paused`, `ending`, `clear`, `over`
or `result`), `level` (1 to 3), `sound` and `calm` (`on` or `off`), `gamepad`; in a run also
`stage` (1 to 9), `hearts`, `score`, `mult`, `blast` (full at 14), `slots` (button → drug)
and `result` (`score`, `medal`, `share` of the hits that were right, `lost` hearts, `stage`,
`best` row, `retries`).

## `druginvaders sound ?on|off?`

Turns the sounds and the music on or off, and returns which it is. Kept for the next time.
Sound needs macOS; elsewhere the game is silent and shows everything.

## `druginvaders calm ?on|off?`

On, nothing shakes, flashes or rumbles. The game is the same. Kept for the next time.

## `druginvaders gamepad ?on|off?`

Looks for a game controller, or stops; returns `off`, `starting`, `waiting` (none found yet),
`connected` or `failed`. The game looks for one by itself when it opens. It needs macOS, and
nothing to install.

## `druginvaders records ?clear?`

The best run at each level, level → `score`, `medal`, `share`, `stage`. `clear` forgets them.

## `druginvaders version`

Its version.
