# Kinesin Run's commands

```tcl
package require kinesinrun
```

A motor protein carries its cargo along a microtubule, in VMD's window. Each command has a
section headed by its call: `tests/t0/rules.tcl` fails when a command has none, or a
section names no command.

```tcl
kinesinrun gui           ;# the panel, which has the keyboard
kinesinrun play 1        ;# circuit 1, at its title
kinesinrun press go      ;# run
kinesinrun stop          ;# VMD as it was
```

Errors are `{KINESINRUN USAGE}` (a call written wrong), `{KINESINRUN VALUE}` (a value
refused) and `{KINESINRUN STATE}` (no game is open).

## `kinesinrun play ?circuit?`

Opens the game at the title of a circuit, 1 to 6; without one, the circuit played last, at
first circuit 1. While it is open the game has VMD's camera, background, lights, fog and the
keys of the 3D window; the molecules loaded are hidden. All of it is put back by `kinesinrun
stop`, however the game ends.

## `kinesinrun press action`

Does what a key does: `left`, `right`, `jump`, `mega`, `land`, `boost`, `go`, `pause` or
`flyover`. An action that means nothing at the moment does nothing.

## `kinesinrun pause`

Stops a run where it is, or goes on with it.

## `kinesinrun stop`

Closes the game and leaves VMD as it was found. Without a game, nothing.

## `kinesinrun status`

Where the game is, a dict. `state` is `closed`, `title`, `flyover`, `running`, `paused`,
`replay` or `result`; unless closed, there are also `circuit` (1 to 6), `name`, `length`
(metres), `goal` (the pickups a delivery needs), `pickups` (all there are), `s` (metres
run), `lane` (0 to 12), `life`, `atp`, `score`, `count` (the pickups held), `over` (`won`,
`lost` or empty), `cause` (what stopped a lost run), `medal`, `sound` (`on`, `off`, or
`none` where it cannot play) and `calm`.

## `kinesinrun sound ?on|off?`

Turns the sounds and the music on or off, and returns which it is. Kept for the next time.
Sound needs macOS; elsewhere the game is silent and says everything on the screen.

## `kinesinrun calm ?on|off?`

On, the view neither shakes nor zooms and nothing flashes. The runs are the same. Kept for
the next time.

## `kinesinrun records ?clear?`

The best delivery of each circuit, a dict: circuit → `score`, `count`, `medal` and `life`.
A better medal is better, then more points. `clear` forgets them. They are in
`KinesinRun/records.json` in `~/.vmdkit` (or in the folder `VMDKIT_HOME` names).

## `kinesinrun gui`

Opens the panel and returns its window. Closing the panel closes the game.

## `kinesinrun version`

The version.
