# FoldPark for VMD: design

Date: 2026-12-14. Status: written for approval.

## Intent and why

FoldPark (`Foldpark/`, the web app at contessotolab.org/foldpark) turns a
protein backbone or a 3D chromosome model into a roller coaster: explore the
track over the structure, then ride it from the front seat or behind the cart.
Today VMD only gets a frozen replay: the website writes a Tcl script with one
chain's track pre-computed in the browser and a timer that moves the camera
(`generateVMDScript` in `Foldpark/src/exporters.js`).

The VMD plugin runs FoldPark itself inside VMD, on whatever the user already has
loaded: their own files, predicted models, a frame of a trajectory. No
website round-trip, any chain, live settings.

Scope chosen by the user: **C** = protein rides + the contact map and guided
stops. Chromosome rides (CNDB, NDB, bead chains) come later (user, 2026-12-14:
"start with proteins only, we'll look for CNDB later"). Nucleic-acid chains
stay in: the website rides them with the protein track code (my call).

## Goals

1. **Track builder in Tcl, same shape as the website.** A port of
   `Foldpark/src/coasterMath.js` (`buildCoasterTrack`, `sampleTrackAtU`,
   `stepCoasterPhysics`) and the seat-frame filter in `rideCamera.js`:
   - Protein/nucleic: guide atom per residue (CA; C4′ preferred over P for
     nucleic), Gaussian smoothing, α-helix runs (≥ 4 residues) expanded into
     corkscrew loops phase-locked to the real Cα, tight-bend widening and
     rounded corners, optional return lift hill (C-ter → N-ter), Bishop frames
     with banking and inward roll in helix loops, bend speed limits.
   - Chromosome mode is not ported now. Keep the builder's protein path and
     its chromosome branch points (`chromosome ?` in `buildCoasterTrack`,
     `sampleTrackAtU`, `buildSeatFrames`, `contactCutoff`, `tourStops`) as
     one switch, so the chromosome path can be added later without a rewrite.
   - Internal space is the website's world space (1 Å = 1.65 m, the same
     y-shift and ground clearance) so every physics constant carries over
     unchanged; drawing and camera convert back to Å like the exporter does.
   - Port three.js's `CatmullRomCurve3` (centripetal, tension 0.5), its
     arc-length table (`arcLengthDivisions`), `getSpacedPoints`,
     `getUtoTmapping` and `CubicBezierCurve3` exactly, because sample count
     and spacing depend on them.
2. **Track drawn in VMD.** Two rails and cross-ties (every 2nd sample pair, as
   the exporter) in a graphics molecule the plugin owns, named
   `FoldPark track <mol>:<chain>`, over the user's structure. Four colour
   modes, as the website's Colour menu (`coasterScene.js`, track colours),
   the lift always silver (user's choice, 2026-12-14):
   - **Secondary structure** (default): helix magenta, sheet yellow, loop
     cyan, nucleic purple: VMD's named colours, as the exporter uses.
   - **Rainbow (N → C)**: position along the chain, `resFloat / (nRes − 1)`.
   - **Hydrophobicity**: the website's Kyte–Doolittle scale normalised to
     [0, 1] (`getHydrophobicityNormalized` in `pdbParser.js`).
   - **B-factor / pLDDT**: the guide atom's `beta`, normalised over the
     chain's min–max, so AlphaFold confidence shows along the ride.
   The three value modes use VMD's colour scale (colour indices 33–1056),
   read, never changed: the colours follow the user's VMD colour-scale
   setting rather than copying the website's shades. Changing the mode
   recolours the track without rebuilding it.
3. **Ride.** Board, Pause/Resume, Restart, Overview, a live Speed control
   (0.2×–3.5×, the website's slider; default 0.65×, eased as the website eases it), the website's
   physics (gravity, lift boost, bend braking), and three cameras:
   - **Cockpit**: the rider's seat frame (filtered as `buildSeatFrames`).
   - **Chase**: behind and above the cart, with a simple cart drawn in its
     own plugin-owned graphics molecule.
   - **Overview**: the view the user had before boarding, restored exactly.
   The camera moves the way the exporter's does: every displayed molecule's
   `center/rotate/scale/global` matrices set from the eye pose each tick,
   near/far clip set for the ride and restored after. A progress bar shows
   where the cart is, with pins for the guided stops; clicking it seeks.
4. **Contact map.** A map of which positions come close in 3D, as
   `contactMapMath.js`: cutoff 8 Å between guide atoms, minimum sequence gap
   4, at most 192 × 192 bins, grid neighbour search. During a ride it marks
   the current position and its contact partners, with a line like
   `ALA 23 · 3 contacts`, and "Scenic return · outside the structure" on the
   lift.
   Off by default, as on the website.
5. **Guided stops.** The stops `tourStops.js` chooses, with its texts word for
   word, run as `guidedRide.js` runs them: a card with `Stop 02 / 05`, title,
   label and text; Back, Next, Ride to the next stop, Skip, Finish tour; the
   contact stop's "Jump to <partner>" and a highlighted pair (a line between
   the two positions in 3D). Overview camera at the first, contact and last
   stops, chase between them.
6. **Scriptable.** Everything the window does is a `foldpark` command
   (`foldpark build -mol top -chain A -smoothing 0.62 …`, `foldpark ride`,
   `foldpark pause`, `foldpark overview`, `foldpark tour`, `foldpark contacts`,
   `foldpark clear`), so the window is one user of it.
7. **Opens from** Extensions → Visualization → FoldPark, or `foldpark gui`.

### The window

```
┌ FoldPark ───────────────────────────────────────────────┐
│ Track                                                   │
│  Molecule [1MBN ▾]  Chain [A ▾]   (protein · 153 res)   │
│  Smoothing ──●──── 0.62   Helix loops ──●── 1.45        │
│  [✓] Return to start   Colour [Structure ▾]  [Build]    │
│ Ride                                                    │
│  [Board] [Pause] [Restart] [Overview]  Camera [Cockpit▾]│
│  Speed ──●────── 0.65×                                  │
│  ├──●───────|───────|────────|──────┤  Ala 23 · helix   │
│ [Guided tour]  [ ] Contact map                          │
│ ┌ Stop 02 / 05 · Inside a helix · Leu 32 ────────────┐  │
│ │ The backbone coils like a spring. …                │  │
│ │ [Back] [Next] [Ride ▶]                  [Finish]   │  │
│ └────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────┘
```

The contact map opens as its own small window (a canvas) when ticked.
Keys in the FoldPark window: Space pauses/resumes, R restarts, Esc returns to
the overview.

## Non-goals

- Chromosomes for now: CNDB/NDB models, bead chains, compartment colours,
  Open NDB…, chromosome tour stops and bead-spacing contact cutoffs. Chains
  with neither protein nor nucleic residues are refused with a message that
  says chromosome rides are planned.
- VR (WebXR), phone motion look, share links and QR codes, ride audio, the
  three.js sceneries, Save PNG / Record clip (VMD's own render and movie tools
  do this), the online PDB / NDB / ENCODE browsers (VMD loads files itself).
- A track that follows a trajectory as it plays: the track is built from the
  current frame; rebuilding is a click.
- More than one track at once: building a new one replaces the old one.

## Anti-goals (a failure even if it works)

- Changing the user's representations, colour definitions, materials,
  display settings or view for good. Everything the plugin changes is put
  back on Overview, on Clear, on closing the window and on deleting the
  molecule (VMDKit's recorded changes).
- Freezing VMD: building a long track (large complexes, thousands of
  residues) or its contact map runs in the background with progress; the
  ride runs on a timer, never in a loop with `update`.
- A track whose shape differs from the website's for the same chain,
  secondary structure and settings.

## Constraints

- Built on VMDKit 1.9.0 the way its other plugins are: scaffolded with
  `VMDKit/tools/scaffold.tcl plugin`, an exact copy in `vendor/vmdkit`, the
  kit's lint clean, tests in Tcl 8.6, Tcl 9 and VMD (2.1a1 as the kit; also
  run in the user's default VMD 2.0a7). Background work with
  `vmdkit::job`, molecules and changes with `vmdkit::vmd`, the molecule
  chooser with `vmdkit::molpick`, the window with `vmdkit::window`/`form`.
- Package and command `foldpark`. **Folder:** the plugin lives at
  `/Users/deb0054/work/vmd-plugin-projects/FoldPark/VMD-FoldPark`, its own git
  repository. Not `FoldPark/FoldPark`: macOS's file system ignores case and
  the web app is already `FoldPark/Foldpark`. The scaffold names its folder
  after the plugin, so scaffold elsewhere and move it, or check for an option.
- The website code in `Foldpark/` is the reference and is not changed.
- Pure Tcl; no Node, Python or compiled code needed by users.
- Size limits as the website: 600–5,600 track samples, tour contact probe
  skipped above 65,536 positions.

## Approaches considered

1. **All in Tcl on VMDKit: chosen.** Nothing to install; the kit supplies the
   window parts, background jobs, molecule ownership and VMD-free tests.
   Cost: the track maths is ported by hand, so parity needs tests (below);
   Tcl is slower, which the website's own caps and background jobs absorb.
2. Run the website's JavaScript through Node from VMD: parity for free, but
   every user needs Node and the web source; not native. Dropped.
3. Python with numpy in VMD: faster maths, but Python support varies across
   VMD 2 builds and the user's plugins are Tcl. Dropped.

The user said to go ahead with the build of scope C and left the how to me;
approach 1 is my call.

## Which atoms make the track (my call)

The plugin applies the website parser's rules (`pdbParser.js`) to the atoms
VMD holds, not VMD's `protein`/`nucleic` keywords, which need a full backbone:

- Guide atom per residue: CA, plus CA2 for the GFP chromophore CRO and the
  website's list of modified residues; for nucleic residues C4′ (or C4\*),
  else P. Alternate locations blank, A or 1 only.
- A chain is nucleic when more than half its residues are; chains with fewer
  than 8 guide atoms are not offered, as on the website.
- So CA-only and coarse-grained traces ride, and 1EMA keeps its chromophore,
  exactly as on the website. Chains with no guide atoms are refused with a
  message that says chromosome rides are planned.

## What a chain is (my call)

The chooser offers VMD's `chain` IDs, as the website offers the PDB's. When
`chain` does not tell the pieces apart (blank, or one letter shared by several
`segname`s, as PSF/DCD systems often have), it offers segments instead. Gaps
in a chain are bridged in file order, as on the website. The ground offset
(the lowest point, which shapes the return lift) is taken over every offered
piece of the molecule, as the website takes it over all chains.

## Secondary structure (my call)

The track uses the secondary structure of the frame on screen when Build is
pressed: the plugin runs STRIDE for that frame (`mol ssrecalc`), reads it, and
puts the user's stored assignment back at once, so their cartoon does not
change. H, G, I → HELIX; E, B → SHEET; anything else → LOOP; nucleic → DNA.
When STRIDE cannot assign a chain (CA-only traces), the website's geometric
rule (`inferSecondaryStructureGeometric`) is ported and used instead.

This can still differ from the website, which prefers the file's HELIX/SHEET
records; the parity tests feed both sides the same secondary structure.

## Parity with the website

- A tool used only in development, `tools/reference_tracks.mjs`, imports
  `Foldpark/src/coasterMath.js`, `rideCamera.js`, `tourStops.js` and
  `contactMapMath.js` with three.js and writes JSON fixtures, committed to
  `tests/fixtures/`: 1MBN chain A, 1UBQ, 1EMA (β-sheet rich) and a DNA
  strand, each with and without the return lift and at smoothing 0, 0.62
  and 1.
- The Tcl tests compare: equal sample count `M`; track points within
  0.01 world units; tangents/normals within 0.5°; equal stop list (positions
  within one sample, same texts); equal contact bins; per-sample colour
  values (rainbow fraction, hydrophobicity, normalised B-factor) within 1e-6;
  physics: `u` after 600
  fixed steps of 1/60 s within 1e-6. Tolerances are a starting point; the
  builder may justify looser ones in the test file.

## What's left to the builder

- Module split, proc names, the exact `foldpark` subcommand options.
- The cart's shape in chase view and how it is moved (redrawn each tick or
  one molecule whose matrices carry the cart pose).
- Tick rate (target 30–60 per second), and how the timer stops when VMD is
  busy.
- How the contact map window is laid out and coloured; whether clicking it
  seeks to that position.
- Which molecules count as "displayed" for the camera (all shown molecules is
  the expected answer).
- Error texts, and the plugin's README and docs pages.
