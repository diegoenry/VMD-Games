# RaceTrack's commands

```tcl
package require racetrack
```

Race round a protein: its chain laid out as a closed circuit, driven against
the clock. Each command has a section headed by its call: `tests/t0/rules.tcl`
fails when an exported command has none, or a section names no command.

A script builds a circuit and races on it:

```tcl
set m [mol new 1ubq.pdb waitfor all]
racetrack build -mol $m -mutations "K48L"   ;# the circuit drawn under the structure
racetrack drive                             ;# the lights, then the race
racetrack input throttle on                 ;# (the window's ↑ key)
racetrack stop                              ;# the view as it was
racetrack clear                             ;# VMD as it was
```

Errors are `{RACETRACK USAGE}` (a call written wrong), `{RACETRACK VALUE}`
(a value refused) and `{RACETRACK STATE}` (nothing built yet).

## `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-laps auto?`

**Build a circuit.** Lay a protein chain of a molecule loaded in VMD out as a closed racing circuit and draw it under the structure. Returns the number of the road's molecule.

| Option | Default | |
|---|---|---|
| `-mol` | `top` | **Molecule** (a molecule: top, its number or its name). The molecule whose chain is raced. |
| `-piece` |  | **Chain** (text). The chain or segment to race, as racetrack pieces labels it (chain A, segment PROA); empty: the first protein chain. |
| `-mutations` |  | **Mutations** (text). Mutations made to the chain before it is raced, like K48R A28V (the residue's letter, its number, the new letter), separated by spaces or commas. One to a big hydrophobic residue adds a pickup, one away from it takes one. |
| `-flex` | `auto` | **Flexibility** (one of `auto` (Auto), `bfactor` (B-factor), `plddt` (pLDDT), `trajectory` (Trajectory), `none` (None)). Where the road sways and slips: from a trajectory's motion, the pLDDT of a predicted model, the B-factor, or nowhere. Auto: the trajectory when there are frames, pLDDT for a file named like a predicted model, else the B-factor. |
| `-color` | `ss` | **Colour** (one of `ss` (Structure), `flex` (Flexibility)). The road's colours: secondary structure (VMD's Structure colours) or flexibility (VMD's colour scale). |
| `-laps` | `auto` | **Laps** (one of `auto` (Auto), `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`). The laps of a race. Auto: about 3.5 km of them, 3, 2 or 1. |

**The circuit.** Helices and strands are straights, loops are corners, and the
start straight joins the chain's two ends. A corner turns by the real angle
between the elements either side of it; whether it turns left or right is
chosen so that the road never meets itself. The road is 12 m a residue (less
on chains of more than 160 residues, 6 m from 320), drawn at 1/1.65 Å a metre,
the size of FoldPark's cars. It lies 6 Å under the lowest α carbon, in the
protein's plane, with the protein over the middle of its infield, and is seen
in the protein's view.

- **Loops** stand on helices of 8 residues or more: the longer the helix, the
  larger the loop (6 to 12 m of radius). The engine does not pull in a loop;
  the run-up must do, 67 to 95 km/h at its foot, or boost.
- **Jumps** are at gaps in the model (α carbons more than 4.2 Å apart): an 8°
  ramp and a break of 6 m and 1 m a missing residue, at most 14 m.
- **Hills** follow burial: the road dips where the chain is buried.
- **Soft road** is where the chain is flexible: it sways, has no kerbs, and
  grips up to 40% less.
- **Pickups** stand on the big hydrophobic residues (Val, Leu, Ile, Met, Phe,
  Trp), on the side their side chain points.

What is not true of the protein: its ends are not joined; a corner may turn
the other way than the chain does; the ring adds its 360° to the corners; a
few corners are eased where the road would come too close to itself.

A mutation whose residue is not in the chain, or is another amino acid, is
refused before anything is drawn (`{RACETRACK VALUE}`: `A48R: residue 48 is
LYS (K), not A`). MD residue names count as their amino acid (HSD, HIE, … are
H; MSE is M). A residue with an insertion code cannot be named: the first
residue with that number is taken.

The road is drawn in a molecule of RaceTrack's own (`RaceTrack road
<molecule>:<chain>`), reused when you build again; soft road, when there is
any, in two more (`RaceTrack flex …` at rest, `RaceTrack sway …` the stretches
near the car). RaceTrack's own molecules are refused as a source, as is a
molecule with no coordinates yet and a chain of fewer than 8 residues.

## `racetrack pieces ?mol?`

The chains a molecule offers to race: a list of `{key label count
isNucleic}`, one a chain or segment. A label is what `racetrack build
-piece` takes.

## `racetrack drive`

Start a race, or go on after `racetrack pause`. The car stands 10 m before
the line; the lights take 3 seconds, and the throttle is dead until they go
out. `{RACETRACK STATE}` before a build.

With the `chase` and `cockpit` cameras every molecule's view follows the car,
under a sky and a haze of the race's own (two of VMD's colours, 31 and 32, are
lent for it), and the axes are hidden. An orange ball on the structure is at the
residue the car is on. When the race ends, by `racetrack stop` or any other way,
the views, the display's settings, the colours and the 3D window's keys are as
they were (a race ended in the `overview` camera leaves your view as you last
turned it). A FoldPark ride going on is left first: both move every molecule's
view.

The car: throttle 9 m/s² up to 144 km/h, brake 20. A bend asks v²·curvature of
the road's grip (17 m/s²): the road gives a little under half by itself, the
wheel the rest, and beyond it the car runs wide. The inside of a bend is
shorter. Grass, from 3.6 m off the middle, slows the car to 25 km/h; the fence
at 6.5 m takes 85% of its speed. A loop or a jump taken too slowly is a fall:
2.5 s, and the car rolls again at 65 km/h, 60 m before.

The keys are listed under `racetrack gui`. From a script, `racetrack input`
holds them.

## `racetrack pause`

Pause the race: the car and the clock stop, the camera stays. `racetrack
drive` goes on.

## `racetrack stop`

End the race: VMD's display and keys as they were before `racetrack drive`, the
cars, the pickups and the maps gone, the circuit still there. `racetrack drive`
starts a new race.

## `racetrack reset`

A new race, from the lights.

## `racetrack camera ?chase|cockpit|overview?`

The camera: `chase` (behind and above the car), `cockpit` (the driver's
eye) or `overview` (your own view: the car drives in it). With none, the
current one.

## `racetrack car ?name?`

The car: one of FoldPark's five, `comet`, `pulse`, `nova`, `skylark`,
`orbit`. With none, the current one.

## `racetrack map ?on|off?`

The two maps on the screen: the circuit, with your car (red), the rival's
(silver), a ring at each loop and a notch at each jump; and the fold as it lies
seen from above, with a bead at the residue you are driving over, named under
it. Both are coloured by secondary structure. With no argument, `on` or `off`.

The rest of the screen stays: the lap and the race's time, your best race, the
seconds to the rival's ghost (`-` when you are ahead), the speed, the boost, and
at the finish a card with the time, the best lap and the medal. They are there
with the `chase` and `cockpit` cameras; `overview` is your own view of VMD, and
nothing is put in front of it.

## `racetrack rival ?auto|flat-out|careful|expert|best|off?`

Whom you race: a see-through car that drives its whole race beside yours,
from the same lights, and can be driven through. Three scripted drivers have
your car and your rules, and no boost:

- `flat-out` never brakes; beat it for bronze;
- `careful` corners at 90% of what the grip allows; silver;
- `expert` at all of it, on the inside line; gold.

A medal takes every rival before it too: on a short chain the flat-out driver
may be faster than the careful one, and silver then means beating both.

`auto` (at first) is the slowest of them you have not beaten on this circuit,
then your own best race. A name chooses one, `best` your own best race, `off`
nobody. With none, the current choice.

Their races are worked out in the background after a build, in about a second.
Until one is there, choosing it is `{RACETRACK STATE}`, and its medal cannot be
won yet: it is given when the time comes in.

## `racetrack records ?clear?`

This circuit's records: `{best s lap s medal gold|silver|bronze|none rivals
{flat-out s …}}`, the best race (from the lights to the line after the last
lap), the best lap, the medal it won, and the rivals' times. `clear` forgets
yours and keeps the rivals'.

They are kept between sessions, in `RaceTrack/records` of VMDKit's folder
(`~/.vmdkit`), and belong to the road raced: another crystal form, a mutant,
another flexibility or number of laps has records of its own. When they cannot
be written, the race goes on and a warning says so once.

## `racetrack status`

Where the race is: a dict of `state` (`idle`, `ready`, `lights`, `racing`,
`paused`, `finished`), `lap` and `laps`, `s` (m along the road since the start
line), `d` (m across, + left), `v` (m/s), `time` (s, the race's; negative at
the lights), `lap_time`, `best` and `medal` (this circuit's), `rival` (who is raced, or
will be) and `gap` (s behind its ghost, negative ahead), `result` (at the
finish: `{t lap medal new}`, new what it bettered), `charge` (the boost tank, 0
to 1), `residue` and `element` (where the car is: `Lys 27`, `helix 1`),
`camera`, `car`, `flex` (the flexibility used: `bfactor`, `plddt`,
`trajectory` or `none`), `mutations`, `length` (m a lap), `loops` and `jumps`.

## `racetrack input ?action on|off?`

The driving actions held: `throttle`, `brake`, `left`, `right`, `boost`. With
an action and `on` or `off`, holds or lets it go. The window's keys hold
them; a script can too. Boost pulls without the throttle too.

## `racetrack gui`

The window, with three parts:

- **Circuit**: the molecule, the chain, where the road is soft, its colours,
  mutations, laps, and Build (in the background; the controls wait for it).
- **Race**: Race or Pause, New race, Stop, the camera, the car, the rival and
  the maps. The menus follow the console.
- **Board**: the lap and the race's time; the best lap, the best race and the
  medal won on this circuit; and the times to beat for each medal, `…` while a
  rival's race is still being worked out.

The keys:

| Key | What it does |
|---|---|
| ↑ or W | throttle |
| ↓ or S | brake |
| ← → or A D | steer |
| Space | boost, which pulls without the throttle |
| P | pause, or go on; with no race on, a race |
| C | the next camera |
| M | the maps on or off |
| R | a new race |
| Esc | stop, and the display back as it was |

They work in this window, except in the Mutations box, and during a race in
VMD's 3D window too. There, VMD says when a key is pressed but never when it is
let go, so the first key gives this window the keyboard (it opens when it is
closed). Space is the exception: VMD cannot give it a command, so it boosts only
once this window has the keyboard. While a circuit is being built, P, C, M, R
and Esc do nothing. When the race is stopped, the 3D window's keys have their
own commands again.

## `racetrack clear`

Everything RaceTrack made deleted (the road, the car and the rest), VMD as it
found it.

## `racetrack version`

RaceTrack's version.
