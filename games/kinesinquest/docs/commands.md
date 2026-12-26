# Kinesin Quest's commands

`package require kinesinquest` gives one command, `kinesinquest`. Its errors have the codes
`{KINESINQUEST USAGE}`, `{KINESINQUEST VALUE}` and `{KINESINQUEST STATE}`.

## `kinesinquest gui`

Opens the window, with the game at its title, and returns the window's name. It needs Tk: VMD
with its windows, or `wish`.

## `kinesinquest play level`

Starts a level (1 to 4) from its beginning, whether or not it was reached yet. The window must be open.

## `kinesinquest press name`

A key or button goes down, by what it does: `left`, `right`, `jump`, `duck`, `boost`, `shoot`, `put`,
`go`, `back`, `pause`, `sound`, `calm`. The first seven are held until they are released.
At the title `left` and `right` choose the level.

## `kinesinquest release name`

It goes up again.

## `kinesinquest stop`

Closes the game and its window.

## `kinesinquest status`

A dictionary: `state` (`closed`, `title`, `play`, `paused`, `ending`, `clear` or `over`), `sound` and
`calm` (`on` or `off`), `gamepad`; in a run also `level`, `lives`, `atp`, `big` and `legs`
(0 or 1) and `result`
(`score`, `medal`, `found` hidden cargoes, `lost` lives, `seconds`, `delivered`).

## `kinesinquest sound ?on|off?`

Turns the sounds and the music on or off, and returns which it is. Kept for the next time.
Sound needs macOS; elsewhere the game is silent.

## `kinesinquest calm ?on|off?`

On, nothing shakes, blinks or rumbles. The game is the same. Kept for the next time.

## `kinesinquest gamepad ?on|off?`

Looks for a game controller, or stops; returns `off`, `starting`, `waiting` (none found yet),
`connected` or `failed`. It needs macOS, and nothing to install.

## `kinesinquest records ?clear?`

The best run of each level, level → `score`, `medal`, `found`, `seconds`. `clear` forgets them.

## `kinesinquest version`

Its version.
