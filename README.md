# FoldPark for VMD

FoldPark in VMD: ride a protein's chain as a roller coaster.

This plugin is a port to VMD of [FoldPark](https://contessotolab.org/foldpark/),
the Contessoto Lab's web app (source:
[github.com/contessoto/Foldpark](https://github.com/contessoto/Foldpark),
MIT License, Copyright (c) 2026 Foldpark contributors; see
[Credits and licences](#credits-and-licences)). FoldPark turns a protein
backbone into a roller coaster you can ride. This plugin runs it inside VMD,
on any protein or nucleic-acid chain you have loaded: it builds the same track as the website,
draws it over your structure, and rides it from the front seat, behind the cart
or from your own view, with the contact map and guided stops. Version 0.1.0; chromosome rides are
planned for a later version.

![The track built for myoglobin (1MBN), drawn over its cartoon: loops wound around each helix, the silver scenic lift back to the start](docs/gallery/track.png)

A VMD plugin built on VMDKit: it carries an exact copy of VMDKit 1.9.0 in
`vendor/vmdkit` (`VENDOR.json` names the release, its commit and every
file's SHA-256).

## Install

Put FoldPark's folder itself on Tcl's `auto_path`, then load it. In
`~/.vmdrc`:

```tcl
lappend auto_path /path/to/FoldPark
package require foldpark
```

(Its own folder, not the one above it: a folder above that also holds
VMDKit, or another plugin, would give Tcl their copies of the kit too.)

## Use

Open **Extensions → Visualization → FoldPark** (or type `foldpark gui` in
VMD's console):

1. **Track.** Choose the molecule and the chain (the window says what it
   is, protein or nucleic acid, and how many residues). Set the smoothing
   (0–1), the loops around each helix (0–2.4) and whether the ride returns
   to the start, then **Build**. The track is drawn over your structure, in
   a molecule of its own (`FoldPark track …`). **Colour** recolours it
   without building again: secondary structure, rainbow from N to C,
   hydrophobicity, or B-factor / pLDDT.
2. **Ride.** **Board** rides from the front seat; **Camera** changes to the
   chase view (behind the cart) or your own view (the cart moving in it).
   The bar shows the track coloured by secondary structure with the guided
   stops marked: click or drag it to move the cart. **Overview** leaves the
   ride and gives back your view, projection and clipping exactly.
3. **Guided tour.** The stops the website chooses for this chain (the
   start; a helix, a β-strand or a bend; two residues far apart along the
   chain that touch in 3D; the whole fold, on a track that returns to the
   start), with the website's texts. **Ride ▶** rides to the next stop.
4. **Contact map.** Tick it for the chain's contact map: the current
   position as a gold circle, its partners in pink. Click a row to go to
   its residue.

Keys in the window: Space pauses and resumes, R restarts, Esc returns to
the overview. Closing the window leaves the ride and keeps the track.

Everything the window does is a command too (`foldpark build -mol top`,
`foldpark ride`, `foldpark camera chase`, `foldpark tour start`, …):
`docs/commands.md` describes each.

| Cockpit | Chase | Overview |
|---|---|---|
| ![Cockpit](docs/gallery/cockpit.png) | ![Chase](docs/gallery/chase.png) | ![Overview](docs/gallery/overview.png) |

**Your representations stay yours.** FoldPark never changes how your
structure is drawn, so an opaque cartoon can hide the cart in the chase
camera. The website draws the chain as a thin translucent tube; to ride
like that, use a thin `Tube` (radius 0.15) in the `Transparent` material, as
in the chase picture above, or hide the structure while you ride.

## What differs from the website

- **Secondary structure** is VMD's (STRIDE), not the PDB file's HELIX and
  SHEET records; when STRIDE fails the website's geometric estimate is used.
- **Colours** come from VMD's colour scale (the value modes) and VMD's
  colour names (the structure mode), so they are close to the website's
  colours, not the same.
- **Not in the plugin:** VR, audio, the scenery (ground, sky, stations,
  signs), and chromosome rides (planned for a later version).
- **The same track:** the control points, the curve, the banking, the
  samples and the ride's physics are ports of the website's code, checked
  against fixtures the website's own code writes (decision 0002).

## Tests

```sh
sh tests/run.sh                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`).

## Credits and licences

- **FoldPark** — <https://contessotolab.org/foldpark/>, source
  <https://github.com/contessoto/Foldpark>: MIT License, Copyright (c) 2026
  Foldpark contributors, carried as published in `LICENSE-FoldPark`. This
  plugin ports its code to Tcl: the track (control points, curve, helix
  loops, banking, the scenic return), the ride's physics and cameras, the
  colour modes, the contact map, the guided tour and its texts, and the
  scenery. The panoramas in `scenery/` are FoldPark's
  `public/scenery/*-panorama.webp`, converted to JPEG by
  `tools/panoramas.py`.
- **three.js** 0.187 — <https://threejs.org>: MIT License, Copyright (c)
  2010-2026 three.js authors, carried as published in `LICENSE-three.js`.
  `lib/vec.tcl` and `lib/curve.tcl` port the vector, quaternion and curve
  code FoldPark uses.
- **VMDKit** 1.9.0 — its own licence, in `vendor/vmdkit/LICENSE`.
- **FoldPark for VMD**'s own code: BSD 3-Clause (`LICENSE`).

Every Tcl file names where it comes from in its first lines.
