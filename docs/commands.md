# `racetrack` — its commands

```tcl
package require racetrack
```

Unfold a protein chain into a race stage and drive it against the clock. Each command has a section headed by its call: `tests/t0/rules.tcl`
fails when an exported command has none, or a section names no command.

A script builds a stage and clears it:

```tcl
set m [mol new 1ubq.pdb waitfor all]
racetrack build -mol $m -mutations "K48R I23K"   ;# the stage drawn under the structure
racetrack clear                                   ;# VMD as it was
```

Errors are `{RACETRACK USAGE}` (a call written wrong), `{RACETRACK VALUE}`
(a value refused) and `{RACETRACK STATE}` (nothing built yet).

## `racetrack build ?-mol top? ?-piece ""? ?-mutations ""? ?-flex auto? ?-color ss? ?-layout stage?`

**Build a stage.** Unfold a protein chain of a molecule loaded in VMD into a race stage and draw it under the structure. Returns the number of the road's molecule.

| Option | Default | |
|---|---|---|
| `-mol` | `top` | **Molecule** (a molecule: top, its number or its name). The molecule whose chain is raced. |
| `-piece` |  | **Chain** (text). The chain or segment to race, as racetrack pieces labels it (chain A, segment PROA); empty: the first protein chain. |
| `-mutations` |  | **Mutations** (text). Mutations to drive through as gates, like K48R A28V (the residue's letter, its number, the new letter), separated by spaces or commas. |
| `-flex` | `auto` | **Flexibility** (one of `auto` (Auto), `bfactor` (B-factor), `plddt` (pLDDT), `trajectory` (Trajectory), `none` (None)). Where the road sways and slips: from a trajectory's motion, the pLDDT of a predicted model, the B-factor, or nowhere. Auto: the trajectory when there are frames, pLDDT for a file named like a predicted model, else the B-factor. |
| `-color` | `ss` | **Colour** (one of `ss` (Structure), `flex` (Flexibility)). The road's colours: secondary structure (VMD's Structure colours) or flexibility (VMD's colour scale). |
| `-layout` | `stage` | **Layout** (one of `stage` (Stage)). How the chain is laid out: an unfolded stage from the first residue to the last. |

The chain becomes a road 12 m a residue (drawn at 1/1.65 Å a metre, the
size of FoldPark's cars), from a 40 m starting grid to an 80 m run-off.
Strands are straights, helices weave (one weave a helix turn), and loops
bend the way the chain bends. The road dips where the chain is buried and
climbs where it is exposed. A gap in the model (α carbons more than 4.2 Å
apart) is a ramp and a jump of 8 m and 2.5 m a missing residue, at most 24 m.
The stage lies 10 Å under the protein, in its plane, and is seen in the
protein's view, so it stays under it as you turn it.

A mutation is a gate at its residue: left lane when the new residue is more
hydrophobic (Kyte–Doolittle, by more than 1), right lane when it is more
polar, centre lane otherwise. A mutation whose residue is not in the chain,
or is another amino acid, is refused before anything is drawn
(`{RACETRACK VALUE}`: `A48R: residue 48 is LYS (K), not A`).

The road is drawn in a molecule of RaceTrack's own (`RaceTrack road
<molecule>:<chain>`), reused when you build again. RaceTrack's own
molecules are refused as a source, as is a molecule with no coordinates yet
and a chain of fewer than 8 residues.

## `racetrack pieces ?mol?`

The chains a molecule offers to race: a list of `{key label count
isNucleic}`, one a chain or segment. A label is what `racetrack build
-piece` takes.

## `racetrack clear`

Everything RaceTrack made deleted (the road and the car), VMD as it found it.

## `racetrack version`

RaceTrack's version.
