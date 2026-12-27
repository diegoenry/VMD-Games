# Virus Assembler's commands

```tcl
package require virusassembler
```

Build a virus shell from its own pieces, against the clock or calmly. Each
command has a section headed by its call: `tests/t0/rules.tcl` fails when an
exported command has none, or a section names no command.

The window does all of this too (`virusassembler gui`). From a script:

```tcl
virusassembler play 3 -mode calm     ;# hepatitis B
virusassembler move right            ;# the cursor to the next site
virusassembler turn                  ;# the piece, one step
dict get [virusassembler status] fits
virusassembler dock
virusassembler stop                  ;# VMD as it was
```

Errors are `{VIRUSASSEMBLER USAGE}` (a call written wrong), `{VIRUSASSEMBLER
VALUE}` (a value refused) and `{VIRUSASSEMBLER STATE}` (not now: no game, paused,
over).

## `virusassembler levels`

The levels that come with the game: for each a dict of `number`, `name`, `T`,
`entry` (in the Protein Data Bank), `capsomers` (to be built), `par` (the pieces a
good player needs), and `clock` and `calm`, what was won there: `{best medal n
games}`, the best score, the medal, the pieces of the best game and the games
finished.

## `virusassembler play ?level? ?-mode clock|calm?`

Start a game. The level is its number (1 to 5; 1 when not said), its entry
(`1QGT`), its name or the beginning of it, or a level file (`docs/levels.md`).
Calm when no mode is said. Each game is a new deal.

While a game is on, VMD is the game's: your molecules are hidden, the display has
a dark sky, and the 3D window's keys play. However the game ends, all of it is
put back as it was. A RaceTrack race or a FoldPark ride going on is ended first.

**The rules.** A piece is two to four capsomers, rings of five (orange) or six
(blue) chains, cut from what is still missing, so there is always a place for it.
It docks where each capsomer lands on an empty site of its own ring size, next to
what is built. Every neighbour it finds there is a bond. A piece that has fewer
than 1.5 bonds for each of its capsomers **trembles**. If the next docking does
not give it enough, it falls off. The first two pieces are not judged. The screen says
before each docking whether the piece will hold, bonds to a piece about to fall
already taken off.

| | clock | calm |
|---|---|---|
| Pressure | protein keeps arriving; with more than 20 loose capsomers it clumps, and the game is lost | none |
| Score | the time, and 10 s for each piece that fell | the pieces used, and the hints |
| Gold | par × 6 seconds | par + 10%, rounded up |
| Silver | par × 12 seconds | par + 40%, rounded up |
| Bronze | closed | closed |

## `virusassembler calm`

From the clock to calm, in the middle of a game: the clock stops, all the protein
still missing is there, the shell and the piece stay as they are. From then on
the game is scored calm, with the pieces used so far. There is no way back.

## `virusassembler pause`

Pause. Against the clock the shell is hidden meanwhile.

## `virusassembler resume`

Go on after a pause.

## `virusassembler restart`

The same deal from the beginning, in the mode it was begun: the same moves get the
same pieces.

## `virusassembler stop`

End the game, VMD as it was before it. A game not finished is not kept.

## `virusassembler move left|right|up|down`

The cursor to the next site that way on the screen, of those the piece in hand may
stand on. The view turns with it, so that the site is always seen from the side.

## `virusassembler site n`

The cursor to site `n`, for scripts. Sites count from 0, as in the level's file. Not
every site will do: the piece's first capsomer must match it, and the piece must
reach the shell from there (`{VIRUSASSEMBLER VALUE}` names those that will).

## `virusassembler turn ?steps?`

Turn the piece about its first capsomer: one step, or so many; negative the other
way.

## `virusassembler dock`

Dock the piece under the cursor. `{VIRUSASSEMBLER STATE}` where it does not fit. A
script need not wait for what is still moving.

## `virusassembler undo`

Calm only: the game as it was before the last docking, as far back as the beginning
or the switch to calm. Hints asked for stay counted.

## `virusassembler hint`

Calm only: the cursor goes to a place where the piece holds, if there is one, with the
most bonds. It costs a piece, for good; asked again in the same turn, nothing more.

## `virusassembler status`

A dict of `level`, `entry`, `mode`, `state` (`playing`, `paused`, `closed`, `lost`,
or empty without a game), `time` (s), `pieces`, `hints`, `fell`, `loose`, `left`
(capsomers to build), `site` and `spin` (the cursor), `fits`, `bonds` and `holds`
(the place under it), `par`, `score`, `medal` and `best` (in this mode, before this
game).

## `virusassembler records ?clear?`

What was won on each of the five levels: a list of `{name clock calm}`, as `levels`
has it. `clear` forgets it all, the records of your own levels too. Records are kept between sessions in
`VirusAssembler/records` of VMDKit's folder (`~/.vmdkit`), under the level file's
SHA-256: a level changed is another level.

## `virusassembler gui`

The window: the level and the mode, the buttons, what was won on each shell, and a
page about the shell chosen. Also under Extensions › Visualization › Virus
Assembler. During a game, Play is Pause, and pressed again it goes on with that game (a
shell chosen meanwhile waits for the next one). Closing the window ends the game.

The keys work in it, and during a game in VMD's 3D window too:

| Key | |
|---|---|
| ← → ↑ ↓ or A D W S | the cursor to the next place that way; held, on and on |
| Q E | turn the piece; held, on and on |
| Space or F | dock |
| T | from the clock to calm |
| Z, H | undo, hint (calm) |
| P | pause, or go on |
| R | start again: the same deal |
| Esc | stop, and VMD as it was |

VMD cannot give the space bar a command in its 3D window. F docks there, and so does
Space once another key was pressed and this window is open: it has the keyboard from
then on. VMD does not say either whether a key is held there, so the same key within
half a second counts as held.

## `virusassembler clear`

As `stop`: the game ended, everything of its own gone.

## `virusassembler version`

Virus Assembler's version.
