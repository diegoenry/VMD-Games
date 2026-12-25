# FoldPark for VMD

FoldPark in VMD: ride a protein's chain, or a chromosome, as a roller coaster.

This plugin is a port to VMD of [FoldPark](https://contessotolab.org/foldpark/),
the Contessoto Lab's web app (source:
[github.com/contessoto/Foldpark](https://github.com/contessoto/Foldpark),
MIT License, Copyright (c) 2026 Foldpark contributors; see
[Credits and licences](#credits-and-licences)). FoldPark turns a protein
backbone into a roller coaster you can ride. This plugin runs it inside VMD,
on any protein or nucleic-acid chain you have loaded, and on 3D models of
chromosomes: it builds the same track as the website,
draws it over your structure, and rides it from the front seat, behind the cart
or from your own view, with the contact map and guided stops. Version 0.1.0.

![The track built for myoglobin (1MBN), drawn over its cartoon: loops wound around each helix, the silver scenic lift back to the start](docs/gallery/track.png)

A VMD plugin built on VMDKit: the games carry one exact
copy of VMDKit 1.9.0, in the repository's `vendor/vmdkit`.

## Install

FoldPark is one of the [VMD games](../../README.md): put their folder on Tcl's
`auto_path`, then load it. In `~/.vmdrc`:

```tcl
lappend auto_path /path/to/VMD-games
package require foldpark
```

## Use

Open **Extensions → Visualization → FoldPark** (or type `foldpark gui` in
VMD's console):

1. **Track.** Choose the molecule and the chain (the window says what it
   is, protein or nucleic acid, and how many residues). Set the smoothing
   (0–1), the loops around each helix (0–2.4), whether the ride returns
   to the start and whether the website's **Central rail** runs under the
   track (on at first; the two rails alone read better from a distance),
   then **Build**. The track is drawn over your structure: its rails as
   smooth VMD NewTubes in a molecule of their own (`FoldPark rails …`),
   its ties and struts in another (`FoldPark track …`). **Colour**
   recolours it without building again: secondary structure (in VMD's
   own structure colours), rainbow from N to C, hydrophobicity, or
   B-factor / pLDDT. **Pillars** draws the website's support columns under
   it.
2. **Ride.** **Board** rides from the front seat; **Pause** stops the cart
   and **Resume** goes on; **Restart** goes back to the start; **Speed**
   sets how fast the cart rides; **Camera** changes to the
   chase view (behind the cart) or your own view (the cart moving in it).
   **Scenery** puts the website's settings around the ride: Cellular Drift,
   Solar Eclipse, Aurora Fjord, Twilight Reef, Nebula Observatory,
   Bioluminescent Night, Black studio, Sunny Theme Park or Clean Lab, each
   with its sky and fog, fitted to the park (Off puts your display back
   exactly). **Cart** chooses the website's car: Comet, Pulse, Nova,
   Skylark or Orbit, with its second car behind it; in the cockpit you sit
   in its seat. **Cruise** keeps the cart at its cruise speed all the way
   round. The bar shows the track coloured by secondary structure with the
   guided stops marked: click or drag it to move the cart. **Overview**
   leaves the ride and gives back your view, projection and clipping
   exactly.
3. **Guided tour.** The stops the website chooses for this chain (the
   start; a helix, a β-strand or a bend; two residues far apart along the
   chain that touch in 3D; the whole fold, on a track that returns to the
   start), with the website's texts. **Ride ▶** rides to the next stop,
   **Back** and **Next** go to a stop at once, **Skip to…** goes straight
   to the stop the cart rides to, **⇄ Jump to…** to the other residue of a
   contact and back. **Finish tour** ends the tour and leaves the cart where it
   is; at the last stop **Finish and ride on ▶** ends it and rides on.
4. **Contact map.** Tick it for the chain's contact map: the current
   position as a gold circle, its partners in pink. Click a row to go to
   its residue.

**Chromosomes.** **Open chromosome…** (or `foldpark open file.ndb`) opens a
model in the [Nucleome Data Bank](https://ndb.rice.edu)'s text format,
`.ndb`, as a molecule of beads, each a stretch of DNA; choose its
chromosome and **Build**. The track is coloured by compartment (A1 red, A2
orange, B1 cyan, B2 blue, B3 violet, B4 mauve, others gray) or as a
rainbow, the ride says where it is in millions of base pairs, and the
tour and the contact map speak of beads. Helix loops do nothing on one;
its smoothing starts at 0.90.

A `.cndb` file (HDF5, many frames) needs a reader plugin in VMD: build and
install the molfile plugin `CNDB_hdf5_reader`, load the file as any
trajectory, and build the ride on the frame shown. That reader takes only
files with `replica…` groups: the website's `.cndb` files keep their
frames at the top level, and it refuses them. Any molecule whose atoms all
have the residue name `CHR` can be ridden.

Keys in the window: Space pauses and goes on (in a tour, it rides to the
next stop), or boards a track built and not ridden yet; R restarts; Esc
leaves the ride, as **Overview** does; 1 2 3 choose the Cockpit, Chase and
Overview cameras, C the next one; H folds the window to its Ride part and
back. Space is the window's pause key whichever button has the keyboard,
so it never presses a button. Closing the window
leaves the ride and keeps the track and the scenery.

Everything the window does is a command too (`foldpark build -mol top`,
`foldpark ride`, `foldpark camera chase`, `foldpark tour start`, …):
`docs/commands.md` describes each.

| Cockpit | Chase | Overview |
|---|---|---|
| ![Cockpit](docs/gallery/cockpit.png) | ![Chase](docs/gallery/chase.png) | ![Overview](docs/gallery/overview.png) |

| Twilight Reef (its panorama) | Bioluminescent Night | Comet and its second car |
|---|---|---|
| ![Twilight Reef, chase camera: the website's reef panorama behind the cart](docs/gallery/scenery-reef.png) | ![Bioluminescent Night, chase camera: the dark ground and its grid](docs/gallery/scenery-night.png) | ![The website's Comet car and its second car on the rails, chase camera, Sunny Theme Park](docs/gallery/cart-comet.png) |

**Your representations stay yours.** FoldPark never changes how your
structure is drawn, so an opaque cartoon can hide the cart in the chase
camera. The website draws the chain as a thin translucent tube; to ride
like that, use a thin `Tube` (radius 0.15) in the `Transparent` material, as
in the chase picture above, or hide the structure while you ride.

## What differs from the website

- **Secondary structure** is VMD's (STRIDE), not the PDB file's HELIX and
  SHEET records. When STRIDE fails, cannot read the chain (α carbons
  only), or reads every residue of a molecule of 2,000 residues or more as
  coil (VMD's STRIDE does that above about 7,600 residues), the website's
  geometric estimate is used: it finds strands well and short helices
  poorly. A smaller protein STRIDE reads as coil (unfolded, extended)
  stays coil.
- **Residues ridden.** A free amino acid bound as a ligand and written in
  the chain after its last residue (HETATM GLU A 901) is left out, as the
  website reads only a file's ATOM records: a residue alone in its bonded
  fragment, after the chain's bonded residues and farther from the one
  before it than a chain's step (4.5 Å between α carbons). Residues alone
  at the model's gaps, and traces of α carbons, are ridden.
- **Colours** come from VMD's colour scale (the value modes) and VMD's
  colour names (the structure mode), so they are close to the website's
  colours, not the same.
- **Skies.** Aurora Fjord, Twilight Reef and Nebula Observatory show the
  website's panoramas, turning with the view, only in a VMD that shows
  background pictures: for now the VMD branch `feature/background-images`,
  proposed to VMD's developers. In another VMD they show the panorama's
  two colours as a gradient. Pictures rendered to files (`render
  TachyonInternal` and the like) show the panorama's average colour, not
  the picture; `render snapshot` shows it.
- **Borrowed colours.** While a scenery is shown it lends VMD's named
  colours 17–26 and 28–32 (yellow2 to violet2, magenta2 to orange3) and
  the Display colours Background, BackgroundTop and BackgroundBot, and
  turns depth cueing on as the fog; Off, `foldpark clear` or deleting the `FoldPark scenery`
  molecule put them back as they were. Representations coloured with those
  colours change while it is shown.
- **Stars and particles** are VMD's one-pixel points; the fog is VMD's
  depth cueing (Exp2), its density set from the camera's scale.
- **Chromosomes.** The website's catalogue is not in the plugin: open the
  files yourself. The track is drawn over the model at the model's own
  size, where the website scales the model. On a long one the rails are
  drawn through fewer points, close together in the bends, within about
  0.3 Å of the track (as a protein's rails are scaled) at the smoothing
  it starts with; 5,000 beads ride at about 28 frames a second, 2,700 at
  about 55 (an Apple computer, VMD 2.1a1). A model whose compartment
  changes nearly every bead rides slower (about 21 at 5,000 beads), and
  its colours change at the nearest point of the rails.
- **Not in the plugin:** VR, audio, the stations and signs.
- **The same track:** the control points, the curve, the banking, the
  samples and the ride's physics are ports of the website's code, checked
  against fixtures the website's own code writes (decision 0002).

## Tests

In the repository's folder:

```sh
sh tests/run.sh foldpark                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh foldpark   # inside VMD too
```

They end with `ALL GREEN`.

## Credits and licences

- **FoldPark** — <https://contessotolab.org/foldpark/>, source
  <https://github.com/contessoto/Foldpark>: MIT License, Copyright (c) 2026
  Foldpark contributors, carried as published in `LICENSE-FoldPark`. This
  plugin ports its code to Tcl: the track (control points, curve, helix
  loops, banking, the scenic return), the ride's physics and cameras, the
  colour modes, the contact map, the guided tour and its texts, the
  scenery and the cars. The panoramas in `scenery/` are FoldPark's
  `public/scenery/*-panorama.webp`, converted to JPEG by
  `tools/panoramas.py`.
- **three.js** 0.187 — <https://threejs.org>: MIT License, Copyright (c)
  2010-2026 three.js authors, carried as published in `LICENSE-three.js`.
  `shared/foldpark/vec.tcl` and `shared/foldpark/curve.tcl` port the vector, quaternion and curve
  code FoldPark uses; `lib/landscape.tcl` ports the scenery's shapes
  (icosahedron, box, grid), quaternions, spherical coordinates and colour
  conversion; `shared/foldpark/carts.tcl` ports the rounded box, box, sphere and torus
  the cars are built from.
- **VMDKit** 1.9.0 — its own licence, in the repository's `vendor/vmdkit/LICENSE`.
- **FoldPark for VMD**'s own code: MIT (`LICENSE`), as FoldPark's.

Every Tcl file names where it comes from in its first lines.
