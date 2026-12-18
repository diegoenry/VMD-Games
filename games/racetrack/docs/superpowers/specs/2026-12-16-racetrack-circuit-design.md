# RaceTrack: the circuit — design

2026-12-16. Approved by the owner. It replaces the one-way stage of
`2026-12-15-racetrack-design.md`; what that document says still holds
wherever this one is silent. Calls the owner did not make themselves are
marked *(call)*.

The numbers here were measured on a prototype, kept beside this document in
`2026-12-16-circuit/prototype.py`: whole races from the lights, with the
hills, the slippery stretches, the loops and the jumps. It is the reference
for the circuit and the driving: where prose and prototype differ, the
prototype is what was measured. It reads only the twenty amino acids; the
plugin's chain reader also reads selenomethionine and other modified
residues, so GFP's figures will differ a little in VMD.

![The mock-up: ubiquitin, a loop, the maps on screen](2026-12-16-circuit/mockup.png)

*A mock-up of the look, made in VMD before the layout below was settled: the
circuit shown is an earlier one, and its times and pickups are placeholders.
The final circuits are in [circuits.png](2026-12-16-circuit/circuits.png).*

## What it is, and why

The owner asked for "a closed circuit, be creative", for "real loops", for
"a mini map on top to see in which part of the 3D protein and from the 2D
circuit we are", and then to make RaceTrack a better game.

Played and measured, version 0.1.0 is not yet a game:

- **Skill does not pay.** On myoglobin a driver who never brakes and crashes
  13 times finishes in 117 s, and one who takes every bend cleanly in 135 s.
  A crash costs less than braking.
- **The road goes nowhere.** Its heading stays within ±45°, so ubiquitin is a
  ribbon 989 m long and 89 m wide: no hairpin, no lap, nothing to learn.
- **The protein is out of sight** while you drive, against a black sky.
- **The keys die** as soon as the 3D window is clicked.

So RaceTrack becomes a circuit racer. The protein's ends are joined, its
helices and strands become straights, the angles between them become the
corners, and it stands in the middle of its own circuit while you race
round it.

## Goals

1. **Laps on a closed circuit** laid out from any protein chain, which never
   crosses itself and keeps the chain's real turning.
2. **Driving that rewards skill**: braking for a corner, the inside line, a
   clean run-up to a loop.
3. **Real loops**: the road goes up and over, on the long helices.
4. **You always know where you are**, on the circuit and in the fold.
5. **Something to beat** on every protein: three rivals, medals, and your own
   best race, kept between sessions.
6. **Keys that work in both windows**, held and released properly.
7. Teaching, as before, by what the road does: a hairpin is a β-turn, a loop
   a helix, a slalom of pickups the two faces of a strand.

### How we know it worked

These are tests, not hopes. On each of the six test structures, with whole
races from the lights:

| | Target | Prototype, on 20 proteins |
|---|---|---|
| The circuit closes; no two stretches within 14 m, loops included | always | always (and on 103 random chains, before the loops' sideways shift was counted) |
| The chain's turning kept | 70% or more | 79–99%; lowest seen in wider samples, 71% |
| Careful driver behind the expert | 3% or more | 4–14% |
| Flat-out driver behind the expert | 5% or more | 5–31% |
| Flat-out driver against the careful one | never ahead | never ahead; on 1AOI only level |
| Hands-off driver | 1.5 times the expert's race or worse | 2.5–3.5 times |
| The expert with boost | at most 1% slower, at most 16% faster | 1% slower to 14% faster |
| Every loop and jump, from its restart point, throttle down | makeable | yes |

## Non-goals

- Cars that touch each other. Rivals are ghosts.
- Sound. It needs a program outside VMD on every system (later).
- Gamepads, multiplayer, nucleic acids, chromosomes.
- Racing part of a chain (later: `-residues`).
- FoldPark's sceneries.

## Anti-goals

- Anything of the user's changed and not put back: molecules,
  representations, views, the top molecule, the display's settings, the
  colour table, the hotkeys.
- A circuit that cannot be driven, or a medal that cannot be won.
- A rule the player cannot see. Every penalty shows on screen when it happens.
- Teaching something false. Where the road departs from the protein (an eased
  corner, the joined ends), the documentation says so.

## Approaches considered

**What to make** (the owner chose 2):

1. Laps, loops and a map added to 0.1.0. Quickest; skill would still not
   matter.
2. **Two games, each built on what its view of the protein does best**:
   RaceTrack a circuit racer (this document), FoldPark a game of catching
   contacts (its own document, after this is built).
3. One merged game. The most work, and each would lose its character.

**How to close the circuit:**

1. A viaduct from the last residue back to the first. Long, empty, and it
   crosses the lap.
2. The fold's own outline with bridges. Seen from above a protein is a
   tangle: GFP's outline crosses itself 58 times.
3. **The chain unrolled along a ring**: every corner keeps its real angle,
   and only its *sense* (left or right) is chosen so that the road never
   meets itself. Chosen.

Easing every corner until nothing crosses was tried first. It closes, and
leaves ovals: on 120 random proteins the median kept a third of its turning
and had no corner over 40°. Choosing the senses keeps 95%.

## The design

### The circuit

All lengths are metres of the race world; 1 Å is 1.65 m, as in FoldPark.

**Elements.** The chain is cut into helices (4 residues or more), strands (3
or more) and loops. A loop of 9 residues or more is cut into pieces of about
6, each a corner.

| Element | Road |
|---|---|
| strand, helix | a straight, 12 m a residue |
| loop, or a piece of one | a corner: the real angle between the elements (or pieces) either side |
| gap in the model | a straight with a ramp and a break |
| the two ends, joined | the start–finish straight, 110 m, with a corner of at least 40 m either side |

12 m a residue holds to 160 residues, then shrinks, to 6 m at 320 residues,
which keeps the lap between 2 and 3 km. It shrinks no further: longer chains
make longer laps (884 residues, 8.9 km, six minutes for the expert). A chain
under 35 residues gets more, up to 30 m, so that even a peptide makes a lap.
Laps measured: 1,165 m for ubiquitin, 2,050 m for myoglobin, 2,760 m for GFP.

**Corners.** Between two elements, the angle is that of their directions in
3D, and its natural sense is the one seen from above the protein (along its
shortest principal axis). Curvature rises over the first quarter of a corner
and falls over the last. No corner is tighter than 16 m; a corner too short
for its angle is lengthened.

**Senses.** A beam search (8 states) over the unrolled strip chooses each
corner's sense: it keeps true angles, prefers the natural sense, keeps the
road's heading within 105° of the ring's, and keeps stretches apart.

**Closing.** The ring's own 360° is shared among the corners in proportion
to their length; Newton's method on two shifts closes the ring to under half
a metre. When that fails the straights take a share too and bend slightly.
Corners that lie between two stretches still closer than 14 m are eased by a
fifth, and it is tried again: only those corners, never all.

**Heights.** The road dips where the chain is buried and climbs where it is
exposed, as in 0.1.0 (±2.5 m, 12% at most), and is level on the start
straight, on a gap's straight, and from 30 m before a loop to 30 m after.

**What is not true of the protein**, said in the documentation: the ends are
not joined in life; a corner's sense may be mirrored; the ring adds its 360°
to the corners; some corners are eased.

### The road in three dimensions

The stage gave each point a height. A loop needs more, so the circuit is a
list of *frames*, one a metre: position, forward, up, left, curvature (+
left), element, residue. Everything that stands on the road, car, cameras,
surface, kerbs, pickups, uses the frame and never a height. The frames are
computed once, at the build. A flexible stretch's sway is added each tick
along its frames' up, as in 0.1.0; loops, the straights of jumps and the
start straight never sway.

**Loops** *(which helices: call)*. A helix of 8 residues or more, on a
straight of 80 m or more, carries one vertical loop at its middle:

- a circle of radius 6 m, plus 0.4 m for each residue beyond 8, at most 12 m;
- the road shifts 8 m sideways as it goes round, so that it leaves beside
  where it entered: it drifts 4 m to one side of the straight's line before
  the loop, leaves it 4 m to the other, and drifts back. The shift and the drift are drawn, not
  driven: to the physics the straight stays straight. They count when
  stretches are checked to be 14 m apart;
- the loop's way round is extra road: it has its own frames, and does not
  stretch the circuit's plan or its map. On the map a loop is a small ring.

A long helix's weave is gone; a short helix is a plain straight.

**Placement.** The circuit lies in the protein's plane, 6 Å below its lowest
atom, placed so that the protein stands over the infield's widest free
circle. In 3 of 103 chains the protein is wider than that circle and reaches
over the road; nothing is done about it, the road passes 10 m underneath. (A
loop there may pass through the drawing. That is accepted.)

### Driving

One model, for the player and for the rivals. `prototype.py`, `race`, has it
whole; in words:

- **Along the road**: throttle 9 m/s², fading to nothing at 40 m/s
  (144 km/h); brake 20; rolling 1.5. Slopes speed the car up and slow it
  down.
- **Across it**: a bend asks for v²·curvature. The road gives up to 45% of
  the car's grip by itself, so a gentle bend needs no steering; the player's
  steering gives the rest, up to 17 m/s². Beyond that the car runs wide.
- **The inside line is shorter**: distance along the road is divided by
  (1 − curvature × distance from the centre line).
- **The grass** begins 3.6 m from the centre: 60% of the grip, and a drag
  that brings the car to 25 km/h. **The fence** stands at 6.5 m: the car
  bounces back with 15% of its speed. Nothing puts the car back on the road;
  you drive back.
- **Flexible road** sways as in 0.1.0 and grips up to 40% less *(call: it was
  60%)*.

**A loop** is driven, not played back. The car goes round under gravity and
falls where it no longer presses on the road. The engine does not pull in a
loop *(call)*: the run-up has to be enough, 67 km/h at the foot of the
smallest and 95 of the largest. Boost does pull, and can save a poor run-up.
(With the engine pulling, any loop can be gone round at 39 km/h, and it
tests nothing.) Steering works; rails 3 m either side keep the car on.

**A jump** is an 8° ramp and a break of 6 m plus 1 m a missing residue, at
most 14 m; the road lands level with the ramp's lip and then comes down. In
the air nothing works: the car flies, and lands or falls short. It needs 57
to 80 km/h at the lip.

**A fall** costs 2.5 s, and the car rolls again at 65 km/h, 60 m before. From
there, and from a clean corner, the run-up is always enough; after a mistake
it often is not.

### Boost, and what mutations do

- **Pickups** stand on the big hydrophobic residues (Val, Leu, Ile, Met, Phe,
  Trp), about one every 40 m. Each stands on the side its side chain points:
  along a strand they mostly change sides (two times in three), along a helix
  they mostly gather on one (60% of them, measured on 60 proteins). Passing within 1.2 m
  takes it, for a fifth of a tank. All of them are back on the next lap.
- **Boost** is spent by holding Space: 14 m/s² more and up to 216 km/h, a full
  tank in about 3 s.
- **Mutations change the circuit** instead of being gates *(call)*. K48R, as
  now, names them, and the same checks refuse a wrong one. A mutation to a
  pickup residue adds one, a mutation away from it removes one. A mutant and
  the wild type are two circuits, each with its own records, so you can ask
  which is faster.

### The race

- **Start**: the car on the start straight, lights 3-2-1, the throttle dead
  until they go out.
- **Length**: about 3.5 km: 3 laps for ubiquitin, 2 for myoglobin, 1 for
  GFP. `-laps` says otherwise, 1 to 9.
- **Rivals** are scripted drivers with the player's car and rules, and 0.2 s
  of reaction time: *Flat-out* never brakes, *Careful* corners at 90% of what
  the grip allows, *Expert* at all of it, on the inside line. None of them
  boosts, so there is always time left for a player to find.
- **One clock**: the race, from the lights to the line after the last lap.
  Rivals drive whole races too, of the same length, from the same lights, so
  what you see is what you have to beat: be ahead of the ghost at the line.
- **Medals** go by that time: bronze beats Flat-out, silver Careful, gold
  Expert. Where two rivals' times are level, the better medal goes to whoever
  beats both. The races are computed for each circuit in the background after
  the build; until a rival's is there, its medal shows a dash.
- **The ghost** you race is the slowest rival you have not beaten yet; after
  gold, your own best race. It drives its whole race as recorded (ten points
  a second), can be driven through, and is drawn see-through.
- **Records** are kept between sessions: the best race with its trace, the
  best lap (a figure on the board, not a medal) and the medal. They belong to
  the *road*: what identifies a circuit is its built segments (lengths to the
  metre, turns to the degree), its loops, jumps, pickups and grip, and the
  number of laps. So another crystal form, another frame or `-flex none` is
  another circuit with its own records, and a best time always belongs to the
  road it was driven on. A record also keeps the molecule's name, chain and
  mutations, to be read by people. They live in the kit's folder
  (`vmdkit files home`), in RaceTrack's own subfolder.
- **At the line** the HUD shows race time, best lap, medal and the difference
  from your best; the car slows by itself. R races again.

### On screen

VMD has no overlay, but each molecule has its own view. A molecule left out
of the camera's moves stays fixed on the screen; this was tested. The HUD is
two such molecules, one drawn once, one redrawn:

- **top left**: lap, race time, best race, the gap to the ghost;
- **top right**: the **circuit map**, coloured by structure, with the car, the
  ghost, and the loops and jumps marked; under it the **fold map**, the
  α-carbon trace from above with a bead at the residue you are on, and its
  name and element ("Lys 27, helix 1");
- **bottom**: speed, the boost tank, and short messages in the middle ("fell:
  too slow", "silver!").

It keeps its place and size whatever the window's shape, and redraws its
text at most 10 times a second.

**In the scene**, the protein stands in the infield in the user's own
representations, untouched, with an orange ball on the residue you are
driving over.

**Cameras**: chase and cockpit follow the road's own up, so they go round
the loop with the car; the chase camera stays smooth there. Overview stays
the user's own view. C goes round the three.

**Sky and haze**: a blue gradient and a pale horizon instead of black, so
that distance and speed can be seen. Set when a drive starts and put back
exactly when it stops, the way FoldPark's sceneries do it.

**The road**: dark asphalt with a white centre line, red and white kerbs, and
an edge band in VMD's colour for the structure (or the flexibility, as now).
The underside of a loop is drawn too.

### Keys

| Key | Does |
|---|---|
| ↑ W / ↓ S | throttle / brake |
| ← A / → D | steer |
| Space | boost *(call: it was pause)* |
| P | pause, go on |
| C | the next camera |
| M | the maps on or off |
| R | race again from the start |
| Esc | stop: your own view back |

**In both windows.** VMD's 3D window reports a key going down and never up,
so it cannot hold a throttle. But a Tk window can, and both belong to the
same program. While a drive runs, RaceTrack's keys are set in the 3D window
too (`user add key`); the first one pressed there takes effect, and gives the
keyboard to RaceTrack's window, which sees the hold and the release. This was
tested in VMD on a Mac, with key events made inside the program: a held key
arrives as release and press pairs in the same millisecond, which
`lib/keys.tcl` already joins. Linux is to be tested by the builder.

The user's own hotkeys are read before a drive and put back after it. VMD
cannot forget a key: one that had no command before is left with an empty
one.

### Commands

| Command | Change |
|---|---|
| `build` | `-laps auto\|1…9` added; `-layout` gone; `-mutations` as above |
| `drive` | starts a race with its countdown, or goes on after a pause |
| `reset` | a new race from the start |
| `map ?on\|off?` | new: both maps |
| `rival ?auto\|flat-out\|careful\|expert\|best\|off?` | new: the ghost to race |
| `records ?clear?` | new: this circuit's best race, best lap, medal and rivals' times; `clear` forgets them |
| `runs` | gone: `records` and `status` say it |
| `stop` | ends the race: the view back, the car gone. `drive` then starts a new race |
| `input` | `boost` added |
| `status` | adds lap, laps, race time, best, medal, rival, boost, residue, element |
| `pieces pause camera car clear gui version` | as they are |

Version 0.1.0 was never released, so nothing keeps the old calls.

### The window

The same three panels. **Circuit**: as *Stage* is now, with Laps.
**Race**: Race/Pause, New race, Stop, Camera, Car, Rival, Maps. **Board**:
lap, race time, best lap, best race, medal, and the three rivals' times. The
line of keys is brought up to date.

### The code

| File | |
|---|---|
| `lib/circuit.tcl` | new, pure: elements, senses, closing, heights, loops, frames, placement, pickups. Replaces `lib/stage.tcl`, whose placement, burial and gap code moves here |
| `lib/physics.tcl` | rewritten, pure: the model above |
| `lib/driver.tcl` | new, pure: the scripted drivers, a race with its trace |
| `lib/race.tcl` | new: countdown, laps, medals, the ghost's place, records |
| `lib/hud.tcl` | new: the HUD's two molecules |
| `lib/road.tcl` | draws from frames; pickups, loops, rival, marker |
| `lib/drive.tcl` | cameras from frames; sky; keys of the 3D window |
| `lib/features.tcl` | flexibility as now; mutations change residues; gates gone |
| `lib/keys.tcl`, `source.tcl`, `lib/fp/` | keys get boost; the rest as they are |

The molecules a drive needs and a build does not (HUD, ghost, marker, car)
exist only while driving, to keep VMD's list short.

### Budgets

Measured in VMD's Tcl, as now: a tick of 6 ms or less on 1UBQ, 1EMA and the
884-residue chain, HUD included; a build of 3 s or less on 1EMA and 5 s on
884 residues. The rivals' races are computed in slices that never hold VMD for
more than 40 ms, and within 20 s on 1EMA; on very long chains later, with
the medals waiting for them.

### Tests

As now (pure in Tcl 8.6, 9 and VMD; drawing, driving and the window in VMD),
with these new:

- **the circuit**, on the six structures: closed, 14 m apart, radii, turning
  kept, straights straight, each corner's angle against the elements' own,
  the frames' axes perpendicular and continuous through a loop, level where
  it must be;
- **tiny, odd and long chains**: 8 residues; all loop; one helix; a chain of
  α carbons only; every third residue missing; 1768 residues;
- **the balance table** above, with the plugin's own drivers: a change that
  makes crashing pay fails the suite;
- **the Tcl driving against the prototype**: the same inputs give the same
  race, loops and jumps included, recorded once from `prototype.py` on
  ubiquitin, GFP and myoglobin, read by the tests' own PDB reader;
- **records**: written, read, a mutant and another `-flex` kept apart from the
  first circuit, a damaged file set aside and not fatal;
- **VMD as found** after stop, window closed, source deleted, failure in a
  tick: views, display, colour table, hotkeys, top molecule.

## Left to the builder

- How the beam search and the closing are made fast in Tcl. The prototype's
  inner loop is cheap (about 25 ms of distance checks); sampling the road
  every 4 m while closing is enough.
- The shape of a loop's entry, if a plain circle jolts the camera.
- The HUD's exact sizes, and how the ghost is made see-through.
- Constants of feel (camera lag, steering time), so long as the balance
  table passes; each change goes in the changelog with its reason.

## What the fresh reader asked, and where it is answered

A reader who had not seen the project checked this document before it was
handed over. They asked whether rivals' laps are flying or from the lights
(*The race*), what a car can do in a loop and over a gap (*Driving*), and
whether records should tell apart circuits that differ only in shape or
flexibility (*Records*). They also found that the prototype checked loops and
jumps by a formula; it now drives them.

## Later

- Evolution: after a race, pick one of three mutations, race the mutant, keep
  the faster.
- Corkscrews; racing part of a chain; sound; gamepads.

## Calls made in this design (not the owner's)

1. The one-way stage goes, rather than staying as a second layout.
2. Loops stand on helices of 8 residues or more, one each.
3. Mutations change pickups; the gates go.
4. Space boosts; P pauses.
5. Three scripted rivals as ghosts, and medals by race time from the lights,
   not by best lap: one clock, and the ghost shows it.
6. A race is about 3.5 km, and one lap where the lap is longer than that.
7. Big hydrophobic residues as the pickups: they point into the core and
   make the side of the road mean something.
8. Records kept on disk, in the kit's folder, and tied to the road itself.
9. The engine does not pull in a loop; boost does.
10. Flexible road takes up to 40% of the grip, where 0.1.0 took 60%.
