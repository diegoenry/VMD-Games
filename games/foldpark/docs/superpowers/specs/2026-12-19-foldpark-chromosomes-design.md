# Chromosome rides in FoldPark for VMD: design

Date: 2026-12-19. Status: approved by the owner in conversation ("go ahead with the
chromosome design as you described it"). What was found after that, and the calls made
in writing it, are marked.

## Intent and why

The FoldPark website rides 3D chromosome models as well as proteins. The plugin left
them for later (2026-12-14: "start with proteins only, we'll look for CNDB later").
This adds them: explore and ride a chromosome model in one's own VMD, with one's own
files, not only the website's samples.

## Goals

1. **Open `.ndb` files.** `foldpark open file.ndb` and an **Open chromosome…** button
   read the Nucleome Data Bank's text format in plain Tcl and make a VMD molecule.
2. **Ride bead models already in VMD.** A `.cndb` trajectory loaded through the owner's
   molfile reader is ridden at its current frame.
3. **In the Chain menu like any chain.** Each run of four or more consecutive beads is a
   piece; gaps split a chromosome, as on the website.
4. **The website's track**, checked against its own code as the protein rides are.
5. **Compartment colours** (A1, A2, B1 …) beside Rainbow, and the place in Mb in the ride.
6. **The rest of the ride works on them:** contact map, guided stops, cameras, cars,
   scenery, pillars.

## Non-goals

- An HDF5 reader in Tcl, or changes to the owner's CNDB reader (another repository).
- The website's online model browser and ENCODE models.
- A track that follows a trajectory as it plays.
- Chromosomes in RaceTrack.

## Anti-goals

- Changing the user's molecule, its coordinates, or VMD's colours and settings.
- Freezing VMD while a long track is built, or a ride that stutters on a whole
  chromosome.
- Any change to a protein or nucleic-acid ride: the present fixtures stay as they are.

## Approaches

1. **`.ndb` in Tcl, `.cndb` through the owner's reader: chosen by the owner.** Nothing
   to install for `.ndb`; stays pure Tcl.
2. `.cndb` in Tcl too: nothing to install for either, but an HDF5 reader is a sizeable
   job of its own.

## What was found about `.cndb` (2026-12-19)

- The compiled reader in `CNDB_hdf5_reader_USE_GITHUB_ONE` does not load: it wants
  HDF5's library 310, and Homebrew has 320.
- The current source (`molfile_plugins/CNDB_hdf5_reader`, v0.2), built in a scratch
  folder, loads in VMD 2.1a1 and reads `Bcell_short.cndb`: 2,676 beads. It reported
  no readable compartments for that file.
- It reads only files with `replica…` groups. The website's 96 catalogue files keep
  their frames at the top level, and it refuses them.

So goal 2 needs the reader built by its user, and covers `replica…` files only. FoldPark's
README says so. Reading the other layout is a change to that reader, for the owner to ask.

## How it is built

**A module of FoldPark's own**, `lib/chromosome.tcl` (`foldpark::chromosome`): the `.ndb`
parser, the molecule it makes, and the pieces of a bead molecule. Not in
`shared/foldpark/chain.tcl`, which RaceTrack loads.

**What a bead molecule is** (my call): its atoms have resname `CHR`, the reader's mark,
whatever loaded them. `foldpark open` writes what the reader writes: compartment in
`name` and `type`, bead number in `resid`, start and end in base pairs in `beta` and
`occupancy`, nanometres × 10 as Å; and the chromosome in `segname`. VMD keeps
`beta` as a 32-bit number, a few bp out on long chromosomes, so the exact intervals of a
file FoldPark opened are kept in Tcl. The reader's base-pair positions are used rounded.

**The parser** follows `parseNDBText`: `CHROM`, `TER`, `TITLE`, the first model only, both
the original layout and OpenMiChroM's split chain label. A malformed record is refused
with its line number. Types `0`–`6` are A1 A2 B1 B2 B3 B4 NA; an empty one is NA.

**Scale.** The website scales beads to a median spacing of 3.8 Å before it builds. The
user's coordinates stay as they are: the track carries its scale and centre, and every
place that turns ride metres back into the structure's Å uses them: the rails' spacing,
gauge and radii, ties, cars, pillars, scenery, cameras' clips, the contact pair's line.

**The website's chromosome branches**, each with a fixture its own code writes:

- control points: light smoothing, guide beads kept by tolerance, spans of 28 at most;
- the curve's divisions; 320 to 16,384 samples; where the return lift begins;
- position and tangent taken on the curve itself, and the bead under the cart;
- the seat's longer filter, cubic blend and 1.0 m look-ahead;
- contacts within twice the median bead spacing;
- the guided stops, their texts word for word, and labels in Mb or by bead.

Smoothing starts at 0.90 for a chromosome, as on the website (0.62 for a protein). Helix
loops do nothing on one, and the window disables them.

**Colours.** A new mode, `compartment`, is the default for a chromosome, in VMD's own named
colours nearest the website's: A1 red, A2 orange, B1 cyan, B2 blue, B3 violet, B4 mauve,
unassigned gray; the lift silver. Rainbow works as now. Structure, hydrophobicity and
B-factor are refused for a chromosome, and compartment for a protein, in words that name
the modes there are. Neighbouring colours meet without a gap in the rail.

**What the user sees**

```
 Molecule [GM12878 chr22 ▾]  Chain [chr22 ▾]   (chromosome · 1,028 beads)
 [Open chromosome…]
 Smoothing ──────●─ 0.90   Helix loops (off)
 [✓] Return to start   Colour [Compartment ▾]  [Build]
 ├──●───────|───────|────────|──────┤  17.20–17.25 Mb · A1
```

## Limits and risks

- **Size.** The catalogue's largest model has 4,990 beads. Its track may mean
  hundreds of thousands of stand-in atoms at the protein rails' 0.7 Å spacing. The build
  time and the ride's frame time are measured on that size first; the rails' spacing
  is widened on long tracks if needed, the track's shape not.
- **Test data.** Small synthetic `.ndb` files made for the tests. Models from the
  Nucleome Data Bank are used for measuring and are not copied into the repository.

## Left to the builder

The module's inner shape, the synthetic models, the order of the work, and the wording
of errors not quoted here.
