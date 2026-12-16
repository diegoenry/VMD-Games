# Virus Assembler — design

2026-12-16. Approved by the owner, who also had it built before FoldPark's
contact game. Calls the owner did not make themselves are marked *(call)*.

The numbers were measured on a prototype of the rules, beside this document
in `2026-12-16-capsid/prototype.py`, playing whole levels on the real
lattices of the five shells. Where prose and prototype differ, the prototype is
what was measured.

![A piece coming in beside its place on the hepatitis B core](../../gallery/hepatitis-b.png)

*The game as built. (A mock-up stood here while the design was written. It had been
drawn with the help of CageMatch, so it was taken out.)*

## What it is, and why

The owner asked for "a virus assembly game, like a 3D tetris where we get the
subunits and one needs to fit them into places", using "the viral
structures/geometries, and animations" of CageMatch; and then for two modes,
because "one might need a calmer puzzle when things get too complicated".

You build a virus shell from its own pieces. Each piece is two to four
capsomers, rings of five or six protein chains, joined as they are in the
real shell. You turn the shell, turn the piece, and dock it where it fits and
holds. When the last gap closes, what you have built is the virus.

It teaches by its rules: in these shells the rings of five go in twelve
places and nowhere else; a compact edge holds and a ragged one falls apart; a
bigger shell is the same twelve pentamers with more hexamers between them.

## Goals

1. **A real puzzle on real shells**, always solvable.
2. **Two modes**, and a way from one to the other in the middle of a level.
3. **Docking well beats docking fast**, in both modes.
4. Real protein on screen, smooth to turn.
5. Five levels, from a minute to several, each a shell worth knowing.
6. Levels from other shells, with the game's own level maker.

### How we know it worked

Tests, with scripted players in the rules: *best* docks where the most bonds
are, *glance* takes the best of three places, *anywhere* does not look. 200
deals of each level:

| Level | Places that fit, first quarter → last | Calm, pieces: best / glance / anywhere | Clock, time when closed: glance, 7 s a piece | Clock: anywhere, 4 s a piece |
|---|---|---|---|---|
| Encapsulin, T = 1 (12 capsomers) | 30 → 1 | 4 / 4 / 5 | 29 s | 19 s |
| Cowpea chlorotic mottle virus, T = 3 (32) | 21 → 1 | 12 / 15 / 27 | 132 s, 2% lost | 185 s, 28% lost |
| Hepatitis B core, T = 4 (42) | 18 → 2 | 16 / 21 / 43 | 197 s, 6% lost | 290 s, 54% lost |
| HK97 prohead, T = 7 (72) | 21 → 3 | 27 / 41 / 91 | 397 s, 14% lost | 639 s, 74% lost |
| HIV-1 cone, both ends (70 of 198) | 39 → 3 | 26 / 33 / 54 | 294 s, 1% lost | 403 s, 16% lost |

(Places: the median over the pieces dealt while more than three quarters of
the sites, or less than one quarter, are open.)

- Every piece dealt fits somewhere; every calm level can always be finished.
- On levels 2 to 5, in both modes: *best* does better than *glance* and
  *glance* better than *anywhere*, in pieces, in time, in medals and in games
  lost, though *anywhere* is nearly twice as fast with its hands.
- Level 1 teaches the keys. It has too few capsomers to be lost, and there
  looking hardly pays.

The seconds a player takes are a guess. Real players set the pace, by play,
before release.

## Non-goals

- A simulation of assembly: no kinetics, no energies in kcal/mol.
- Shells that close wrongly. A piece that does not fit cannot be docked.
- Sound, gamepads, multiplayer.
- Changes to CageMatch.

## Anti-goals

- Anything of the user's changed and not put back (molecules, views, display,
  hotkeys).
- A dead end, or a loss by bad luck: the rules have no dice but the shape of
  the next piece.
- Teaching something false. The help says what is the game's and not
  nature's: there is no scaffold of outlines in life, and of these five only
  HK97 is known to build from ready-made rings; the others grow from smaller
  pieces, mostly dimers.

## Approaches considered

**What you place.**

1. Single chains or dimers: what really happens in most shells, but 240
   places on hepatitis B, all alike: long and no puzzle.
2. **Pieces of 2–4 capsomers** *(chosen: call)*. Only about one in ten of all
   sites and turns takes a given piece, because rings of five must land where
   rings of five belong. 4 to 27 pieces a level.
3. The flat net instead of the shell. A jigsaw; it loses the 3D.

**Where they go.**

1. Free growth, the piece bonding anywhere. Truer, and mostly a way to build
   things that never close.
2. **The shell's own lattice as a frame of outlines**, pieces locking into it.
   *(chosen: call)*

**What comes next.** Pieces drawn at random leave even a careful player
stuck: T = 3, 4 and 7 were finished in 22%, 7% and 12% of games. So **every
piece is cut from the gaps that are left**, and always fits somewhere.

## The design

### The lattice and the pieces

A level is the shell's capsomers, each with its ring size (5 or 6) and its
neighbours in order. A **site** is empty or holds a capsomer. A **piece** is 2
to 4 capsomers and how they join; it can be turned, one step for each
neighbour, about its **first capsomer**, the one the cursor holds. It fits at
a site and a turn when every capsomer of it lands on an empty site of its own
ring size and number of neighbours, and, once the shell is begun, at least
one touches it. (In these five levels ring size and neighbours are the same
number. They are kept apart because papillomavirus is 72 rings of five, 60 of
them with six neighbours, and goal 6 invites it.)

A new piece is cut from the empty sites, starting beside the shell, so it
fits at least there. Sizes come from a bag of 2, 3, 3 and 4, filled again
when it is empty, so that luck stays small; when only smaller gaps are left,
so are the pieces. The piece after it is shown too. If that one no longer
fits anywhere when its turn comes, it is exchanged for one that does, and the
screen says so (5–9% of the time on levels 2 to 5).

**The deal.** A new game is a new deal, from a new seed. "Start again" (R)
plays the same seed: the same moves get the same pieces. Because pieces are
cut from the gaps the player leaves, there is no fixed list of them to store.

A level opens on the empty frame: the first piece may go anywhere it fits. (The
cone opens on its built body.)

### Bonds, trembling, falling

Each capsomer has a **bond** with each neighbour that is there. A piece holds
when the bonds it makes with the rest come to at least 1.5 for each of its
capsomers. One with fewer **trembles**. If the next docking does not bring it
enough, it **falls off**, and its capsomers are loose again.

This is the same in both modes and on every level, has no chance in it, and is
shown before you dock: the place under the cursor says its bonds, and whether
the piece will hold. Nothing falls until the player has three pieces on, nor
from a closed shell.

### The two modes

| | Clock | Calm |
|---|---|---|
| Pressure | protein keeps arriving; what has come and is not built is **loose**. More than 20 loose capsomers clump, and the level is lost (encapsulin has only 12, and cannot be) | none. Nothing happens until you dock |
| Time | counts | not shown |
| Undo | no | Z, as far back as you like: the shell, the piece count and the next pieces are as they were |
| Hint | no | H lights the best place; it counts as one more piece, for good: no undo takes that back |
| Score | the time to close, and 10 s for every piece that fell | the pieces used, and the hints |
| Can be lost | yes | no |

**From clock to calm**: T, at any moment *(the owner's "when things get too
complicated")*. The clock stops, all the protein still missing is there to
use, the shell and the piece stay as they are, and the level goes on calm and
is scored calm, with the pieces used so far. It does not go back, so a clock
record is always a whole level against the clock; nor does undo go back
before the switch. The clock mode also offers it by itself when the loose
protein passes 16.

**Why falls cost time.** Without it the player who docks anywhere, fast, took
more clock medals than the one who looks.

**Arrival.** A level starts with 6 loose capsomers. More arrive at the
level's pace until the whole shell's worth is there: 0.30 a second for
encapsulin, then 0.25, 0.21, 0.18, and 0.22 for the cone. There are never
fewer than 4 loose, so a fast player never waits. A fallen piece is loose
again: building badly is what makes the pile grow. The loose protein is seen
drifting round the shell, and as a gauge.

The piece in your hand waits for you; it is the pile that does not *(call:
pieces do not fall on a timer of their own, which would punish looking)*.

### Medals and records

Each level has a **par**, the median of the pieces *best* needs over 200 deals
(4, 12, 16, 27, 26), worked out when the level is made and stored in it.

| | Clock | Calm |
|---|---|---|
| Gold | par × 6 seconds | par + 10%, rounded up |
| Silver | par × 12 seconds | par + 40%, rounded up |
| Bronze | closed | closed |

*Best* takes calm gold in 96–100% of deals, so the luck of the deal seldom
costs a medal. *Glance* takes mostly silver and bronze; *anywhere*, on levels 2
to 5, mostly bronze.

Best time, fewest pieces and medals are kept between sessions, a set for each
mode, in the kit's folder (`vmdkit files home`), under the level file's
SHA-256. They are written and read as RaceTrack's records are (its
`lib/race.tcl`), damaged files set aside.

### On screen

- **The shell**: each docked capsomer drawn as protein, a smooth surface on
  its α carbons, pentamers orange, hexamers blue. Empty sites are thin
  outlines, so you can see through to the far side.
- **The cursor**: the outline of the place the piece would take, green when it
  fits and holds, yellow when it fits and will tremble, red when it does not
  fit, with its bonds in words.
- **The piece** hangs beside its place, a little outside the shell, seen from
  about 60° off the site's axis. Head-on it hides the gap; from the side you
  see both, and into the shell. Docking slides it home in a quarter of a
  second.
- **The view** turns so that the cursor's site is always seen that way. The
  mouse turns everything freely, as always in VMD; the next cursor key brings
  the view back.
- **On top**: level, mode, time or pieces used, par, the loose gauge, the next
  piece, and the **net**: the shell unfolded flat, filling in as you build,
  with the cursor on it.
- **Closing**: the shell turns once, with its name, T number, capsomers,
  chains and medal. **HK97 then matures**: the prohead you built (3E8K) swells
  and goes thin into the head (1OHG), each chain moved rigidly and
  bent from one entry's shape to the other's. (Not yet tested.)

Like RaceTrack's, the text and the net are molecules of their own, fixed
(`mol fix`) so that neither the mouse nor the game's camera moves them. The
cone's net overlaps itself in five places; on that level the map shows its
two ends instead, each seen along the axis.

### Keys

Every control is one press, so they work in VMD's 3D window and in the game's
own window alike (`user add key`, the user's hotkeys put back after).

| Key | Does |
|---|---|
| ← → ↑ ↓ or A D W S | the cursor to the next site that way |
| Q E | turn the piece |
| Space | dock |
| T | from clock to calm |
| Z, H | undo, hint (calm) |
| P, R, Esc | pause (the shell hidden, in clock mode), start again, stop |

The cursor visits the sites where the piece's first capsomer could stand with
some capsomer of the piece touching the shell: the right kind of site, no
further off than the piece is long. That is 7 to 22 sites, and always includes
every place that fits. About a third of the turns there do; the question is
which one holds.

### The levels

| | Entry | Built | Why it is there |
|---|---|---|---|
| 1 | 3DKT, encapsulin | 12 pentamers | learn the keys; a shell that is no virus |
| 2 | 1CWP, cowpea chlorotic mottle virus | 32 capsomers | the first hexamers |
| 3 | 1QGT, hepatitis B core | 42 | spikes; a human virus |
| 4 | 3E8K then 1OHG, HK97 | 72 | a handed lattice: the pentamers are a knight's move apart; maturation. The two entries have the same lattice and hand (checked), and the shell grows from 246 to 292 Å in radius |
| 5 | 3J3Y, HIV-1 | 70 of 198: the body is built, both ends are open | a shell that is no sphere. Five pentamers close the narrow end; the wide end has seven, two of them already in the body: where do the last five go? |

All levels can be played from the start *(call: nothing is locked)*.

**Level files.** The game's own level maker writes them, and the game reads
them. `tools/make_level.tcl` runs in VMD. It is written for this game from
the geometry alone and **contains, calls and adapts nothing of CageMatch**
(the owner's decision: CageMatch is GPL-3, the games are MIT). What it needs is
little:

- the shell built from the entry's own coordinates and its BIOMT matrices (an
  mmCIF reader for 3J3Y, whose chains are all in the file);
- rings: chains grouped round the points where five or six of them meet,
  found from the distances between the same residues of different chains;
- neighbours: rings whose centres are nearest, checked to make a closed
  surface (V − E + F = 2);
- outlines where three rings meet, and the net by opening the surface along a
  tree of its edges.

It writes one file with

- the capsomers: centre, ring size, neighbours in order, outline;
- the net's faces;
- the α carbons of each *different* chain once, and for every chain which one
  it is and the matrix that places it. A chain that no stored one matches
  within 1 Å is stored itself. (On the cone that is every chain: 272,000
  α carbons, 1.7 MB compressed. The other four need 264 to 1,400.);
- for HK97, the second state's matrices and chains;
- name, entry, T, pace, par (worked out by *best*), open sites, the sources.

Files are data, checked and never evaluated; a damaged one is refused with
its reason. The five come with the game. The same script makes a level of any
shell it can read, and `virusassembler play <file>` plays it.

**Licence.** MIT, like all the games (the owner's decision). PDB entries are
free to use; each level names its entry and the paper. The lattices the
prototype was first run on had been exported with CageMatch. They are not in
this repository: the game's own level maker writes those the prototype reads
now, and was checked against the first ones as numbers only.

### Commands

`virusassembler`, with errors `{VIRUSASSEMBLER USAGE|VALUE|STATE}`.

| Command | Does |
|---|---|
| `levels` | the levels: name, capsomers, par, records |
| `play ?level? ?-mode clock\|calm?` | start; calm when no mode is given *(call)* |
| `calm` | from clock to calm |
| `pause`, `resume`, `restart`, `stop` | `stop` gives the view back |
| `move left\|right\|up\|down`, `site n`, `turn ?1\|-1?` | the cursor and the piece |
| `dock`, `undo`, `hint` | |
| `status` | mode, time, pieces, loose, bonds here, fits, holds, left |
| `records ?clear?`, `gui`, `clear`, `version` | |

### The window

Level and mode, Play/Pause, Calm, Undo, Hint, Start again, Stop; a board of
medals for both modes; a line of keys; a short page on the shell being built.
Under Extensions › Visualization › Virus Assembler.

### The code

A plugin of its own, `VMD-VirusAssembler`, made with VMDKit's scaffold, in its own
repository, with the three tiers of tests its siblings have.

| File | |
|---|---|
| `lib/level.tcl` | pure: reads and checks a level file |
| `lib/pieces.tcl` | pure: lay, cut, places, deal (the prototype's) |
| `lib/game.tcl` | pure: a game's state, the modes, trembling, undo, score, medals |
| `lib/players.tcl` | pure: best, glance, anywhere, for the tests and for par and hints |
| `lib/scene.tcl` | the shell, the cursor, the piece, the loose protein, closing, maturation |
| `lib/hud.tcl`, `lib/records.tcl` | after RaceTrack's `hud.tcl`, `hotkeys.tcl` and the records of `race.tcl`, which are built first; rewritten for this game, not copied |
| `lib/play.tcl`, `lib/gui.tcl` | the clock, the view, the keys; the window |
| `tools/make_level.tcl` | a level from a shell, with the game's own geometry |

### Budgets

Measured in the mock-ups: a capsomer more takes 17 ms to draw, a frame 3 ms
on hepatitis B, 10 to 30 ms on HK97 and the cone. So: a docking under 100 ms,
the cursor under 20 ms, a level open in 3 s (the cone, whose body is drawn
once as one surface, in 12 s with its progress shown).

### Tests

- **Pieces**: every piece dealt fits; lay and cut agree on all five lattices;
  a piece turned all the way round is back where it was; a T = 1 and a T = 3
  lattice made by hand, with the places counted by hand.
- **The rules**: trembling, saving, falling; undo to the start, and start
  again, give the same pieces for the same moves; a hint stays counted; loose
  plus built is always the material arrived; never a dead end, over 1,000
  games a level; the cursor always visits a place that fits.
- **The balance table** above, and **the same games as the prototype's** from
  recorded deals.
- **The modes**: calm never loses; the switch keeps shell, piece and count,
  frees the rest of the protein, bars undo from going back over it, and its
  score goes to calm only.
- **Level files**: the five read; damaged ones refused; the level maker run
  again in VMD on encapsulin gives the file that is shipped.
- **VMD as found** after stop, window closed, a molecule deleted, a failure.

## Left to the builder

- How a piece is drawn off the shell, where its capsomers' true angles differ
  a little from site to site.
- The look of trembling, falling and the loose protein.
- Surface settings for each level; the exact view angle.
- The pace of the clock, after real play, so long as the table's order holds.

## What the fresh reader asked, and where it is answered

A reader who had not seen the project checked this document and ran the
prototype. They found that clock medals went to the player who did not look
(*The two modes*: falls now cost time), and asked whether a level is always
the same deal (*The lattice and the pieces*) and what undo gives back (*The
two modes*). They also found that the cone's entry, net and file size need
care, and that twelve places for rings of five is not true of every virus.

## Later

- An endless mode; pieces of five; a level where a drug blocks sites.
- Levels made inside the game from a shell that is loaded.
- Corkscrew viruses: helical shells have no five-fold sites and need rules of
  their own.

## Calls made in this design (not the owner's)

1. A plugin and repository of its own. (The name, Virus Assembler, is the
   owner's; the document was first written for "ShellGame".)
2. Capsomers as the unit, and the lattice as a visible frame.
3. Pieces wait in the hand; the pressure is the loose protein.
4. Trembling, not chance, decides what falls; the same in both modes.
5. Calm is the mode when none is asked for.
6. Time scores the clock mode, with 10 s for each fall; pieces the calm one. A
   hint costs a piece for good; undo gives pieces back, so a puzzle may be
   worked out by trying.
7. No level is locked. A new game is a new deal; R repeats it.
8. Levels shipped as data files.
9. Built after RaceTrack's circuit; and, by the owner's word, before
   FoldPark's contact game.
