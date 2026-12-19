# `foldpark` — its commands

```tcl
package require foldpark
```

FoldPark in VMD: ride a protein's chain as a roller coaster. Each command has a section headed by its call: `tests/t0/rules.tcl`
fails when an exported command has none, or a section names no command.

A script builds a ride, rides it and leaves it:

```tcl
set m [mol new 1ubq.pdb waitfor all]
foldpark build -mol $m          ;# the track drawn over the structure
foldpark ride                   ;# the camera in the rider's seat
foldpark speed 1.5
foldpark camera chase
foldpark overview               ;# the view as it was before the ride
```

Errors are `{FOLDPARK USAGE}` (a call written wrong), `{FOLDPARK VALUE}`
(a value refused) and `{FOLDPARK STATE}` (nothing built yet).

## `foldpark open file`

Opens a chromosome model in the Nucleome Data Bank's text format (`.ndb`)
as a molecule, and returns its number: one atom a bead, residue name
`CHR`, its compartment as name and type, its number as `resid`, its
chromosome as `segname`, its first and last base pair as beta and
occupancy; nanometres become Å × 10. Its beads are drawn small, in the colours
of the compartments. It becomes the top molecule, as with `mol new`, and
is yours: `foldpark clear` leaves it. A file with no
`CHROM` records, or with no four consecutive beads, is refused
(`{FOLDPARK VALUE}`). A `.cndb` file (HDF5) is loaded in VMD with a CNDB
reader plugin; any molecule whose atoms all have the residue name `CHR`
can be ridden.

## `foldpark build ?-mol top? ?-piece ""? ?-smoothing ""? ?-loops 1.45? ?-closed 1? ?-spine 1? ?-color auto?`

**Build a ride.** Build a roller-coaster track along a chain of a molecule loaded in VMD, as the FoldPark website builds it, and draw it over the structure. Returns the number of the track's molecule.

| Option | Default | |
|---|---|---|
| `-mol` | `top` | **Molecule** (a molecule: top, its number or its name). The molecule whose chain is ridden. |
| `-piece` |  | **Chain** (text). The chain or segment to ride, as foldpark pieces labels it (chain A, segment PROA, chr22); empty: the first. |
| `-smoothing` |  | **Smoothing** (a number, 0 to 1). How much the track rounds the chain's turns: 0 follows every guide atom, 1 the smoothest. Not given: 0.62, or 0.9 on a chromosome. |
| `-loops` | `1.45` | **Helix loops** (a number, 0 to 2.4). The size of the loops ridden around each α-helix's axis, as a share of the helix's radius; 0: none. |
| `-closed` | `1` | **Return to start** (on or off, 1 or 0). A scenic lift from the last position back to the first, outside the structure. |
| `-spine` | `1` | **Central rail** (on or off, 1 or 0). The central rail under the track and its struts, as on the website; 0: the two rails only, which read better from a distance. |
| `-color` | `auto` | **Colour** (one of `auto` (Automatic), `ss` (Structure), `rainbow` (Rainbow (N → C)), `hydro` (Hydrophobicity), `bfactor` (B-factor / pLDDT), `compartment` (Compartment)). The track's colours: secondary structure, position from N to C, hydrophobicity, or the B-factor (pLDDT for a predicted model); on a chromosome its compartments, or its position. auto: the structure, or the compartments. |


The rails are VMD NewTubes, smooth along the track, drawn through a
molecule of their own (`FoldPark rails …`): stand-in residues, copies of
one of your structure's residues (its N, CA, C and O), at most 0.7 Å
apart along the left rail (`user2 0`), the right (`user2 1`) and the
central rail (`user2 2`), as VMD draws tubes only through what it sees as
protein. Copies of a residue already loaded add no entry to VMD's colour
categories, so other molecules keep their chain and name colours. The
ties and struts are graphics in the track's molecule (`FoldPark track
…`). The rails, the cars and the scenery are seen in the track's view, so
they stay on it when you fix your structure (`mol fix`) and turn the
rest. FoldPark's own molecules are refused as a structure
to build on or list pieces of (`{FOLDPARK VALUE}`).

The work runs at once and the call returns when the track is drawn (the
window runs it in the background). A molecule with no chain to ride is
refused: `<name>: no protein, nucleic-acid or chromosome chain to ride.` (a
protein or nucleic-acid chain has at least 8 residues, a chromosome's piece
4 consecutive beads). So is a
molecule with no coordinates yet (a PSF before its trajectory), and a
chain whose residues all stand within 1 Å of each other (`{FOLDPARK
VALUE}`). Building again
reuses the track's molecule; a ride going on is left first.

## `foldpark pieces ?mol?`

The pieces of a molecule (default `top`) that can be ridden, in atom order:
a list of `{key label count isNucleic isChromosome}`, `key` `{chain A}` or
`{segname PROA}`, `label` `chain A` or `segment PROA` (the `-piece` of
`build`), `count` its residues. A piece is a VMD chain, or a segment when
the chain does not tell the pieces apart (blank, or shared by several
segments); it has 8 residues or more. Of a chromosome model the pieces are
its runs of 4 or more consecutive beads: `chr22`, or `chr1 (1–200)` where a
chromosome has several.

## `foldpark ride`

Board the ride: every molecule's view is set from the rider's seat each
tick, in perspective. Goes on with a paused ride.

## `foldpark pause`

Pause the ride where it is.

## `foldpark resume`

Go on with a paused ride.

## `foldpark restart`

Back to the start of the track, riding. A tour going on ends.

## `foldpark overview`

Leave the ride: the views of every molecule, the projection and the clips
as they were before boarding, exactly. The track stays drawn.

## `foldpark seek u`

The cart moved to `u`, from 0 (the start) to 1 (the end of the track),
paused there. A tour going on ends.

## `foldpark speed x`

The rider's speed, a multiplier from 0.2 to 3.5 (the website's slider;
0.65 at first). Changed while riding, it eases to the new speed.

## `foldpark cruise ?on|off?`

The website's Cruise: the cart keeps its cruise speed (17.5 m/s times the
rider's speed) all the way round, without gravity, lifts or slowing for
bends. Off at first. With no value, `on` or `off`.

## `foldpark camera mode`

`cockpit` (the rider's seat), `chase` (behind and above the cart, drawn) or
`overview` (the view before boarding, the cart drawn as it rides).

## `foldpark color mode`

The track drawn again in `ss` (secondary structure), `rainbow` (N to C),
`hydro` (hydrophobicity) or `bfactor` (B-factor, pLDDT for a predicted
model); of a chromosome `compartment` (A1 red, A2 orange, B1 cyan, B2
blue, B3 violet, B4 mauve, others gray) or `rainbow`. The track is not
built again. Secondary structure is VMD's Structure
colouring (VMD's colours: α-helix purple, β-strand yellow, coil white);
the value modes are Beta along VMD's colour scale; the return lift is
silver.

## `foldpark scenery ?name?`

The scenery around the ride, as on the website: `off` (at first),
`cellular` (Cellular Drift), `eclipse` (Solar Eclipse), `aurora` (Aurora
Fjord), `reef` (Twilight Reef), `nebula` (Nebula Observatory), `night`
(Bioluminescent Night), `black` (Black studio), `day` (Sunny Theme Park) or
`lab` (Clean Lab). Remembered, and drawn when a track is built, fitted to
its park, in a molecule named `FoldPark scenery`, with the setting's sky
and fog (VMD's depth cueing). Aurora, Reef and Nebula show the website's
panorama behind the scene where the VMD shows background pictures (the
branch `feature/background-images`), else its two colours; pictures
rendered to files show the panorama's average colour. The scenery
lends VMD's named colours 17–26 and 28–32 and adds the material
`FoldParkFloor`; `off`, `foldpark clear`, or the scenery's molecule
deleted put back the colours, the background, the depth cueing and the
material as they were. With no name, the one chosen.

## `foldpark cart ?name?`

The website's car: `comet` (Comet, at first), `pulse` (Pulse), `nova`
(Nova), `skylark` (Skylark) or `orbit` (Orbit), built from the website's
own shapes, with its second car behind it. The cars are drawn once, each in
a molecule of its own (`FoldPark cart`, `FoldPark car 2`), and moved by
their views as the ride goes, at the website's size beside its cameras:
in the cockpit the seat, the nose and the lap bar are where the website's
camera sees them. (The plugin's rails are wider than the website's, so the
wheels ride inside them.) On a track that does not return to the start the second car
waits there until the first has left it room. Colours are VMD's nearest
named colours (never the ids the scenery lends). Kept across builds and
`foldpark clear`; another car mid-ride is shown at once. With no name, the
car.

## `foldpark pillars ?on|off?`

The website's support columns under the track: a gray column from the
ground to the central rail every 26 m or so, on a black foot, none where
another part of the track passes below. Off at first; the choice holds for
every track built after. With no value, `on` or `off`.

## `foldpark tour what ?stop? ?partner?`

The guided tour, as on the website: `start ?stop? ?partner?` (from stop 1,
or the stop given; `partner 1` on a contact's partner), `next`, `back`,
`ride` (ride on to the next stop; it stops there), `skip` (go to that stop
at once), `pair` (jump to the contact's partner, or back), `end`.

## `foldpark contacts`

The contact map of the chain ridden: `{bins B cutoff 8 pairs P occupied
{…}}`, `occupied` the B × B cells, row by row, 1 where two positions 4 or
more apart along the chain have guide atoms within 8 Å; on a chromosome,
beads within twice the median distance between neighbours, which `cutoff`
then gives in the model's Å.

## `foldpark clear`

Leave the ride, forget the track and remove the molecules FoldPark drew;
the scenery is set to `off`.

## `foldpark status`

Where the ride is: `{state idle|built|riding|paused u … prevU … v …
camera … speed … cruise 0|1 resIdx … label … cart … color … pillars 0|1 scenery …
sky panorama|gradient|flat| tour {active index count partner target stop}}`.

## `foldpark gui`

Open FoldPark's window (also Extensions → Visualization → FoldPark).

## `foldpark version`

FoldPark's version.
