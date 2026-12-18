# Changelog

Every package of a release has the release's version (`vmdkit version`).
Newest first.

## 1.9.0 — 2026-11-15

Additions only (decision 0010). Decision 0024: the mechanism every plugin
needs to be used by an AI agent is the kit's; the door an agent comes
through is not. Its user asked for the move ("Move the shared mechanism to
VMDKit") and, asked, for the release ("Commit, tag v1.9.0, push"). The two
packages come from VMDAgent 0.1.0, where they were written first, with
their checks. The accelerator's next steps, planned as 1.9.0, are
1.10.0's.

The matrix is green with the twins off (220 runs, in VMD 2.1a1, Tcl 8.6.16
and 9.0.4; the T1 suite of `vmdkit::ops`, written after that run began, run
alone) and with them built and on (221, in VMD 2.1a1, Tcl 8.6.16 and
9.1.0); the new suites pass as a promise run, and so do v1.8.0's suites on
this code (Tcl 9.1.0) and v1.0.0's (Tcl 9.0.4). The clean-Linux job
(`tools/ci.sh`) passed on the commit, before the push.

**Versions:** every package is 1.9.0, requiring the others at 1.9.

**Added:**

- `vmdkit::ops`, operations (`docs/modules/ops.md`): what a plugin lets an
  agent ask of it, each one a spec and a command. `offer`, `withdraw`,
  `names`, `about`: the session's register, each entry a host's.
  `catalog`, `describe`, `schema`: the contract in three sizes, the last
  as JSON Schema tools for the Model Context Protocol and for models'
  tool calling. `values`, `call`, `ask`, `to_text`, `pictures`: a call
  checked by its spec before anything runs, and its answer kept small (a
  table as its size, its columns' summaries and its first rows).
  `reference`: the operations as a page for a skill. `around`: what puts
  VMD around every call. `near`, `brief`, `kind_words`, `gives`,
  `table_text`: the words, for a plugin's own answers in the same voice.
  Plain Tcl. The kit opens no socket: what serves the operations to
  agents is VMDAgent's.
- `vmdkit::png` (`docs/modules/png.md`): `encode`, `pixels`, `convert`. A
  picture VMD rendered (a PPM, an uncompressed TGA) made PNG with Tcl's
  own zlib, where there is no Tk (`vmdkit figure png` needs it). Plain
  Tcl.
- `docs/plugins.md`, "Used by an agent": how a plugin offers operations,
  and where its skill lives.

**Differs from VMDAgent 0.1.0's** (for VMDAgent, which moves to these):

- The commands are `vmdkit ops …`, their errors `{VMDKIT OPS KIND}` and
  `{VMDKIT PNG KIND}`; an operation offered with no `-host` is the
  scripts' (`""`).
- `describe` says a rule between parameters in the words of its spec's
  message, where it printed the condition.
- A PPM's size written with zeros before it (`010`) is read as decimal
  (T-OCT1): Tcl 8.6 read it as octal.

## 1.8.0 — 2026-11-14

Additions only (decision 0010): what PackmolBuilder's window found. Its
user asked for the fix in the kit ("Yes fix VMDKit too") and for the
release ("commit and tag VMDKit"). The accelerator's next steps, planned
as 1.8.0, are 1.9.0's.

The matrix is green with the twins off (214 runs) and with them built and
on (214), in VMD 2.1a1, Tcl 8.6.16 and 9.1.0; its promise run passes, and
so do v1.7.0's suites on this code (Tcl 9.1.0) and v1.0.0's (Tcl 9.0.4,
the Tcl 1.0.0 to 1.7.0 were made with: in 9.1, two checks of v1.0.0's num
suite fail, which test Tcl's own behaviour, not the kit's, and which 1.6.0's
suite says per Tcl, T-SHIM1). Not run: the clean-Linux job
(`tools/ci.sh`), for a push.

**Versions:** every package is 1.8.0, requiring the others at 1.8.

**Added:**

- `vmdkit window make -minwidths {pane width …}`: the least width of a
  pane, in place of the width its contents ask for. A pane holding a table,
  a log or a text of long lines asked for its contents' whole width, and
  the window gave every pane at least that: such a pane took the window,
  and every sash let go went back (trap T-TK8). Panes not named keep their
  contents' width, as before.

**Fixed:**

- The tests' runners started from VMD: Tcl 9.1 reads the `TCL_LIBRARY` VMD
  sets for its Tcl 8.6, and a `tclsh9.1` it started could not start (trap
  T-VMD30; Homebrew's `tclsh9.0` became `tclsh9.1`). `tests/run.sh`, the
  scaffold's `tests/run.sh` (a new plugin's) and `tests/tools/promise.tcl`
  clear `TCL_LIBRARY` and `TK_LIBRARY` for their children. A plugin made
  before has the line to add to its own `tests/run.sh`.

## 1.7.0 — 2026-11-12

Additions only (decision 0010): 1.0.0's, 1.5.0's and 1.6.0's suites run on
this code, 1.6.0's also with the compiled twins on. The matrix is green
with the twins off (214 runs) and with them built and on (214), in VMD
2.1a1, Tcl 8.6.16 and 9.0.4; the clean-Linux job passes, every native
suite under the sanitizers. Decision 0023, the user's (2026-11-12):
"the compiled engine is so much faster it would be wrong not to have it as
an option and nicely fall back to the tcl-only if it fails", in the kit.

**Versions:** every package is 1.7.0, requiring the others at 1.7.

**Added:**

- `vmdkit::native`, the compiled accelerator (`docs/modules/native.md`):
  some of the kit's Tcl procedures have a compiled twin in C
  (`lib/native/`, C99 through Tcl's stubs, one file an area), the same
  formulas in the same order, so the same answers as text; the Tcl
  procedures stay the reference and the fallback. `vmdkit native build`
  (and `tools/native.tcl build`) compiles it where it runs, for the Tcl
  that runs it, into `VMDKIT_HOME/native`, never into the kit's folder: for
  Tcl 8.6 against the kit's own copy of Tcl 8.6.16's public headers and
  stub source (`vendor/tcl8.6`, Tcl's licence), so a C compiler is all
  VMD needs; for Tcl 9 against the computer's headers. Never built by
  itself. `vmdkit native status`, `on`, `off`, `clean`; `VMDKIT_NATIVE=off`
  or a library's path. Looked for at the first use; whatever fails (not
  built, switched off, not a library, built from other source or for
  another kit, not the kit's, a twin that refuses its arguments or fails)
  the Tcl procedure answers, with one log line a kind of failure (none
  when it is simply not built).
- The first twins: `vmdkit::membrane`'s neighbours and pair thickness
  (`analyse -what {neighbours pair_thickness}`, `extend`), in a rectangular
  box. `membrane extend` 51 times faster on a Martini membrane around a
  protein (598 lipids, 79 frames: 932 to 18 ms) and 67 times on an all-atom
  POPC membrane (1,162 lipids: 217 to 3 ms); MembraneView's `get series
  nbr` is that call. Every record the same as text, with the twins off and
  on. The box's helpers (`_cell`, `_mi`, `_mio`, `_frac`, `_unfrac`) in C
  for the twins to come (`lib/native/cell.c`).
- The maps' twins (N2, `maps.c`): `_stamp` (with `_stamp_frame`'s sums),
  `_stamp_ob` and `_map_stats`, and the records' readers `_mq_raw` and
  `_mq_values`: once the stamps were compiled, reading the records was most
  of a map's time. Every map the same as text. A map 3.8 to 17 times as
  fast: the 18 maps of the Martini membrane around a protein (41 frames)
  in 0.66 s instead of 11.0 s, the all-atom POPC membrane's 11 in 0.86 s
  instead of 4.5. The stamps alone 9 to 21 times.
- The pass's twins (N3), each giving the same records as text:
  - the Voronoi areas (`_cells`, `_cells_oblique`; records `voronoi`,
    `protein_area`): a frame's Voronoi step 17 times as fast around a
    protein (46 to 2.8 ms) and 34 times on the all-atom POPC (62 to 1.8 ms);
  - the distances to the protein (`_pdist`, `_pcentre`): the protein step
    6 times (22 to 3.4 ms; reading the selections stays in Tcl);
  - the frame's centre, leaflets and heads (`_basic`, `_basic_oblique`),
    the mapping atoms (`_map_points`), the orientation and tilts
    (`_orientation`, `_tilts`) and the chains' geometry (`_geometry`): 11
    to 44 times; they read only the coordinates their Tcl procedures read;
  - the leaflets' surfaces (`_sfit`, `_sfit_oblique`, `_area_factors`,
    `_refine`): the fit 64 to 88 times, the curved areas 47 to 62, the
    midplane's refinement 8 to 9;
  - the order parameters (`_order`: C–H, united-atom and bond terms): 19
    to 55 times;
  - the density profiles (`_density` reads its selections first now,
    `_dheights`, then asks its twin): 1.6 to 3.4 times; VMD's reading of
    the selections is most of what is left.
- `membrane analyse` with every analysis but the contacts, a frame, the
  twins off then on (medians of five interleaved runs, 2026-11-12): the
  Martini membrane around a protein (598 lipids, 41 frames) 123.9 to
  18.1 ms, 6.9 times as fast; the all-atom POPC membrane (1,162 lipids)
  562 to 210 ms, 2.7 times. The records the same as text.
- The lint's rule `load` (`vmdkit lint`, `tools/lint.tcl`): a plugin's code
  loads no compiled library; compiled code goes into the kit's accelerator.
  The kit's own loader is allowed (`lint.allow`).
- `NATIVE=on sh tests/run.sh`: every suite with the twins on (the default
  is off); `tests/t0/native.tcl` (58 checks in Tcl 8.6 and 9: each twin and
  the box's helpers against the Tcl procedures, every kind of failure and
  its log line, clean, the tool), `tests/t1/native.tcl` (51: whole records
  and the answers made from them, on made bilayers and the user's two
  membranes, read in place); the rules suite holds the areas, the twins'
  Tcl calls, page and tests, and refuses fused arithmetic in `lib/native`.
  The clean-Linux job (`tools/ci_job.sh`) runs T0 again with the twins on,
  and every native suite under AddressSanitizer and UndefinedBehaviorSanitizer;
  `tests/ci_packages.txt`: gcc, libc6-dev, tcl9.0-dev. `tests/run.sh` shows
  the end of a suite's log when it left no verdict (a clean-Linux job keeps
  no log). `NATIVE=on tclsh8.6 tests/tools/promise.tcl TAG`: an older
  release's suites on this code with the twins on (1.6.0's membrane suites
  so: green).
- Each area's suites, `tests/t0/native_<area>.tcl` and
  `tests/t1/native_<area>.tcl` (basic, density, geometry, maps, order,
  orient, protein, surfaces, voronoi; T0 303 checks, T1 in VMD): each twin
  called alone against its Tcl procedure with the twins off, on made-up
  cases (ties, edges, oblique cells, integers, empty inputs, one value for
  several arguments), then every record on the made systems and the user's
  two membranes, read in place. The loader's suite checks the library's
  twins against those the sources register (`kit_twin` in
  `lib/native/*.c`); the T1 suite's hexagonal bilayer has its oblique
  cell's twins now (its label still said none).

**Docs:** decision 0023; `docs/modules/native.md` (every twin, each with
its Tcl procedure, file, answer, records and size; how to add one); traps T-NAT1 to T-NAT6 and T-PERF3 (`docs/traps.md`); promise runs
with the twins on (`docs/testing.md`).

**Inside:** the helpers two or three areas each had, once: `kit_is_integer`,
`kit_imod64`, `kit_checked`, `kit_coords_len` in `core.c`,
`kit_cell_of_doubles` and `kit_box` in `cell.c` (`kit_native.h`).

**Next (decision 0023, ROADMAP):** N4, the answers made after the pass
(rotation and wobble, g(r), curvature, profiles); N5, a whole frame read
by `gettimestep`, if measured worth it; N6, clusters and contacts.

## 1.6.1 — 2026-11-11

Fixes only (decision 0010): 1.0.0's, 1.5.0's and 1.6.0's suites run on
this code. What MembraneView's figures found in 1.6.0's plot parts.

**Versions:** every package is 1.6.1, requiring the others at 1.6.

**Fixed:**

- `vmdkit plot legend`: an entry marked by a dash (`{colour dash}`, since
  1.6.0) has its label too; 1.6.0 drew its line only, so every lower
  leaflet's and dashed density's name was missing from MembraneView's
  plots and figures. plotseries.t2 counts each entry's label and mark
  (solid, dashed, dotted, dashdot, a Tk dash list, a two-word colour;
  `-mark box`, `line`, `dot`) and `-measure 1`'s rows.
- `vmdkit plot draw_axes`: the plot area's background and its grid go
  under whatever was drawn on the canvas before the axes, and over the
  dark scheme's canvas background. 1.6.0 drew the background over a
  raster drawn first (MembraneView's micelle timeline was blank). Drawn
  after the axes, the order is as it was. plotseries.t2 checks a raster
  and a line drawn first, in both schemes, and the usual order.

**Docs:** trap T-NS5 (`docs/traps.md`): a global procedure named like a
VMD command (`proc render …`) takes VMD's command's place for the whole
session, and the kit, which calls VMD's commands by their global names,
calls it (a helper of MembraneView's case studies made the kit's picture
call itself). The lint's rule `shadow` already finds it in a plugin's
files; `tests/t0/lint.tcl` now checks a docs script's global `proc render`
and `proc ::display`.

## 1.6.0 — 2026-11-11

Additions only (decision 0010): 1.0.0's and 1.5.0's suites run on this code.
What MembraneView's port needs to be concluded (its port plan's G8, G9,
G12, G14, what its phase 3 found, and its phase 10's measure): the lipid
contacts and their maps, the maps' mapping atoms, aggregates and micelles
(two new packages), the plot parts, a faster bilayer pass with the same
numbers, the packages of a project's clean-Linux job; and the P2 plateau
found by VMDFlow's Lipid rotation node.

**Versions:** every package is 1.6.0, requiring the others at 1.6.

The lipid contacts in `vmdkit::membrane` (its port plan's G8):
MembraneView's contact analysis, with VMD's own searches.

- `vmdkit membrane analyse -what contacts` (`-contact_cut auto -hb_cut 3.5
  -hb_angle 30 -sb_cut 4.0`, and `-protein`): at every frame, each lipid's
  atom pairs with the protein and the residues it touches, its atom pairs
  with water and those of its tails, the lipids it touches (of each
  species, with several), its atom pairs with the other leaflet, its
  hydrogen bonds and salt bridges with the protein; the tallies by lipid
  and residue of the contacts, hydrogen bonds and salt bridges; the
  warnings of a trajectory the searches cannot see whole (no periodic
  images). Records' keys `contacts`, `contact_columns`,
  `contact_residues`, `hbond_residues`, `salt_bridge_residues`,
  `contact_info`, `contact_warnings`; `-compact 1` packs them.
- The counts are per-lipid quantities, named as the others
  (`protein_contacts protein_residues water_contacts tail_water_contacts
  lipid_contacts lipid_contacts:SPECIES interleaflet_contacts hbonds
  salt_bridges`; MembraneView's `cprot cres cwat cwtail clip cwith:SPECIES
  cinter hbond sbridge`): `quantities`, `values`, the tables of the
  per-lipid quantities and `map` take them (maps of contact counts).
- `vmdkit membrane table records residue_contacts ?-kind contacts|hbonds|salt_bridges? …`:
  a row a residue, its occupancy, the lipids and atom pairs there a frame,
  the enrichment of a species (MembraneView's `residue_contacts`).
- `vmdkit membrane table records free_energy -quantity q ?-temperature 303.15? …`:
  −kT ln(P / Pmax) of any per-lipid quantity's distribution (MembraneView's
  `free_energy`).
- A protein's residues are told apart by their insertion codes too, which
  MembraneView does not do.
- Checked (`tests/t1/membrane_contacts.tcl`) against brute force on
  MembraneView's protein system with water and charged beads, and against
  MembraneView's own Tcl engine: every count of every lipid at every frame,
  the residues' tallies, the residue tables, the free energies and the
  maps of the counts exactly, on the made system, the all-atom POPC:CHL1
  and Martini POPC membranes, MOSAICS's all-atom membrane protein and the
  user's Martini 3 one (114,620 counts); the hydrogen bonds also by hand.

The maps' mapping atoms (MOSAICS's selection cards: what MembraneView's
port had to refuse in its phase 3):

- `vmdkit membrane analyse … -map_atoms head|mosaics|{species {atom …} …}`:
  the atoms that place each lipid on a map (MOSAICS's choice: the glycerol
  esters' carbons or beads), their places kept per frame (`map_points`,
  packed with `-compact 1`, cut by the window) with `map_owner`,
  `map_names`, `map_warnings`. `head`, the default, keeps nothing new.
- `vmdkit membrane map … -stamps auto|heads|atoms`: the mapping atoms
  stamp, each its lipid's value (its own height for the heights' kinds)
  and its share of its lipid in `density` and `enrich`; `auto` takes them
  when the records have them.
- `vmdkit membrane card file`: a MOSAICS selection card read as data:
  `{species {atom …} …}`.
- Against MembraneView's Tcl engine (`tests/t1/membrane_mapatoms.tcl`,
  MOSAICS's choice and a card): the same atoms lipid by lipid, 22 maps,
  50,365 values within 8.3e-6 (single precision), no point told apart; its
  own checks of mapping atoms (its `tests/test_maps.tcl`, part 8) pass; a
  120° cell's thickness is the build's.

Aggregates and micelles (MembraneView's port plan's G9: its aggregates
mode), two new packages:

- `vmdkit::clusters` (plain Tcl): molecules joined through the periodic
  box by single linkage (`link`: each cluster made whole, the clusters
  that close a loop through the box told apart), a 3 × 3 tensor's axes
  (`eig3`), the shape they describe (`shape`), clusters followed from
  frame to frame with their events (`track`), the survival of runs
  (`survival`).
- `vmdkit::aggregates`: the amphiphiles of a selection (`auto`,
  `is_name`, `heads`, `molecules`), the system they make (`system`), a
  pass over frames (`analyse`: the aggregates at every frame; radial
  counts, chain order, bound counterions and each micelle's surface on
  its whole image, coordinates put back exactly), one frame from its
  numbers (`static`, `environment`, `snapshot`), and the results: sizes
  and a CMC estimate, tracking, events, membership, groups, shapes,
  series, Rg against N, summaries, radial profiles and radii, chain
  order, orientation, counterions, the surface, the micelles' diffusion
  and rotation, the heads' surface motion, residence, the surface map,
  composition against ideal mixing; the records' window, another smallest
  micelle, the frame's labels, records and values; tables.
- Against MembraneView's own Tcl engine on its synthetic micelles (its
  maker, ported as `tests/tools/make_micelles.tcl`, the DCD file's time
  written right): every frame's labels and aggregate records the same,
  bit for bit; every molecule's values within its single precision; every
  answer of its aggregates mode the same (`tests/t1/aggregates.tcl`). The
  public MC3 nanoparticle of Kjølbye et al.: the same labels and records.
- `vmdkit membrane lipids`: each lipid's `heavy` and `tail` atoms (the
  clustering's).

Plot parts for a plugin's own plots (MembraneView's port plan's G12: its
MSD, order and per-leaflet plots; VMDFlow's plots of Statistics and MSD):

- `vmdkit plot setup … -xlog 1 -ylog 1`: logarithmic axes, each decade the
  same width; the window's ends above 0. `to_pixels` refuses a value at or
  below 0 there (`{VMDKIT PLOT VALUE}`), `to_data` and `readout` give the
  values; `draw_axes` gives a log axis the ticks of `logticks`, labelled as
  numbers; `wrapped_runs` leaves out values at or below 0 on it; `raster`
  is refused on a log axis (`STATE`).
- `vmdkit plot logticks lo hi ?n?`: a log axis's ticks, 1, 2 and 5 of each
  decade, else the decades, else every k-th decade; exact decimals.
- `vmdkit plot runs c xs ys`, `vmdkit plot line c xs ys ?options?`: a
  series broken at its gaps (blanks, text, NaN, values at or below 0 on a
  log axis), drawn with `-color -width -dash -tags` (tagged `series`).
- `vmdkit plot dash name`: `solid dashed dotted dashdot` as Tk dash lists
  (`dashed`, `{6 3}`: the first MembraneView's lower leaflet).
- `vmdkit plot errors c xs ys errs ?options?`: error bars (`-cap`) or a
  band (`-style band`, under the series, its fill the colour most of the
  way to the plot's background in either scheme); an error a number or a
  pair `{below above}`; on a log axis an end at or below 0 is the plot's
  edge.
- `vmdkit plot legend`: a colour given as `{colour dash}` is marked by a
  dashed line.
- Checked in `tests/t2/plotseries.tcl` (a whole log–log MSD plot at 8, 12
  and 24 pt, light and dark, nothing overlapping; its picture by `vmdkit
  snapshot`: the band's colour, the dashes) and `tests/t0/ui.tcl`.

`vmdkit diffusion` (found by VMDFlow's Lipid rotation node): `rotation`
gains `p2_normal` and `p2_normal_items` (each item's ⟨P2(cos θ)⟩, θ to the
normal), and `fit` of a rotation `p2_plateau_normal`, the plateau of free
turning about the normal (the mean of ⟨P2(cos θ)⟩²). `p2_plateau` is
unchanged.

**`vmdkit::membrane`'s pass faster, the same numbers** (MembraneView's
port, phase 10: the port is to be no slower than the first MembraneView's
Tcl engine): the protein's distances searched in rings of cells (a coarse
grid first: heads with no atom within reach; the cell's image screening
the atoms before the minimum image's arithmetic); the minimum image written
out in the directions, the geometry and the order of bonds; the tilts from
the orientation's axes when both are asked; the Voronoi cells of the
lipids only when a protein's atoms bound them; the neighbours and pair
thickness from cells holding their heads; the density profiles weighted
with VMD's `vecscale` and `vecadd` (C) where they are. Every record of
`analyse` is 1.5.0's, value for value as text
(`tests/t1/membrane_speed.tcl`; trap T-PERF2). The rotation of
`vmdkit::diffusion` takes each lag's pairs of frames as lists, the same
sums. `vmdkit vmd index_text` takes indices written plainly as they are
(the same text; 1.1 s → 45 ms for the 213,000 atoms of a membrane). With
MembraneView's port (its analysis of every item but the contacts, ms a
frame, medians of three runs interleaved with MembraneView's Tcl engine,
2026-11-11): a Martini membrane with a protein (598 lipids) 420 → 143
(MembraneView 129), the bilayer alone 16.4 → 3.8 (3.8); 1,162 all-atom
POPC 787 → 577 (545), alone 61 → 24 (22).

- `vmdkit membrane extend records ?-what {neighbours pair_thickness}?
  ?-nbr_radius 10? ?-pair_xy 6?`: each lipid's neighbours and pair
  thickness added to the records from their own heads, leaflets and boxes,
  the numbers `analyse -what {… neighbours pair_thickness}` makes, when they
  are first wanted rather than at every frame of the pass (MembraneView
  counts them when asked).

The packages of a project's clean-Linux job (G14): `tools/ci_job.sh`
installs the Debian packages named in the project's
`tests/ci_packages.txt`, a name a line, each checked as a Debian package's
before any is installed (`sh tools/ci_job.sh --packages FOLDER` prints the
list checked; `tests/t0/cijob.tcl`, outside the promise as the tools are).

A stopped `vmdkit movie encode` left, now and then, a hidden partial file
beside the movie: ffmpeg, told to end, first finishes its file, and a slow
one made it again after the kit had dropped it. It now waits for ffmpeg to
end (at most 5 s) before dropping what it left (trap T-TOOL6).

**Tcl 9.1** (Homebrew's, 2026-11-11): the kit's suites pass in it too. It
no longer gives a number a text form in `$v eq ""` or `string is double`
without `-strict` (T-SHIM1): the two checks that pin Tcl's behaviour say
which Tcl they ran in (`tests/t0/num.tcl`). The matrix stays on 9.0.

## 1.5.0 — 2026-11-08

Additions only (decision 0010; decision 0021, accepted): 1.0.0's and 1.4.0's suites run on this code.
What MembraneView's port found in its phase 2 (its ROADMAP, "For VMDKit's
next release"), and the maps of its phase 3 (its port plan's G7).

Maps of per-lipid quantities in `vmdkit::membrane` (its port plan's G7):
MembraneView's stamping engine, from records, without VMD.

- `vmdkit membrane map records kind ?options?`: the map of a per-lipid
  quantity (`quantities`' names: `area order tilt height splay
  chain_length rg pair:LABEL distance neighbours pair_thickness`, and
  `chain1 chain2`) or of a kind made of several (`thickness midplane upper lower
  density enrich tiltdir`). Each lipid stamps its value within a radius of
  its head (`-radius auto`: MOSAICS's √(APL) / 2). The map gives each grid
  point's mean over the frames, its sd, a standard error from 5 blocks of
  frames and its sampling; points sampled too little are blank
  (`-significance`). It can be in the box, centred on the protein or fixed
  on it (`-mode box|centred|protein`), with `-cell`, `-maxf` and `-frames`.
  The neighbours and pair thickness are the records' (`analyse -what
  neighbours`, `pair_thickness`). The dict has MembraneView's keys, then `gamma`, `stamps`,
  `points`, `leaflet` and `species`.
- `vmdkit membrane map_table map`: a map as the kit's grid table, `x y
  value sd se rho` (`phi mag` for `tiltdir`), which `vmdkit plan resolve
  -kind map` draws; or a distribution of `map_inregion` as `centre percent_in
  percent_out`.
- `vmdkit membrane map_region map region`: a map's mean over `{rect x0 y0
  x1 y1}`, `{disc x y r}` or `{ring x y r0 r1}`.
- `vmdkit membrane map_diff a b`: the difference of two maps on one grid,
  its errors in quadrature.
- `vmdkit membrane map_inregion records quantity region ?options?`: a
  quantity's distribution inside and outside a region of a frame of
  reference (MembraneView's `inregion`).
- An oblique cell (a hexagonal box) is mapped through its fractions, which
  MembraneView does not do: it computes such a box as if it were
  rectangular.
- Checked against MembraneView's own Tcl engine on its protein system
  (`tests/t1/membrane_maps.tcl`): 23 maps of every kind and frame of
  reference, from compact records, are equal bit for bit, but for the
  tilt's, within 6e-6 (its `e2e pdist nbr pthick` as `chain_length distance
  neighbours pair_thickness`). Its own checks of its maps pass through the kit's
  commands. Against numpy (`tests/t0/membrane_maps.tcl`,
  `tests/tools/make_membrane_maps_reference.py`), on made-up records in
  rectangular, 120° and 75° cells, every value within 1e-9. A hexagonal
  bilayer's maps are checked against how it was built.
- Not ported: MembraneView's mapping atoms (MOSAICS's selection cards),
  which need every frame's atom positions in the records; maps of contact
  counts.

**Versions:** every package is 1.5.0, requiring the others at 1.5.

What MembraneView's port found in its phase 2:

- `vmdkit membrane analyse`:
  - `-what neighbours` (`-nbr_radius 10`): each lipid's neighbours in its
    own leaflet, at every frame, in the records (`neighbours`);
  - `-what pair_thickness` (`-pair_xy 6`): each lipid's height above the
    nearest head of the other leaflet (`pair_thickness`; MOSAICS's, as
    MembraneView has it);
  - `-vor_every n`, `-surf_every n`: the Voronoi cells and the leaflets'
    surfaces every n-th frame, `""` between;
  - `-protein auto`: MembraneView's automatic protein (the amino acids of
    all-atom, Martini and SIRAH proteins, else a nucleic acid, never the
    lipids), what it took in `protein_selection`.
  The defaults are MembraneView's. Oblique cells (hexagonal boxes) are
  handled. Without the new options, the records are as before.
- `vmdkit membrane quantities records` and `values records quantity`: the
  per-lipid quantities (area, order, tilt, height, splay, chain_length, rg,
  pair:LABEL, distance, neighbours, pair_thickness), a list a frame
  (MembraneView's `lvalues`).
- `vmdkit membrane window records first last`, and `vmdkit diffusion window
  rec first last`: the records of a window of frames.
- `vmdkit membrane table`: `series`, `rdf` (the lateral g(r)), `enrichment`,
  `enrichment_profile`, `profile` (against the distance to the protein, with
  the bulk), `distribution`, `distribution_summary`, with options of their
  own (`-quantity -species -leaflet …`). They are MembraneView's `lseries`,
  `rdf`, `enrichment`, `dprofile` and `ldist`.
- Checked against MembraneView's own Tcl engine on four membranes (every
  frame's neighbours exactly; its series, g(r), enrichment, profiles and
  distributions within its single precision) and the g(r) against numpy in
  rectangular and hexagonal boxes
  (`tests/tools/make_membrane_rdf_reference.py`;
  `tests/t0/membrane_quantities.tcl`, `tests/t1/membrane_quantities.tcl`).

## 1.4.0 — 2026-11-08

Additions, and one correction (decision 0010: a plugin made on 1.0 runs
unchanged; decision 0020, accepted): PEG-lipids and the charge families of ionizable lipids in
`vmdkit::membrane`, MembraneView's, the last of its force fields (its port
plan's G2).

- `vmdkit membrane lipids` sets a PEG-lipid's chain aside from its body
  (beads of the residues PEO, PEG, PEGM, EO or named as PEG beads, with the
  residue ending the chain; in an all-atom lipid the longest run of four or
  more ether oxygens between CH2 carbons), and takes as its head its
  phosphate, else the atom of its body the chain is bonded to. **Corrected:**
  until now a PEG-lipid's chain was part of its body: its head was the
  chain's free end (DMG-PEG's OH, not its NO) and the chain counted as a
  tail. Lipids without a PEG chain are found as before.
- New keys: per species `charges` (the net charge the structure gives),
  `pegs` (the chain's monomers) and `heavy` (the body's heavy atoms'
  names); per lipid `peg` (its monomers, from the link to the free end).
- `vmdkit membrane families lipids ?-pairs auto?`: the species that are two
  charge states of one lipid (MC3 and MC3H; A3D A3P, S1D S12 …; or by their
  charges), `none`, or the families given.
- `vmdkit membrane cationic lipids species`: 1 when its head carries a
  positive charge (by the net charge, else the name, else Martini 3's NP).
- Checked on made-up lipids (`tests/t0/membrane_families.tcl`,
  `tests/t1/membrane_peg.tcl`) and, when they are on this computer, on the
  Martini 3 MC3 nanoparticle of Kjølbye et al. (its 4,340 lipids as
  MembraneView finds them) and their DMG-PEG and ALC-PEG topologies, built
  from the `.itp` files read as data, against MembraneView's own detection.

- `tests/tools/make_bilayer.tcl` writes its DCD's time as an MD program
  does: DELTA the time step (2 fs, in AKMA units of 48.88821 fs) and NSAVC
  the steps between frames (50,000 for 100 ps). It wrote DELTA dt /
  48.88821 with NSAVC 1, which `vmd frame_time` read as 0.1 ps a frame
  (found by VMDFlow's MSD node). The coordinates are the same; the density
  reference's record of the file's SHA-256 is new.

**Versions:** every package is 1.4.0, requiring the others at 1.4.

## 1.3.0 — 2026-11-08

Additions only (decision 0010; decision 0019, accepted): 1.0.0's and 1.2.0's suites run on this code
(`tests/tools/promise.tcl v1.0.0`, `v1.2.0`). What MembraneView's port needs
for its phase 2 (its `docs/port_plan.md`, gaps G1–G6 and G11), and what
VMDFlow's membrane nodes and the move to 1.2.0 found (`ROADMAP.md`).

Series statistics, both PDB columns, a node's record of the kit that
checked it:

- `vmdkit stats acf t column ?-maxlag ""? ?-thin 1? ?-dt ""? ?-by column?`:
  a series' normalised autocorrelation (MembraneView's `acf_of`: its lags,
  every one up to 200 then each about 3 % beyond, or every one with
  `-thin 0`).
- `vmdkit stats errors t ?-columns {}? ?-by column? ?-blocks 5? ?-maxlag ""? ?-thin 1? ?-dt ""?`:
  the error of each column's mean, its values correlated: the statistical
  inefficiency g of Chodera et al. (J. Chem. Theory Comput. 3, 26–41,
  2007, doi:10.1021/ct0502864) summed up to the first lag where C is no
  longer positive, tau, neff, se = sd/√neff, and the error from 5 blocks.
- `vmdkit stats blocks t column ?-blocks 5? ?-by column?`: the means of
  equal blocks, as MembraneView cuts them.
- `vmdkit stats compressibility t column ?-temperature 300? ?-ddof 1? ?-blocks 5? ?-by column?`:
  a membrane's area compressibility K_A = k_B T ⟨A⟩/σ²(A) in mN/m (A in
  Å²), its error from blocks (MembraneView's).
- Checked against numpy (`tests/reference/series.json`, made by
  `tests/tools/make_series_reference.py`, which also runs the user's
  MembraneView's own `acf_of` and `block_se`, read-only): within 3e-15 of
  numpy, MembraneView's bit for bit; 4,000 values correlated past lag 200
  in 0.1 s.
- `vmdkit vmd write_pdb … ?-beta {}? ?-occupancy {}?`: values for both of a
  PDB's columns in one file (an area per lipid as B-factors and its
  leaflet as occupancy); `-field` and `-values` as they were.
- `vmdkit node kit_build`: the build of the kit loaded (the SHA-256 of its
  code; a release's repository and a plugin's copy of it give the same).
  A node's `validation.json` keeps the build that checked it
  (`kit_build`, an added key: the format stays version 1), and `vmdkit
  node validation` says whether that is the kit loaded now (`kit_status`:
  `same`, `other`, `unknown` for a record made before 1.3.0); `status`
  means what it did. Found by VMDFlow's membrane nodes: their records,
  written on a rehearsal of 1.2.0, still claimed a level the release
  failed, and stayed `current`. `docs/nodes.md` says how a plugin's rules
  ask every node checked on its copy. The example nodes' records written
  again.
- `vmdkit::diffusion` (lib/vmd/diffusion.tcl; `docs/modules/diffusion.md`;
  MembraneView's port, gap G3; VMDFlow's MSD node): how atoms, or residues
  and fragments (their centres, their atoms made whole), move over the
  frames, and how vectors turn. `positions` and `track` (from numbers, or a
  VMD molecule: unwrapped through any of VMD's boxes, rectangular,
  hexagonal or triclinic, each step its nearest image; VMD's coordinates
  never changed), `msd` (1, 2 or 3 dimensions, every time origin or about
  N, a drift removed: of every item or of groups, a leaflet's),
  `orientations` and `vectors` (unit vectors, the angle about a normal
  unwrapped by whole turns), `rotation` (C1, C2, the angular MSD, P2),
  `fit` (D with its standard error over the items and the line's own, each
  item's D, α; D_rot from the angular MSD and from ln C1, ln C2; P2's
  plateau and decay time), `lags` (MembraneView's), `table`. From the
  user's MembraneView and msdtool (its `-legacy_compat`, one origin fewer a
  lag, not ported). Checked against numpy (`tests/reference/diffusion.json`,
  `tests/tools/make_diffusion_reference.py`: rectangular, breathing,
  hexagonal and triclinic cells, within 1e-14), the synthetic bilayer's
  walks (D 5.05 ± 0.28 µm²/s made with 5, D_rot 0.507 ± 0.05 rad²/ns made
  with 0.5; its hexagonal twin within 2e-8), and, when on this computer,
  msdtool's and the first diffusion_coefficient tool's references on
  giorginolab's demo: equal on the coordinates as they are; unwrapped, 3 to
  5 % less, the demo's first frame holding three phosphates wrapped across
  the box, which those tools count as moves.
- `vmdkit membrane` (MembraneView's port, its phase 2: the rest of its
  bilayer pass; additions only, every answer of 1.2.0 kept):
  - `lipids`: each lipid's `insertion` code, headgroup vector (`hvec`, P to
    N) and rotation atoms (`rot`);
  - `analyse -what` takes `heads`, `orientation` (long axis, headgroup
    vector, splay), `geometry` (chains' end-to-end, radius of gyration,
    `-pairs`) and `protein` (`-protein`, `-protref`, `-slab`, `-rmax`: the
    protein's centre and rotation, each head's distance to it, and with
    `voronoi` the protein's atoms as obstacles and its share of each
    leaflet); with `order`, each lipid's own order (`order_lipid`). Without
    `-what`, the five of 1.2.0, as before;
  - `analyse -compact 1`: the records of a value a lipid packed 4 bytes a
    value, as MembraneView keeps them (a quarter of the size as text);
  - `table … -frames {first last}`: MembraneView's analysis window, the
    same as analysing those frames; `table` kinds `heads`, `orientation`,
    `geometry`, `neighbours` (`-radius`), `protein`, `distances`,
    `lipid_order`; `leaflets` and `flips` end with `resname insertion`;
  - `normal`: a membrane that waves too much for two layers along a whole
    axis is found along its own, cell by cell (an 18 Å wave across z was y
    in 1.2.0); wherever 1.2.0's axis was right its answer is kept;
  - every new record checked against MembraneView's own Tcl engine frame by
    frame on three membranes (to its single precision), and against the
    truth of `tests/tools/make_protein.tcl` (MembraneView's protein maker,
    ported).
  - more force fields (MembraneView's): united-atom order terms (each CH2's
    hydrogens rebuilt; `tests/tools/make_ua.tcl`), SIRAH (its lipids, its
    fragments joined by bonds and refused without them, chains from its
    ester beads, its protein residues, water and ions never lipids;
    `tests/tools/make_sirah.tcl`, MembraneView's synthetic SIRAH bilayer),
    the rest of MembraneView's lipid names (Lipid21's residues, SIRAH's,
    the ionizable lipids); `lipids -names common` (Lipid21 and SIRAH lipids
    of three residues as their force field names them: PA-PC-OL is POPC);
    found as MembraneView finds them on each, and on a SIRAH membrane
    protein (CGTK) read in place.

The density profiles and the leaflets' surfaces (MembraneView's, its gaps
G5 and G6):

- `vmdkit membrane analyse … -what {… density surface} ?-dbin 0.5?
  ?-groups {}? ?-dref global|local? ?-smooth auto|suave|width?`: every
  atom of the system binned along the normal by group, four profiles
  (number, mass, electrons, charge per Å³) in bins of the box's height,
  from the bilayer's centre or the leaflets' midplane under each atom; the
  leaflets' smooth surfaces (the heads' kernel regression, periodic) and
  their curved areas. Rectangular and hexagonal boxes (the grid in the
  fractions of the cell's sides). Records `density`, `density_groups`,
  `density_bins`, `surface`, `surface_area`, `surface_empty`,
  `surface_grid`, `surface_warnings`; packed with `-compact 1`, sliced by
  `table -frames`.
- `vmdkit membrane table` kinds `density` (`group position number mass
  charge electrons`: Å⁻³, g/cm³, e/Å³, e/Å³; `System` the parts' sum),
  `potential` (V), `peaks` (D_HH from System's electrons, the heads'
  distance), `surfaces` (curved areas, excess, curved area per lipid),
  `surface` (a surface's heights), `curvature` (H and K maps),
  `curvature_dist`, `curvature_summary`; options `-symmetric`, `-surface`,
  `-maxf`, `-frame`.
- `vmdkit membrane groups` (the profiles' groups: species, parts, heads,
  chain ends, one's own), `electrons` (an atom's electrons, from its mass
  without an atomic number: a PSF), `surface` and `curvature` (the smooth
  surface of points of a periodic cell, its H, K and area factor), and
  `potential` (of a charge profile; 1/ε0 from CODATA 2018).
- Checked frame by frame against MembraneView's own Tcl engine on the
  synthetic bilayer (undulating; global and local; groups of one's own),
  the bilayer around a protein, the all-atom POPC:CHL1 and the Martini
  POPC membranes: the same groups, bins and grid; every frame's profiles
  within its single precision (2e-7), its area factors exactly. Against
  numpy (`tests/tools/make_membrane_density_reference.py`): the surfaces,
  their curvature (rectangular and oblique cells) and the potential within
  1e-12, every frame's profiles and surfaces of a synthetic trajectory
  within 1e-12. Against the synthetic bilayer's truth: each group's atoms
  in its profile, the heads 40 Å apart, flat surfaces of 64 Å² a lipid,
  in a hexagonal box too; an undulation's smoothed wave, its curvature
  and excess area (`tests/t0/membrane_density.tcl`,
  `tests/t1/membrane_density.tcl`).

**Versions:** every package is 1.3.0, requiring the others at 1.3.

## 1.2.0 — 2026-11-08

Additions only (decision 0010; decision 0018, accepted).

- Trap T-TOOL5 (`docs/traps.md`): Apple's git now and then fails to write
  an object into a repository made a moment before; the share suite tries
  that one error again (at most three times, said in its report).
 A 2D density of two columns, as decided
on 2026-09-30 ("a 2D density of two columns: a plot kind, a kernel density
or hexagonal bins"): a kernel density.

- `vmdkit stats kde2d t x y ?-grid 100? ?-bandwidth scott? ?-xrange {lo hi}?
  ?-yrange {lo hi}? ?-by column? ?-weights column? ?-method auto?`: the
  kernel density of two columns on a grid, as `scipy.stats.gaussian_kde`
  gives it (the full covariance, Scott's or Silverman's factor or one
  given, weights). A table `x y density`, a row per node. `-method exact`
  (each point's kernel to 8 standard deviations: scipy's to 10⁻¹⁴ of the
  peak), `binned` (linear binning onto the nodes, then their kernels: 0.4 %
  of the peak on the default grid) or `auto` (binned when there are more
  than twice as many points as nodes they fall on). Checked against scipy
  1.18.1 (`tests/reference/kde2d.json`, made by
  `tests/tools/make_kde2d_reference.py`): within 7·10⁻¹⁵ of the peak.
  10,000 points in 0.85 s.
- A plot kind `density`: `vmdkit plan resolve t -x a -ys b -kind density
  ?-value weights?` and `vmdkit plot table` draw two columns' points as
  their kernel density, a map drawn as one image (`raster`) with its colour
  bar and readout. `vmdkit plan guess` and `-kind auto` never choose it.
- `vmdkit plan kinds`: the kinds a plan may have (`lines points bars map
  density`); `resolve` and `plot table` say them when refusing another.
- The words of `resolve`'s and `plot table`'s refusal of another kind name
  `density` too (words are outside the promise; the error codes are the
  same).
- `vmdkit::membrane` (new, `docs/modules/membrane.md`): lipid membranes,
  ported from the user's MembraneView (its lipid detection and its bilayer
  pass, the arithmetic kept), for VMDFlow's membrane nodes (the user,
  2026-11-08: "Think and proceed with the membrane nodes").
  `auto` and `is_lipid_name` (the lipids of a molecule), `lipids` (each
  lipid's head, tail ends, chains and order terms, from the bonds:
  CHARMM36 all-atom and Martini 2/3), `normal`, `analyse` (per frame: the
  leaflets with a local midplane, the P–P thickness, Voronoi areas, S_CD
  or P2 per slot, tilt), `table` (frames, leaflets, flips, areas, order,
  tilt) and `voronoi` (cells in a periodic box).
  Checked: against the synthetic bilayer MembraneView is tested on
  (thickness 40 Å, 64 Å², P2 0.82453, tilt 20°, one flip; its maker
  ported as `tests/tools/make_bilayer.tcl`), against MembraneView's own
  Tcl engine frame by frame on it and on an all-atom POPC:CHL1 and a
  Martini POPC membrane read in place (identical leaflets, centre and
  thickness within 1e-9 Å, order sums within 1e-9, areas within 1e-6,
  tilts within 0.05°), and the Voronoi cells against scipy
  (`tests/reference/membrane.json`, `tests/tools/make_membrane_reference.py`:
  within 1e-9). 20 ms a frame for 172 all-atom lipids, every analysis.
  Not yet: Slipids, united-atom order, Lipid21's names, SIRAH, PEG-lipids,
  a protein's share of the area, diffusion, maps, enrichment, curvature,
  aggregates (`ROADMAP.md`).
- `vmdkit::membrane` takes a hexagonal box (the user, 2026-11-08: "Yes,
  support hexagonal box"; GROMACS membranes use them): the box's sides a
  and b at any angle γ, c at right angles to both, the normal along z (as
  VMDFlow's Density profile accepts "a hexagonal one along z"); the
  minimum image, the local midplane, the areas (a·b·sin γ) and the
  Voronoi cells through the oblique cell. A box record is `{Lp Lq Ln γ}`.
  Refused: α or β other than 90°, a normal along x or y in such a box.
  `vmdkit membrane voronoi … ?-gamma 90?`: an oblique cell (A = lx (1, 0),
  B = ly (cos γ, sin γ)); without it, the rectangular box as before.
  Checked: the synthetic bilayer on triangular lattices in boxes of 120° and
  60° (`tests/tools/make_bilayer.tcl`, its option gamma: the area per lipid
  a·b·sin γ / 36 exactly, every cell equal at frame 0 within 1e-5 Å²,
  thickness 40 Å, P2 within 4e-7, tilt 20°, the flip), scipy with the
  oblique cell's 5 × 5 images (six cases, within 1e-9), and the
  rectangular code's records and tables byte for byte as before on the
  three membranes. MembraneView is no reference for such a box: it warns
  ("the box is not rectangular … : areas, maps and distances assume a
  rectangular box") and computes as if it were rectangular.

## 1.1.0 — 2026-11-08

Additions only (decision 0010: a plugin made on 1.0 runs unchanged; decision
0017, accepted); 1.0.0's suites run on this code (`tests/tools/promise.tcl v1.0.0`).

- A plugin's tests in a clean Linux: `sh vendor/vmdkit/tools/ci.sh` in its
  folder (its copy of the kit brings it), or `sh tools/ci.sh PROJECT`. The
  job is `tools/ci_job.sh` (was the kit's `tests/ci.sh`): the project's T0
  (`TIERS=t0 sh tests/run.sh`) in Debian's Tcl 8.6 and 9, in Apple's
  `container`. A suite skipped fails it, unless for want of VMD or listed
  in the project's `tests/ci_skips.txt` with its reason
  (`docs/plugins.md`, *Its tests in a clean Linux*).
- A plugin made by `tools/scaffold.tcl plugin` has `TIERS` in its
  `tests/run.sh` (the tiers run; the kit's runner had it), and its README
  and AGENTS.md name the clean-Linux run.
- The lint's `need` rule reads a `package require` of the kit whose
  package name is built (`package require vmdkit::$p 0.8`), as it reads one
  written out (found when VMDFlow and DihedralView moved to 1.0.0: their
  tests found such a line in each window's code, not the lint).
- The example nodes ask for the kit at 1.1, their validation records
  written again.

**Versions:** every package is 1.1.0, requiring the others at 1.1.

## 1.0.0 — 2026-11-08

0.10.0 with its version changed (decision 0010, criterion 5; decision 0016,
accepted by the user after reviewing it). No command, option, result, error code
or format changed. From this release on, a plugin made on 1.x runs
unchanged on every later 1.y (decision 0010, *What 1.0 promises*).

- A plugin asks for the minor it was made on: `vmdkit need MyPlugin 1.0`
  (1.0 or a later 1.x). A pre-1.0 range (`0.10-0.11`) refuses 1.0.0, and
  so does a `package require vmdkit::… 0.9` (Tcl satisfies a version only
  within its major): a plugin moves by its `need` line, the version of
  each of its `package require` lines of the kit (`1.0`), and its copy;
  once, as 1.y needs none of them changed.
- The pages show the 1.0 form of `need` (`README.md`, `docs/plugins.md`,
  `docs/architecture.md`, `docs/modules/vmdkit.md`), and each package's
  page and `docs/nodes.md` its `package require` at 1.0: a pre-1.0 version
  (`vmdkit::table 0.6`) refuses 1.0.0 (Tcl's major versions).
- The lint's advice for a project that never says which release it needs
  names 1.0's form (`vmdkit need <Plugin> X.Y`).
- `tools/ci.sh` runs the clean-Linux job in Apple's `container` (the user,
  2026-11-08: "from now on we'll only use Apple container for CI"; colima
  and docker before): the committed tree mounted read-only and copied
  inside the container, the report through a second mount, names looked
  up by this computer's own DNS server (`CI_DNS` names another).
- The example nodes' validation records written again on 1.0.0.

**Versions:** every package is 1.0.0, requiring the others at 1.0.

## 0.10.0 — 2026-11-07

The minor release before 1.0 (decision 0010, criterion 5; decision 0015,
accepted): no command changed, nothing a plugin must do; a plugin moves to it by its `need` line
(`vmdkit need Plugin 0.10-0.11`) and its copy. The 1.0 promise is
checked (decision 0010, *The promise is checked*): additions to the tests
and their tools.

- `tests/tools/promise.tcl TAG ?-vmd path? ?suite …?`: a promise run, TAG's
  suites on the kit as it is now, in a tree of its own in `tests/out/p/`
  (`docs/testing.md`, *Promise runs*). From 1.0.0 on, each 1.x release's
  matrix runs 1.0.0's suites so. The rules suite runs it on one suite.
- `tests/promise_outside.txt`: the suites outside the promise, each with its
  reason (`t0/rules`, `t0/lint`, `t0/vendor`). A promise run sets them aside
  and says why.
- The rules suite checks that every line of T0, T1 and T2 that names the
  kit's internals is inside a `testkit outside` block, or in a suite the
  manifest sets aside.
- The suites marked. The checks of the kit's internals (88 lines in 21
  suites) are in `testkit outside` blocks, or reach the kit through the
  commands its pages name (`vmd as`, `problems choose`, typing into a
  form's entries, a new `job start`). The checks that compare the words of
  messages and texts for people (notes, readouts, titles, headings, pages,
  usage lines, problems, a methods text) are split: what the promise covers
  runs in a promise run, the words are outside it. Every suite passes both
  ways.
- The suites tell a change from an addition (decision 0010, *What a 1.x
  release may add*; `docs/testing.md`, *Promise runs*, rule 5). The runs
  of 0.6.0's to 0.9.2's suites found checks failed by what a later release
  only added (`putback`'s keys, a look, icons, the spec language's
  statements); 81 checks in 25 suites were of that kind. They compare the
  keys they are about, test a list by membership and order, and read a
  table's first columns (`::kittest::pick`, `missing`, `in_order`,
  `begins` in `tests/setup.tcl`); a count of such a list is a least; a
  refusal's example is a name no release will take (`nosuch`); the icons'
  provenance is outside the promise. The checks kept exact say why.
- `vmdkit testkit`'s own suite runs the suites inside it as ordinary runs
  (`VMDKIT_PROMISE` unset for them).
- Trap T-VMD29 (`docs/traps.md`): VMD 2.1a1 quits rendering to a path of
  256 characters or more. The promise runner's tree is short for it, and
  `vmdkit vmd picture` refuses such a path (with its temporary name beside
  it) before it changes anything, rather than VMD ending (fixed).
- The tests in a clean Linux run on this computer: `sh tools/ci.sh` (a
  Debian container: Tcl 8.6 and 9, T0, as a user, UTF-8), the job
  `tests/ci.sh`; `.gitlab-ci.yml` removed (the user's GitLab compute credits
  are spent). Before every push and every release.
- Fixed: a toolbar's buttons (`Toolbutton`) took the system's label colour
  (black on macOS in light mode), unreadable on the dark look; they take
  the look's ink now (found by DihedralView's documents' picture of its
  dark window).
- Trap T-PERF1 (a hot loop in a script given to `uplevel`, as `vmdkit vmd
  scope` runs one: three times slower than in a procedure), and
  `vmdkit vmd scope`'s page says to put a long loop in a procedure.

**Versions:** every package is 0.10.0, requiring the others at 0.10.

## 0.9.2 — 2026-11-07

What DihedralView's window and figures found (the port's phases 3 and 4,
on 0.9.1; decision 0014, accepted). Additions only; a plugin that uses them asks for `vmdkit need
Plugin 0.9.2-0.10`.

- A spec's `shown` takes conditions joined by `and` and `or`, with `not`
  before the values: `shown {joint_mode surface or joint_mode 2d and
  joint_style not points}` (`{mode 3d}` reads as in 0.9.1). `vmdkit spec
  shown_clauses` reads it, `vmdkit spec shows p values` says whether a
  field shows; the form, the checks and the page use them. *To do:* a
  plugin whose option shows in several modes (DihedralView's 2D/3D plot's
  bins, colours and temperature) says so.
- `vmdkit tableview make … -titles {column title …}` and `tableview titles
  w ?titles?`: headings in words for columns whose names are not (`sd` →
  "σ"); the columns are still named by their names. *To do:* DihedralView's
  list gives its headings.
- `vmdkit vmd picture … -background colour`: a picture on another of VMD's
  colours (a gradient off meanwhile), VMD's background put back after.
  *To do:* a plugin that set VMD's background itself around a picture
  (DihedralView's figures, on white) passes it.
- `vmdkit figure write … -background none` (PNG): a page with transparency,
  for a layer over another picture.
- A spec's key `palette 1` on a choice of palettes: a form shows a button
  with the palette's colours and a menu of them; the checks refuse a value
  that is not a palette. *To do:* a plugin's palette options say so
  (DihedralView's plot options).

**Versions:** every package is 0.9.2, requiring the others at 0.9.

## 0.9.1 — 2026-11-07

What the ports found on 0.9.0 (decision 0013, accepted): DihedralView's VMD
layer and eight plots, and VMDFlow's move.
Additions only (decision 0002: a patch release changes no call); a plugin
that uses them asks for `vmdkit need Plugin 0.9.1-0.10`.

- `vmdkit vmd addrep m ?-style? ?-color? ?-selection? ?-material? ?-what?
  ?-by? ?-host?`: a representation added as a host's change, its settings
  set on it alone (`mol modstyle` …), never through `mol representation`
  and its siblings, which change what every later `mol addrep` takes and
  cannot be read back (DihedralView's colouring probed and restored them:
  a workaround). What VMD silently did not take is refused. *To do:* a
  plugin that adds representations (DihedralView's `viz3d`, VMDFlow's
  Colour by values) calls it.
- A spec's parameter key `shown {param value …}`: a form shows the field
  only while that parameter has one of those values (for `choices`, one of
  them chosen); its value is the form's either way. The spec's checks (it
  names another parameter; a choice's or a bool's values), its page and its
  JSON say it; `vmdkit form shown w name` says whether a field is shown
  now. *To do:* a plugin whose options depend on others (DihedralView's
  plot options) says so in its spec.
- Fixed: `vmdkit plot empty` placed its message and detail at fixed offsets
  (they touched at 24 pt); `vmdkit plot wrapped_runs` gave the values it
  was handed a text form (T-SHIM1). *To do:* a plugin that handed it
  copies (DihedralView's time series) hands it the values.
- `vmdkit files open_url url ?-dry 0?`: a web link opened in the system's
  browser, http(s) only, run with arguments, never a shell. *To do:* a
  plugin with its own link opener (VMDFlow's `open_url`) calls it.

**Versions:** every package is 0.9.1, requiring the others at 0.9.

## 0.9.0 — 2026-11-07

What DihedralView, the second plugin on the kit, needs (decision 0010,
criterion 1; decision 0012, accepted). Before 1.0 a minor release may
change commands: a plugin moves to it on purpose (`vmdkit need Plugin
0.9-0.10`, `tools/vendor.tcl copy … -tag v0.9.0`). *To do* says what a
plugin does.

- **A spec kind for several of a list:** `param types choices {phi psi}
  "Types" {…} values {phi psi omega …} ?labels …? ?min n? ?max n? ?empty
  …?`. Its value is a list of those chosen, kept in the values' order and
  each once; a word not among the values is refused, naming it; `min` and
  `max` count the chosen; none chosen is a value (held to `min`), not "not
  given". The spec's own checks: values needed, each once; `min`/`max`
  whole numbers; no `<name>` column named after it. Its usage, page and
  JSON (`default` a list, `[]` for none) say it; the node host checks it as
  any kind (`vmdkit spec problems`). `vmdkit form`: a check box for each
  value, four to a row, or (more than 8 values) a button with a menu of
  check boxes saying what is chosen; taken at once, never typed. *To do:* a
  host with its own handling of kinds (VMDFlow's pipeline files and
  checks) knows `choices`: a list value.
- **The table view, more of it** (DihedralView's list): `vmdkit tableview
  make … -id column` names rows by a column, kept through sorts and new
  tables (`selected`, `select`, `-command` and `at` by ids; the chosen ids
  a new table has stay chosen); `-tint {column colours lo hi}` or `{column
  command}` and `tableview tint w ?spec?` tint rows by a value, each in the
  ink that reads best on it, a chosen row showing the selection;
  `tableview refresh w column values ?-all 0?` replaces a column's values
  and draws only the rows in view (1,685 rows: 0.1 ms a frame; every row:
  6 ms), the others as they come into view; `-menu cmd` is called with `X Y
  row column` on the right button over a row (chosen first when it was
  not). *To do:* a list that tints, follows a frame or has a context menu
  (DihedralView's dihedrals) uses these.
- `vmdkit::job`: work in the background without `update` (T-TK4: it hangs
  VMD 2.1a1 with a window; DihedralView's analysis called it). `start cmd
  ?-host? ?-label? ?-progress? ?-done? ?-slice 40?` runs a command prefix
  in a coroutine started from the event loop; `tick done total` (the kit's
  progress kind: `-progress {vmdkit job tick}` makes a kit computation a
  job's) says how far it is, sees a stop, and gives the event loop its turn
  every slice; `stop ?-host?` (a host's jobs and node runs), `cancel
  token`, `stopping ?-host?`, `running ?-host?`, `host`, `status token`,
  `await token ?-timeout?` (not `wait`: VMD's). An error with no `-done` is
  logged, never lost; a job whose coroutine is deleted mid-way is let go
  (`gone`). Code run in a job is its host's: `vmdkit vmd host` gives the
  job's host to calls that name none. *To do:* a plugin's long work (an
  analysis, a pipeline) runs as a job, its Stop calls `vmdkit job stop
  -host MyPlugin`; never `update`.
- `vmdkit::prefs`: a plugin's preferences in the kit's folder
  (`<home>/<Plugin>/prefs.txt`), described by a spec, read as data and
  never evaluated: `values`, `save`, `forget`, `problems`, `path`. A value
  refused gets its default, a newer version's name is kept, each said in
  the log. *To do:* a plugin keeps its settings (and its window's size and
  panes: `docs/modules/window.md`) with it.
- **Overlays drawn by a host, and put back** (`vmdkit vmd overlay m key
  items ?-add 0?`, `erase ?key? ?-mol m?`, `drawn`): graphics a plugin draws
  in a molecule's graphics list, as one of its keys, erased by that key
  only (never another's or the user's), and by `putback` (with `-by`, the
  maker's), `retire` (every host's on its molecule), `detach` (keys
  renamed), `prune`. VMD numbers objects from 0 again after `delete all`
  (trap T-VMD27): an erase deletes only while the key's objects hold what
  was drawn. `putback`'s result has `erased`. *To do:* a plugin that
  deletes graphics ids it kept (DihedralView's `viz3d.tcl` `_g`,
  `clear_overlay`) draws through `overlay` and erases through `erase`.
- **A molecule's frame followed at a rate** (`vmdkit vmd follow m cmd
  ?-every 100?`, `unfollow`): the frame shown, at most every `-every` ms,
  the last one always said; `""` when the molecule is deleted. *To do:* a
  plugin that traces `vmd_frame` to redraw (DihedralView's `_frame_trace`)
  follows instead.
- **Fields over frames, kept and set back exactly** (`vmdkit vmd keep_field
  m field ?-frames {}?`, `set_field`, `free_field`, `kept_fields`; `change
  -kept` takes a field's key, with `-kind other`): `user` to `user4` are a
  frame's in VMD, `beta` and the others an atom's, all single precision
  (measured, VMD 2.1a1). *To do:* a plugin colouring by values at every
  frame (DihedralView's live angle, `user3`) keeps the field first and
  gives the key to its change.
- **A PDB file of a selection with a field in the file only** (`vmdkit vmd
  write_pdb s file ?-field beta? ?-values {}? ?-replace 0? ?-by ""?`): placed
  whole, noted as the kit's, the molecule's values set back exactly.
  *To do:* DihedralView's `write_flex_pdb` writes through it.
- **Time per frame** (`vmdkit vmd frame_time m ?-conf file?`): from a NAMD
  configuration (read as data) or a DCD header, times the stride the frames
  were read with; `why` when it cannot be told. From DihedralView's
  `timebase.tcl`. *To do:* DihedralView's `timebase.tcl` gives way to it.
- **VMD's colour scale, set and put back** (`vmdkit vmd color_scale
  ?-method m?`): recorded as a change on no molecule (`molid` `""`), put back
  by `putback` and `retire`; kept by `prune`. Only the method: VMD's `color
  scale midpoint` (`min`, `max`) sets the other two to 0, and nothing puts
  them back (trap T-VMD26). *To do:* DihedralView's `_use_scale` sets the
  method through it.
- The stubs know `graphics`, `color scale` and `colorinfo scale`, keep `user`
  to `user4` per frame in single precision, and write a selection's PDB
  (`writepdb`), as VMD 2.1a1 does (91 conformance cases). Since `change
  -kept` takes fields' keys, two of its refusals say so in other words.
- `vmdkit::palettes` (plain Tcl), colour palettes for values: DihedralView's
  28 (sequential, diverging, cyclic, qualitative) and the kit's two series
  palettes; `names`, `categories`, `exists`, `about`, `colors`, `at`,
  `ramp`, `pick`, `angle`, `tint`, `rgb`; `_r` reverses one. Those that are
  matplotlib's are its whole tables (`lib/core/palettes.txt`, made by
  `tests/tools/make_palettes.py` from matplotlib 3.11.2): a value takes the
  colour matplotlib gives it, checked exactly at 1,008 values
  (`tests/reference/palettes.json`). *To do:* a plugin with palettes of its
  own (DihedralView's `colormaps.tcl`) uses these; its colours become
  matplotlib's exactly (DihedralView interpolated 17 of them).
- The parts of a plugin's own plots (`vmdkit plot`, from DihedralView's
  `plotlib.tcl`): `sizes` (the margins and bands in the plot fonts),
  `setup` (a data window, margins, fonts, scheme; the transform kept, for
  `to_pixels`, `to_data`, `area`, `inside` and `readout`, with `-readout`
  the plugin's own words), `draw_axes` (ticks auto, none or given, formats,
  axis titles, a title), `raster` (a matrix of values as one image: 1,685
  × 1,000 values in about 0.7 s, its values left as numbers, the image
  freed with the canvas), `colorbar` (its title chosen among wordings),
  `legend` (rows that wrap; `-measure`), `fit_text`, `wrapped_runs` (an
  angle's series split where it wraps), `swatch` (a palette's picture),
  and `overlaps` (what collides on a canvas, texts turned as they are: for
  tests; DihedralView's `overlap_lib.tcl`). *To do:* a plugin that draws
  its own plots (DihedralView's eight) draws them on these, and holds them
  to `overlaps` at 8, 12 and 24 pt.
- `vmdkit plot viridis` and `palette` are made from `vmdkit palettes`:
  viridis is matplotlib's own table (its colours at 0, ¼, ½, ¾ and 1 are the
  five anchors it was interpolated from).
- Fixed, found by `overlaps` at 24 pt: an x tick label at the plot's right
  edge left the canvas; a y label in the corner could touch an x label
  (their boxes now as Tk draws them); a map's colour bar row reached into
  its title; a colour bar narrowed for its title could no longer hold its
  end labels. `vmdkit plot`'s "nothing is drawn" now names `setup` too.
- `vmdkit::figure`, figures from canvases (DihedralView's plan, G6): `write
  c file` as EPS of exactly a size in points (`-size`: the drawing scaled
  to fit and centred), its background painted (Tk's canvas PostScript does
  not), its texts in PostScript fonts made as wide as the screen's, a panel
  letter in a band of its own above (`-letter`); PDF, PNG and TIFF at a dpi
  by Ghostscript; `png` (a VMD picture made PNG), `letter` (a letter drawn
  on a picture), `sheet` (pictures on one sheet), `formats`. Written
  through `vmdkit files`. *To do:* a plugin that writes canvas PostScript
  itself (DihedralView's `figures.tcl`, VMDFlow's Save picture and Export)
  calls `figure write`.
- `vmdkit::movie`, movies by ffmpeg (G14): `folder`, `frame_file`,
  `frames`, `discard` (the frames, in a folder of the kit's own); `encode`
  of one sequence or of layers (sequences and still pictures, each at its
  place, over a background) to WebM (VP9), MP4 (H.264, an odd size made
  even) or PNG frames, written whole, with `-progress` and `-cancel`,
  yielding to the event loop inside a coroutine (a job); `ffmpeg` and
  `version` (a program a plugin names is checked to be ffmpeg, and stopped
  when it does not end); never through a shell. *To do:* a plugin that
  runs ffmpeg itself (DihedralView's `movie.tcl`) calls `encode`, its
  panels as `-layers`.
- `vmdkit vmd picture -renderer Tachyon`: VMD's external Tachyon, run by
  the kit at any size, with no resize of the display (so in text mode and
  with VMD's input closed too); `vmdkit vmd tachyon` finds one that runs.
  Trap T-VMD28: VMD 2.1a1's own does not start on macOS 26 (a library
  macOS refuses): `picture` says so.
- `vmdkit files reveal f ?-dry 0?`: a file or folder shown in the system's
  viewer, with arguments, never through a shell. *To do:* a plugin that
  runs `open`/`xdg-open`/`start` itself (DihedralView's `_open_folder`,
  VMDFlow's gui_io) calls it.
- `vmdkit::dihedrals`, the dihedral angles of a molecule (DihedralView's
  plan, G1): `find m text types ?-heavy 1? ?-covered {}?` (φ ψ ω, χ1–χ5,
  nucleic α–ζ and χ, rotatable bonds: four atoms bonded one to the next,
  their residue and labels), `quad`, `resolve`, `from_labels`, `types`,
  `canonical`, `greek`, `period`, `is_backbone`, `is_sidechain`,
  `is_nucleic`. Lifted from DihedralView's port as it was: neighbours by
  their bonds (not residue ± 1), one conformer of a residue with alternate
  locations, insertion codes in the labels; its answers and the port's
  compared dict for dict on four PDB files and VMDFlow's demo data:
  identical. *To do:* DihedralView uses it and deletes its own copy.
- `vmdkit vmd as host script`: code a plugin runs from a button or the
  console, as its host (its selections, changes, molecules and overlays its
  own), as its node runs and jobs are. *To do:* a plugin's code outside
  its jobs and node runs runs in `as` (or passes `-host`).
- `vmdkit problems choose w index`: a problem chosen as a click chooses it
  (its row chosen, the command hearing its where), for tests. *To do:* a
  test that reached into the list's tree (VMDFlow's) calls it.
- `vmdkit tableview shown w` (the rows shown, by number or id), `columns w`
  (`{name anchor width}` each), `note w ?text? ?-level info|error?` (the
  note line: a message where there is no table, an error in the problem
  colour, until the next `show`). *To do:* a test that read the view's tree
  (VMDFlow's) asks these; a plugin's own message bar for a table view
  (VMDFlow's Results bar) can be its note.
- Fixed: `vmdkit toolbar dropdown`'s fill left the menu's submenus, so a
  fill that made one failed the second time (VMDFlow destroyed them
  itself). They are destroyed with the entries.

**Changed**

- `vmdkit node stop -host h` stops the host's jobs too, and `vmdkit job
  stop -host h` its node runs: one stop per host, kept by `vmdkit job`. A
  node run in a job gives the event loop its turn at its ticks and stops
  when the job is cancelled. Nothing changes for a run outside a job.

**Versions:** every package is 0.9.0, requiring the others at 0.9.

## 0.8.0 — 2026-11-07

Toward 1.0 (decision 0010): the window layer's parts, and a stop that is
one host's (decision 0011, accepted). Before 1.0 a minor release may change commands: a plugin moves
to it on purpose (`vmdkit need Plugin 0.8-0.9`, `tools/vendor.tcl copy …
-tag v0.8.0`). *To do* says what a plugin does.

- `vmdkit form choose w name files`: files chosen for a file field as its
  dialog gives them, for tests and scripts. *To do:* a test that called
  `::vmdkit::form::_files_chosen` (VMDFlow's window test) calls it.
- Two plugins in one VMD share one copy of the kit, tested
  (`tests/t0/share.tcl`, also inside VMD): releases made at versions of
  their own (0.20.0, 0.20.1, 0.21.0; 1.0.0, 1.1.0, 2.0.0) give copies to
  scaffolded plugins, loaded in either order. The higher copy serves both;
  a copy loaded too early, of another minor before 1.0 or of another major
  from 1.0, is refused by `need` in words naming the copy.
- Fixed (trap T-PKG1): a plugin added after another had loaded the kit
  made the first one's later packages of the kit come from its copy, beside
  the first one's base. The kit's `pkgIndex.tcl` now declares nothing when
  another copy's base is loaded. *To do:* nothing; a plugin gets it with
  its copy.
- **A dark look** (decision 0004's dark colours): `vmdkit theme use Mp dark`,
  styles `MpD.*`, the flat look drawn in the kit's dark colours, every text
  at least 4.5:1 on its background (WCAG AA, computed by `tests/t0/ui.tcl`).
  `auto` is never dark (VMD's own windows stay light). What the kit draws
  in a plugin's windows follows: its check boxes and radio buttons (36 new
  images `ui_dark_*`, made by `tests/tools/make_ui_icons.py`), the
  plugin's tooltips, the canvases that `follow`, the drop-down lists, and
  `vmdkit snapshot`.
  - `vmdkit theme tokens ?look?`: `flat` (the default, as before) or `dark`,
    the same names; `vmdkit theme scheme prefix` (`light` or `dark`) and
    `vmdkit theme colors prefix` (the colours of the plugin's look).
  - `vmdkit plot table` and `empty` take `-scheme light|dark` (light by
    default: figures and exports); `vmdkit plot colors ?scheme?` and
    `palette ?scheme?`: the dark plot's colours, and its series lighter
    where they would not read (each at least 4.5:1 on the plot).
  - `vmdkit tip add … -prefix Mp`: the tip in the colours of the plugin's
    look.
  - `vmdkit snapshot window` takes the widgets' colours from their styles
    (fields, buttons, trees, headings, tabs, borders, scrollbars), a dark
    look's too; and a canvas pasted no longer brings a white line along its
    top and right edges (Tk's bounding box is a point larger than the
    canvas; it showed on any canvas not white).
  *To do:* a plugin offering the dark look draws its plots with `-scheme
  [vmdkit theme scheme Mp]`, and what it draws itself with `vmdkit theme
  colors Mp`.
- `vmdkit testkit outside why script` marks checks of what the 1.0 promise
  does not cover (decision 0010), and `vmdkit testkit promise` says whether
  this is a promise run (`$VMDKIT_PROMISE` 1: an earlier release's suites
  on the kit as it is now): then `outside`'s checks are not run, `err`
  compares codes and not words, and `done`'s minimum is not held.
- The flat look's `muted` is darker (`#5f6673`, was `#6b7280`): muted text
  at 5.3:1 on the window and 4.7:1 on a tab (it was 4.43:1 and 3.93:1,
  under WCAG AA's 4.5:1). A look is not a command: no plugin's call changes.

- The window layer's views (decision 0004's open parts):
  - `vmdkit tableview`: a table shown (numbers to the right, 8 digits, the
    table left as it was), sorted by a heading click as `vmdkit table sort`
    sorts, the first 5,000 rows with a note, rows chosen by their number in
    the table (the command hears the user only, T-TK2), copied as
    tab-separated text; 50,000 rows shown in about 0.1 s.
  - `vmdkit problems`: `{level where message}` items with their level's
    mark and colour, a click or Return giving the plugin the where.
  - `vmdkit logview`: a bounded log, its levels coloured, lines shown
    together when the window is idle, the view kept at the end unless the
    user scrolled up.
  - `vmdkit table order t column ?-order ascending?`: the rows' numbers in
    the order `sort` puts them (the table view's sort).
  - `vmdkit theme tokens` has the levels' colours `warning`, `note`, `done`.
  *To do:* a plugin with its own table, problems list or log (VMDFlow's
  Results, Problems and Log views; DihedralView's list) uses these.
- `vmdkit::molpick`, a molecule chooser that follows VMD (loads, renames,
  a new top, deletes): `make`, `get`, `put`, `molecules`, `shown`. It
  hears VMD through `vmdkit vmd listen ?-frames 1?`, `unlisten`, `traced`:
  VMD's news of its molecules and frames, for any part (no Tk needed). What
  VMD 2.1a1 writes (`vmd_molecule`,
  `vmd_initialize_structure`, `vmd_frame`) is in its page and pinned in
  `tests/conformance.tcl`. *To do:* a plugin that lists molecules itself
  (VMDFlow's, DihedralView's `refresh_molecules`) uses the chooser.
- `vmdkit::framefield`, the frames of a molecule to use (first, last,
  step; blank: the defaults; last −1: the last), checked as typed in a
  form's words, counted for its molecule and counted again as VMD reads
  frames: `make`, `get`, `put`, `commit`, `count`, `why`, `molid`.
- A form's molecule field follows VMD: its list (by number and name, a
  choice putting the number) kept as VMD changes, and a muted note when
  its value names no molecule VMD has now.
- The stubs write VMD's callback variables as VMD 2.1a1 does, and `mol
  rename` renames (it did nothing).

- `vmdkit::toolbar` (decision 0004's open parts): a plugin's toolbar.
  Buttons with an icon (the dimmed one when disabled) or a text, toggles
  and choices bound to a variable, buttons that drop a menu, separators,
  tips; a command's error logged, not lost; the progress ring (`progress
  w 0.4`, `busy`, `""`; a text beside it). It asks for the width all its
  items need, and given less moves the last ones into a menu at its end
  (`»`, `overflow`). From the first VMDFlow's and DihedralView's toolbars.
  *To do:* a plugin's own `_tb_button`, `_tb_toggle`, `_draw_progress`
  give way to it.
- `vmdkit::window`: a plugin's window made from a layout (`{toolbar left
  main inspector status}`): parts to fill, panes with sashes (the main one
  takes the room the window gains), a status line with a readout. `fit`
  sizes it to what its parts need and to the screen; sashes are clamped so
  no pane disappears; the size and sashes remembered are the plugin's
  (`-geometry`, `-sashes`; `geometry`, `sashes`, `-onchange`): the kit
  writes no preferences. `-onclose`, `-ondestroy`; a window made again
  starts from nothing. *To do:* a plugin's own `show`, `_fit_screen`,
  `needed_size`, `_clamp_sash` give way to it.

**Changed**

- `vmdkit node stop ?-host h?` stops only that host's runs (by default the
  current host's: inside a run, the run's; from a button or the console,
  the scripts' `""`), and returns the host. Before, a stop was every
  host's: one plugin's Stop stopped another plugin's run. *To do:* a
  plugin's Stop button calls `vmdkit node stop -host MyPlugin`.

**Versions:** every package is 0.8.0, requiring the others at 0.8.

## 0.7.2 — 2026-11-07

What the port still did less than the first VMDFlow (decision 0009,
accepted). Additions only: no call changes. A plugin that uses them asks
for `vmdkit need Plugin 0.7.2-0.8`.

- The node API's `files_in ctx folder patterns`: the regular files of a
  folder whose names match `*`/`?` patterns, sorted, each noted as read; the
  run's result has `looked` (`{folder patterns}` each), and `vmdkit node
  files_in folder patterns` gives what they match now. *To do:* a node that
  reads files it finds itself (VMDFlow's Colvars and GROMACS readers, their
  configurations) calls `files_in`; a host keys on `looked`, so that a file
  added later makes the result stale.
- The node API's `own`, `owned` and `adopt` take `-member k` (a member of
  a set the node makes itself, owned under `id/k`), and `disown ctx -from
  k` lets the members from `k` on go. *To do:* a node that owned members
  with `vmdkit vmd own` (VMDFlow's Load replicas and Load systems) calls
  the API, and so takes them over as Load files does.
- A spec's parameter keys `column_when {param value}` (a text naming a
  column of the input when another parameter says so) and `one_each param`
  (one word for each file of a parameter of files); `vmdkit spec
  column_names` takes the values (`?P?`) for the first. *To do:* a host
  checks them before a run (VMDFlow's Filter against a column, Load
  replicas' names).

**Versions:** every package is 0.7.2, requiring the others at 0.7.

## 0.7.1 — 2026-11-07

What the review of 0.7.0 found (decision 0008, accepted; trap T-CO1). With
one plugin and no coroutine, every call does what it did. *To do* says what
a plugin does.

- **The code running now is per coroutine:** the current host, the
  innermost selection scope and the node a node API call is about. A run
  paused in its coroutine (VMDFlow's in the background) and the code VMD's
  event loop runs meanwhile no longer share them; two such runs no longer
  pop each other's entries. A coroutine deleted while paused takes its
  hosts, selections, kept coordinates and node runs with it.
- `vmdkit vmd release ?-host h?` and `borrowed ?-host h?`: a selection is
  the host's that borrowed it; `release` frees the host's (by default the
  current host's) outside any scope and in the scopes of the code running,
  not every one. *To do:* a plugin that calls `release` passes its `-host`.
- `putback`: another host's change is undone only when it came after the
  first change put back on its own molecule.
- `own` refuses a molecule another host owns, and a key that owns another
  molecule still loaded; `move_owned` refuses a key that does (`STATE`).
  *To do:* `retire` a key before owning another molecule under it.
- `retire` says which other hosts' changes it undid, and which undo scripts
  failed (`…; another host's changes on it undone: …; not undone: …`).
- `coord_stamps -others 1`: other hosts' coordinate changes too. *To do:* a
  host whose results depend on the atoms passes it.
- `-host` is `""` or a plugin's name (a letter, then letters, digits, `_ .
  -`).
- `vmdkit node run`'s result has `stamps`: the changes the run recorded.
  Coordinates a node's code kept and gave to no change are let go when it
  ends, also after an error or a stop. *To do:* a host that keys a change
  node's result on `stamp_of` after the run can key it on `stamps`.
- A spec's `<name>` column must name a parameter (not `int`, `float` or
  `bool`) and, beside columns of fixed names, have a suffix that makes none
  of them: a spec's problem otherwise.
- `stats fes_rows` keeps the table's own `bin_x` and `bin_y` (`bin_x_bin`,
  `bin_y_bin`) instead of overwriting them.

**Versions:** every package is 0.7.1, requiring the others at 0.7.

## 0.7.0 — 2026-11-07

A register per plugin (decision 0007, accepted). One copy of the kit
serves every plugin in VMD; its register of changes made on purpose and of
molecules owned was one for all of them, and their names could collide.
Every call made as 0.6.1 has it does what it did in a session with one
plugin (all of it is the scripts' host, `""`). A plugin moves to 0.7 on
purpose (`vmdkit need Plugin 0.7-0.8`, `tools/vendor.tcl copy … -tag
v0.7.0`) and names itself. *To do* says what a plugin does.

- Every change and molecule owned belongs to a host, a word naming the
  plugin (`""` for scripts). `change`, `changes`, `stamp_of`,
  `coord_stamps`, `putback`, `detach`, `own`, `owned`, `owned_all`,
  `move_owned`, `adopt`, `retire`, `remove_owned_from` and `remove_owned`
  take `-host`, and work on that host's entries only; names are a host's
  own. `prune` is every host's. *To do:* pass `-host MyPlugin` to them.
- With no `-host`, a call is the current host's (`vmdkit vmd host`): the
  host of the node running, else `""`.
- `vmdkit node run … -host h`: the run's changes and molecules are `h`'s,
  and so are the kit's commands its node's code calls itself (VMDFlow's
  Load replicas). By default the host of the node running it, else `""`.
  *To do:* a plugin that runs nodes passes `-host`.
- `putback` undoes, on the molecules it puts back, every later change,
  another host's too (their undo scripts expect the molecule as it was),
  and its result tells them apart: `by` the host's makers, `others` the
  other hosts' (`{host maker}`). *To do:* a host reading `by` keeps doing
  so; `others` is new.
- `detach -host h` detaches `h`'s entries only (it detached every plugin's).
  `adopt` takes only the host's molecules.

**Versions:** every package is 0.7.0 and requires the others at 0.7, as do
the tools and the example nodes. *To do:* a plugin moving to 0.7 requires
the kit's packages at 0.7, and checks its nodes again (`tools/check_node.tcl
-page write -write 1`).

## 0.6.1 — 2026-11-07

What VMDFlow's move to 0.6 found (decision 0006, accepted). No command
changed for code that uses it as 0.6.0 has it: every item is new, or a
fix. A plugin that needs them asks for `vmdkit need Plugin 0.6.1-0.7`.
*To do* says what a plugin does, when anything.

- The node API's `change` takes `-kept key`, as `vmdkit vmd change` does:
  the coordinates a node kept (`vmdkit vmd keep_coords`) go with its
  change. Its errors are in the API's words (`change: -kept is for a
  change that moves atoms (-kind coords)`). *To do:* a node that records
  its change with `vmdkit vmd change … -by [dict get $ctx id]` (VMDFlow's
  Align) calls `change` instead.
- The node API's `adopt ctx -stamp s`, and `vmdkit node run … -alive cmd`:
  a molecule loaded from the same files by a node the host no longer has
  (or by a run detached, or by another member of the node's set),
  unchanged since, becomes the node's own, with a note that says so. The
  host says which nodes are there (`cmd id` returns 1 while node `id` is;
  it is asked only about ids under which nodes made molecules their own,
  so another plugin's molecule is never taken); with no `-alive`, every
  other node is. *To do:* a Load node calls
  `adopt` after `owned` and before loading (VMDFlow's Load files); its
  host passes `-alive`.
- A spec's column key `suffix S`: a column named after a parameter (`<x>`)
  gets `S` after its name when the parameter's value is the name of
  another of the table's columns (`{<x> suffix _bin}`: `count` becomes
  `count_bin`), and `_2` when it is the name of a column before it.
  `vmdkit spec columns` and the host's check of a node's outputs follow
  it. *To do:* a spec that left its columns out for this can name them
  (VMDFlow's Free-energy surface: `{<x> suffix _bin} {<y> suffix _bin}
  bin_x {bin_y when y} count probability free_energy`; Jarzynski: `{<x>
  suffix _x}`).
- Fixed: `vmdkit vmd adopt` dropped the entry of the molecule the key
  owned before (it stayed in VMD, no one's, never deleted). That molecule
  now goes as `retire` has it, or, taken from another member of the same
  set, to that member's place; the result has `said` (what was done to it).
  *To do:* a caller comparing the result with `{molid M from K}` takes the
  third key.
- Fixed: `vmdkit smd jarzynski` with `-x` named `pulls`, `work_mean`,
  `work_sd`, `dg` or `dg_cumulant` made a table with two columns of that
  name; that column now gets `_x` after it (`pulls_x`), as Free-energy
  surface's get `_bin`.

**Versions:** every package is 0.6.1 and requires the others at 0.6.
*To do:* a plugin moving to 0.6.1 copies it (`tools/vendor.tcl copy …
-tag v0.6.1`) and checks its nodes again (`tools/check_node.tcl -page
write -write 1`: their validation names the kit's version).

## 0.6.0 — 2026-11-07

What porting the first VMDFlow found the kit lacking (decision 0005,
accepted after the release). Before 1.0 a minor release may change commands: a plugin moves
to it on purpose (`vmdkit need Plugin 0.6-0.7`, `tools/vendor.tcl copy …
-tag v0.6.0`), after reading what follows. *To do* says what a plugin
does, when anything.

**The spec says more** (`vmdkit::spec`, the node contract):

- A table of several systems may start with a column `system` before the
  columns its spec names (unless it names `system` itself). *To do:* specs
  that left their columns out for this can name them (VMDFlow's
  histogram, smd, colvars, gromacs, forcefit).
- A column key `when P`: the column is there only when the parameter `P`
  is given (`{bin_y when y}`).
- `check condition message ?parameters?`, and a condition `given name`
  (the parameter has a value). A check about parameters comes out of
  `spec problems` as `{first message {p …}}`; one about none stays
  `{"" message}`. `given` is a reserved word in conditions. A check whose
  only parameters are under `given` is checked even when they have no
  value. *To do:* a host that relies on two elements per problem must
  take three; refusals a node made itself (both a width and a height, or
  neither; a column needed for a count) can be checks of its spec.
- Parameter keys `pairs 1` (a `columns` parameter of pairs: only the first
  of each pair names an input column; an odd count refused) and `also
  {words}` (words of a `column` or `columns` parameter that name no
  column), and `vmdkit spec column_names s name value`: the words to check
  against the input's columns. *To do:* a host that knew such parameters
  by name (VMDFlow's Choose columns' Rename, a Plot's series `none`) can
  read the spec.
- A statement `scene ?frame?`: the node pictures what VMD shows; `vmdkit
  node shown s P` is `vmdkit vmd scene` as the node sees it (`-frames 0`
  when its frame parameter is given), `""` for a node that pictures
  nothing. *To do:* a host keeps it in a result's key, so that a view
  turned makes a picture stale (VMDFlow's `run.tcl` names Render image).
- A sample statement `picture port ?width height?` and `vmdkit nodetest
  picture file`: a node that writes a picture reaches V0 ("its sample
  writes PORT as a whole picture of W×H pixels").
- `whole` reads right on a node that takes only tables ("Given a table of
  several systems, it takes it whole …"). *To do:* such nodes' pages
  change: run `tools/check_node.tcl -page write -write 1` on them.
- Every spec value has new keys (`scene`, `scene_frame`, `params` on each
  check): a spec value made by 0.5's `parse` is not 0.6's; parse it again.

**VMD borrowed** (`vmdkit::vmd`, `vmdkit::files`):

- `vmd keep_coords m ?frames?`, `set_coords key`, `free_coords key`,
  `kept_coords`, `coords_budget ?bytes?`, and `-kept key` on `change`
  (`-kind coords` only) and `undo_moves`: a change that moves atoms is put
  back bit for bit, the kit keeping the coordinates it moved (VMD's single
  precision, 12 bytes an atom a frame) within a budget (256 MB), let go
  when the change goes (put back, pruned, retired, removed). *To do:* a
  node that keeps them itself (VMDFlow's Align) can drop its store.
- `vmd picture -renderer` takes TachyonLOptiXInternal and
  TachyonLOSPRayInternal where VMD has them, the size given through VMD's
  environment with no resize (T-VMD23); the width and height returned are
  the picture's own, for every renderer. *To do:* a node that refused them
  (VMDFlow's Render image) can take them.
- `files glob_path pattern ?-in folder?` (`*` and `?` match in any part of
  a path; `[ ] { } \` are names' own; a part starting with `~` is a name)
  and `files is_pattern word`. *To do:* nodes that carry a copy (VMDFlow's
  replicas and the three pull readers) can call the kit's.

**Numbers and words** (`features`, `stats`, `table`, `linalg`, `smd`,
`record`):

- TICA's and VAMP's timescale is empty when 1 − |λ| (1 − σ²) is within
  (N + d + m)·ε of 0 (N pairs, d features, m the eigenproblem's size): λ
  cannot be told from 1 there, and the timescale was 1e14–1e16 rows.
  Every other number is as it was. *To do:* comparing timescales across
  0.5 and 0.6, take old values above about 1e13 rows as empty.
- `stats basins` says its problems in words a node can pass on (a
  free-energy surface's columns, the bins each row was counted in, "a
  greater depth"). *To do:* a node that reworded them (VMDFlow's basins)
  can drop that.
- Counts are said in the singular for one: "1 value", "1 row", "1
  column", "1 name" (table, linalg, smd, k-means, record compare). *To
  do:* tests that pin "1 values" change.
- Records are format 2: a step names its node's code digest (`record
  step -digest`); format 1 is still read and compared, and `compare` says
  when a node's code is not the code recorded. The record's page says a
  host may add steps, inputs and outputs after `finish`. *To do:* a host
  passes `-digest [vmdkit node digest folder]`; code that checks `version
  == 1` takes 2.

**The window layer** (`ui`):

- `vmdkit form make … ?-typed take|drop? ?-relative 1?` and `vmdkit form
  typed w ?name?`: a form destroyed takes the text typed and not yet
  taken (a right value reaches `-command`; `-typed drop`, the old way,
  drops it); `typed` says which fields hold such text. *To do:* a plugin's
  own keeping of it (VMDFlow's inspector) can go.
- A form's file field of a `file` parameter with `list 1`, or a `text`
  one with `files 1`, chooses several files; a file chosen inside the
  form's `-folder` is named relative to it (`-relative 0`: in full, the
  old way). *To do:* pass `-relative 0` to keep full names.
- A map of several systems shows the first system and says so ("system
  a: the first of 2 systems"; it drew them over one another); the readout
  names it. A points readout names a row by a column of words when the
  table has no id column.
- `vmdkit snapshot window`: texts keep their screen width (T-TK5), a
  tree's columns end at its edge, radio buttons are round, and `-scale`
  takes any number from 0.25 to 4 (its error says so).

**Versions:** every package is 0.6.0 and requires the others at 0.6, as do
the tools and the example nodes. *To do:* a plugin moving to 0.6 says
`vmdkit need Plugin 0.6-0.7` and requires the kit's packages at 0.6, and
checks its nodes again (`tools/check_node.tcl -page write -write 1`: their
validation names the kit's version).

**Examples, docs, traps:** `examples/nodes/hbplugin`, the first VMDFlow's
second tutorial: a node that drives VMD's hbonds plugin (`need_plugin`,
`tempdir`), V0 and V1. Traps T-VMD23 (the GPU ray tracers' size), T-VMD24
(a VMD plugin that calls `update`), T-VMD25 (`rotate` turns every
molecule), T-TK5 (a canvas's PostScript fonts), T-TK6 (a tclsh with Tk that
says nothing); T-FILE1 says how Tcl 8.6 shows `~t`.

## 0.5.1 — 2026-11-06

What VMDFlow's first nodes needed. No command changed; new: the node API's
`own` and `owned`, `vmdkit nodetest as_table`.

- Tests in VMD start it with `-startup /dev/null`: the user's `~/.vmdrc`
  may load a plugin, and with it the plugin's copy of the kit, before the
  suite (T-VMD21). `tests/setup.tcl` and `tools/check_node.tcl` refuse a
  kit loaded from another folder.
- `tools/scaffold.tcl plugin`: the plugin's `tests/run.sh` starts VMD the
  same way; its README puts the plugin's own folder on `auto_path`, not the
  one above it (where VMDKit, or another plugin, may be too); its AGENTS.md
  layout stays aligned whatever the plugin's name.
- The node API's `own` and `owned`: a molecule a node loads (Load files)
  becomes its own, kept between runs under the run's id (a set's member
  under `id/member`), its earlier one retired. The checks (V0, a node's
  tests, its example) remove the molecules a node owns before they compare
  VMD: such a node can reach V0. One left loaded and not owned is found.
- A sample's `expect` may name a molecule or atoms output, compared as a
  table of what it is (`vmdkit nodetest as_table`: its frames and atoms; the
  atoms it holds): a node that gives a molecule or atoms (Loaded molecule,
  Select atoms) can reach V0.
- A sample's `expect` may name an `outfile` parameter: the file the node
  wrote is compared with the expected one, as a table (V0, `-sample
  write`, the page): a node that writes files and gives no output (Write
  table) can reach V0.
- `vmdkit lint pages` reads an ensemble's map (or `-subcommands`) when the
  namespace has one: a plugin's subcommands `open`, `info`, `text` are
  procedures of other names (T-NS2), as VMDFlow's are.
- Trap T-VMD22: VMD's `measure fit` returns the identity for atoms with
  some symmetries (a flat square, a ring, a cube turned about z), so a
  sample made by hand must have none; pinned in `tests/t1/vmd.tcl`.

## 0.5.0 — 2026-11-06

Phase 5: the window's parts (decision 0004); and what a plugin is made
with (`docs/plugins.md`). Commands of 0.4.0 renamed: see *Changed*.

- The window layer (L2, `lib/ui/`), every package loaded without Tk, each
  plugin's look its own (a prefix):
  - `vmdkit::ui`: Tk's own commands (`commands`, 63, made from Tk 8.6 by
    `tests/tools/make_tk_commands.tcl`), `has_tk`, `check_prefix`;
  - `vmdkit::fonts`: a plugin's named fonts, one size (`init`, `size`,
    `family`, `name`, `names`, `roles`, `prefixes`, `listen`, `unlisten`);
  - `vmdkit::icons`: icons from folders (`folder`, `get`, `dim`, `names`,
    `forget`); the kit's check boxes and radio buttons, made by
    `tests/tools/make_ui_icons.py`;
  - `vmdkit::theme`: the looks host, native and flat, never VMD's (`init`,
    `use`, `available`, `title`, `resolve`, `choice`, `mode`, `track`,
    `follow`, `style`, `style_tree`, `bg`, `tokens`);
  - `vmdkit::tip`: tooltips (`add`, `text_of`, `remove`, `show`, `hide`,
    `shown`);
  - `vmdkit::plot`: a table drawn as `vmdkit plan` decides (`table`,
    `readout`, `empty`, `area`, `to_pixels`, `to_data`, `ticks`,
    `viridis`, `thin`, `palette`, `colors`); ticks exact decimals;
  - `vmdkit::form`: a form made from a spec (`make`, `values`, `get`,
    `put`, `commit`, `problems`, `why`, `field`, `more`);
  - `vmdkit::snapshot`: a picture of a window without screen capture
    (`window`, `ghostscript`).
- What a plugin is made with (`docs/plugins.md`):
  - `vmdkit::vendor` (testkit): a plugin's copy of a release, made from the
    release's tag (`git archive`, unchanged), `VENDOR.json` (the release,
    the tag's commit, every file's SHA-256), declared in the plugin's
    `pkgIndex.tcl`, replaced whole, refused when changed, checked
    (`parts`, `release`, `copy`, `check`, `about`); `tools/vendor.tcl`;
  - `tools/scaffold.tcl plugin <Name>`: a new plugin's folder on a release,
    the layout every project has, its copy, its first command and page,
    its tests (tclsh 8.6 and 9, VMD), all green at once;
  - `vmdkit lint rules`, `project` (the rules for plugins: layout, kit,
    need, copies, stdout, ternary, shadow, update, look, tcl9, encoding,
    paths, invisible; `lint.allow`) and `pages` (a namespace against its
    page); `tools/lint.tcl`. The kit holds itself to them (`lint.allow`).
  - `vmdkit files sha256_all`: many files' SHA-256 in one run of the tool.
- Tests: T2, the window layer in `tclsh8.6` and `tclsh9.0` with Tk
  (`tests/in_tk.tcl`) and in VMD 2.1a1 with a window (`tests/run.sh`);
  suites `theme`, `plot`, `form`, `snapshot`; T0 `ui`. `::kittest::settle`.
  `VMDKIT_ALL_SIZES=1`: every text size from 8 to 24 pt.
- Decisions 0003 (the node contract) and 0004 (the window layer) accepted
  by the user, 2026-11-06.

**Changed**

- `vmdkit::grid` is `vmdkit::maps` (`vmdkit maps read_dx`, `sites`; error
  codes `{VMDKIT MAPS …}`). Tk has a command `grid`: the tests' alias
  replaced it (T-NS2).
- The node API's `note` takes `line`, `atoms` `sel_text` (argument names
  only: `message` and `selection` are Tk's commands).
- The rules suite reads Tk's commands from Tk itself (`vmdkit ui commands`),
  checks procedure and package names against them, and covers `lib/ui/`.
  `bell` (smd) and `selection` (spec) written as data where a command
  starts are quoted.
- Trap found: T-TK4 (`update` in VMD 2.1a1 with a window never returns
  once a toplevel exists).
- `vmdkit vmd resize` waits for VMD 1.9's display with `update idletasks`,
  not `update` (T-TK4; found by the lint; never reached in VMD 2.1a1).
- The node scaffold's code, the model node and `docs/nodes.md` require the
  kit's packages at the release's minor (0.5); the rules suite checks tools
  and examples for it too, and checks the module pages with `vmdkit lint
  pages`.

## 0.4.0 — 2026-11-06

Phase 4: the node contract (`docs/nodes.md`, decision 0003). Commands of
0.3.0 renamed or changed: see *Changed*.

- `vmdkit::node` (L1), the node host. It covers a node's folder read as
  data (`lint`, `sample`, `digest`, `folder_files`), added all or nothing
  in its own namespace (`add`, `remove`, `names`, `about`, `spec`). One node
  is run with its inputs, parameters and outputs checked, sets of
  molecules, systems, a stop, notes, files, temporary folders and changes
  put back (`run`, `stop`, `record_step`). It has values on ports
  (`molecule_value`, `atoms_value`, `make_set`, `is_set`, `value_problem`),
  the node API (`api`: frames, atoms, molid, need_atoms, tick, progress,
  note, path, outpath, tempdir, need_plugin, change, molecule_value,
  atoms_value), the contract for agents (`contract`, `contract_json`), a
  node's page (`page`) and its validation (`validation`). From the first
  VMDFlow's `nodes.tcl` and `extend.tcl`.
- `vmdkit::nodetest` (testkit): a node checked. V0 is checked the same way
  for every node, V1 to V3 are its tests (`check`, `report`, `summary`,
  `write_validation`, `write_sample`, `write_page`). It also has the
  helpers its tests use (`folder`, `name`, `new_molecule`, `load_molecule`,
  `reference`, `tables_near`, `scratch`).
- `vmdkit::lint` (testkit): the rules of the code, read (`lines`,
  `commands`, `puts_stdout`, `ternary`, `node_code`); the rules suite uses
  it.
- `vmdkit vmd commands`: VMD 2.1a1's own commands (130), made in VMD by
  `tests/tools/make_vmd_commands.tcl` (`lib/vmd/vmd_commands.txt`).
- `vmdkit table to_text` and `write_file -digits full`: numbers in full.
- `vmdkit testkit`: a suite can run inside another (for a node's tests).
- `tools/check_node.tcl` (a node checked, in VMD or tclsh; `-sample
  write`, `-page write`, `-write 1`) and `tools/scaffold.tcl` (a new node's
  folder, a measure or a table node, that passes the check as made).
- `examples/nodes/gyration`: the model node, the first VMDFlow's first
  tutorial, reaching V0, V1 (shapes worked out by hand) and V2 (numpy).
- Suites: T0 `node` (137 checks), `lint`; T1 `node`, `nodetest` (the
  example, the scaffold, and a node broken in each way the contract names).

**Changed**

- `vmdkit vmd molecule` is `vmdkit vmd molid`; `vmdkit sandbox molecule` and
  `vmdkit stubs molecule` are `new_molecule`. VMD has a command `molecule`,
  which they hid in their namespaces (T-NS2).
- `vmdkit spec values`, `call` and `problems`: a text parameter left out has
  its default (it took `""`); given as `""`, it has none.
- Every package of the kit requires the others at the release's version
  (some still named 0.1); the rules suite checks it.
- The rules suite reads VMD's commands from VMD itself (`vmdkit vmd
  commands`): a list written by hand missed `molecule`, `plugin`, `help`,
  `wait` … (it found `help` as data in `spec.tcl`).
- Traps found: T-EXPR2 (division by zero: `ARITH`, not `TCL`; `1.0 / 0` is
  `Inf`), T-VMD20 (a molecule deleted under a selection), and T-NS2 again
  (VMD's own commands).

## 0.3.0 — 2026-11-05

Phase 3: VMD borrowed and put back, and the testkit's VMD parts. No command
of 0.2.0 changed.

- `vmdkit::vmd` (the VMD layer, L1), from the first VMDFlow's
  `vmdstate.tcl` and its Load and Render nodes:
  - VMD itself: `available`, `window`, `events_safe`, `resize`, `scene`;
  - molecules: `exists`, `molecule` (top, a number, decimal, or a name),
    `check`, `value`, `shape`, `views`, `set_views`, `look`,
    `load_molecule` (the top molecule and the views put back, nothing left
    when a file cannot be read, a structure with no atom refused);
  - selections borrowed: `sel` (made at the global level), `release`,
    `borrowed`, `scope`; `index_text`, `residues`; `with_coords`
    (coordinates set back exactly after a fit); `frames`, `check_frame`;
  - changes recorded and put back: `change`, `changes`, `stamp_of`,
    `coord_stamps`, `putback` (newest first; a maker's changes and those
    after them on its molecules), `prune`, `detach`, `undo_moves`,
    `undo_field`, `undo_volume`, `volume_print`;
  - molecules owned: `own`, `owned`, `owned_all`, `move_owned`, `adopt`,
    `retire` (never a molecule the user changed), `remove_owned`,
    `remove_owned_from`;
  - pictures: `picture` (TachyonInternal in text mode; `.ppm`, `.tga`,
    `.bmp`, checked whole; resized only when VMD's input allows it).
- `vmdkit::sandbox`: VMD's state (`state`), its differences (`diff`, 18
  kinds), the check that a script leaves VMD as found (`check`, with the
  changes it is meant to make), molecules made from data (`molecule`, with
  bonds).
- `vmdkit::stubs`: fake `atomselect`, `molinfo`, `mol`, `measure`,
  `animate`, `vmd_install_extension` and `tk_messageBox` for plain Tcl,
  with the first VMDKit's 78 conformance cases, run in VMD 2.1a1 and
  against the stubs.
- Traps found: T-VMD18 (`get fragment` on a molecule never analysed
  crashes VMD 2.1a1), T-VMD19 (moving back is not putting back in single
  precision), T-RET1 (`return -options` of a run that ended well does not
  return). `tests/run.sh` reports T1 suites as `<suite>.t1`, and fails a
  run with an error after its verdict.
- The version was 0.3.0 between the releases (decision 0002).

## 0.2.0 — 2026-11-05

Phases 1b and 2: the rest of the first VMDFlow's core that needs no window,
the description language and the records of runs that the new VMDFlow is
built on. No command of 0.1.0 changed.

Phase 2: the description language and the records of runs.

- `vmdkit::spec`: a spec describes a command or a node (`parse`, `lint`,
  `is`, `params`, `param`, `defaults`, `port`, `columns`). It is read as
  data, never evaluated: words as Tcl's parser makes them (the suite checks
  it against Tcl's own), a `$` or `[` outside braces refused. The
  statements are the first VMDFlow's catalog statements, with the same
  checks and words: its 62 node types read alike, 11,746 values checked
  alike. The one difference: `-99999999999` is no longer taken for a
  molecule's name. New statements: `name`, `title`, `category`,
  `version`, `cite`, `check` (rules across parameters: comparisons, `and`,
  `or`, `not`, parentheses) and `deviation`; columns may carry a unit; a
  file parameter may name its `extensions`. From a spec: the checks of
  values (`why`, `normalize`, `value`, `problems`), a command's options
  and inputs (`values`, `call`, and `command`, which makes the procedure),
  its usage line and Markdown page (`usage`, `doc`), its JSON (`to_json`),
  and the language itself (`language`, `language_json`).
- `vmdkit::record`: the record of a run, built step by step (`new`,
  `input`, `step`, `output`, `finish`): the software and kit (version,
  build, git), the platform, the protocol and its SHA-256, the files read
  and written with their SHA-256, each step's parameters typed by its
  spec, notes, times and outputs (a table as its rows, columns, the SHA-256
  of its CSV text and its numeric columns' statistics in full), the
  changes left, the references. As JSON (`to_json`, read back strictly by
  `parse`, byte for byte), as a methods text (`methods`). A rerun compared
  with a record (`compare`, `compare_text`): reproduced, within tolerance,
  differs or incomplete, step by step, with the first difference, the
  steps that follow from it, and the files read and written. A table is
  identical only when its text and its statistics in full are the same.
  A file written from tables within the tolerances keeps their verdict.
  The first VMDFlow's sixteen references, each checked against Crossref
  (`reference`, `references`, `ref_text`); builds (`build`, `kit`) and
  commits (`git`).
- `vmdkit::files`: texts and files under 64 kB are hashed in Tcl (a
  process cost 20 to 200 ms; the digests are the same).

Phase 1b: the rest of the first VMDFlow's core that needs no window, each
package compared result by result with the first VMDFlow
(`tests/tools/compare_with_first_vmdflow.tcl`: 12,767 results in all) and
checked against an independent computation.

- `vmdkit::network`: residue networks from tables of pairs (`graph`,
  `residues`), `centrality`, `betweenness`, `closeness`, `communities`
  (Louvain), `key`. Against path counts over scipy's shortest paths within
  1e-15.
- `vmdkit::grid`: OpenDX maps (`read_dx`) and their sites (`sites`).
  Against scipy's `ndimage.label` and `center_of_mass` within 1e-15. A value
  written with leading zeros is decimal; one in hex refused.
- `vmdkit::plan`: what a plot of a table should be (`guess`, `resolve`,
  `kind_for`, `axis`, `label_of`, `ticks`, `row_label`, `runs`, `groups`,
  `values_of`, `series_of`, `partners`, `is_residue`, `max_gap`).
  `resolve` takes the choices as options; `label` is `label_of` (VMD has a
  `label` command, T-NS2); a row of a system named `008` is labelled (the
  first VMDFlow failed).
- `vmdkit::smd`: steered MD: `namd_pull`, `colvars_pull`, `gromacs_pull`
  (one pull from its files), `pulls` (pulls as tables), `jarzynski`,
  `forcefit`, `rupture_fit`, `model`, and the readers (`read_log`,
  `join_logs`, `along`, `thin`, `read_colvars`, `colvars_header`,
  `colvars_config`, `colvars_choose`, `read_xvg`, `read_mdp`). Its test data
  made by the first VMDFlow's generator, now the kit's
  (`tests/tools/make_smd_data.py`, 43 files byte-identical). Sums of pulls'
  work and forces in a loop (T-SHIM3: `::tcl::mathop::+ {*}$list` gives
  every number a text form); a stop asked for during a fit from many starts
  stops it.
- The version was 0.2.0 between the releases (decision 0002).

## 0.1.0 — 2026-11-05

The new start (decision 0001, 2026-11-05): the foundation, from the first
VMDFlow's reviewed code and the first VMDKit's design.

- `vmdkit`: `version`, `root`, `need` (which copy of the kit is loaded, and
  what to do), `log` and `logto` (VMD's console, stderr, or a sink), `fail`
  (errors `{VMDKIT PACKAGE KIND}`), `opts` (`-name value` options).
- `vmdkit::num`: `isnum`, `dec`, `fromtext`, `blank`, `decimal`, `whole`,
  `fmt`, `full`, `isclose`: numbers decimal and finite, never octal, never
  through `expr`'s `?:`, a computed number never made text.
- `vmdkit::json`: the writer by type (`str num bool null strnull obj arr
  strs nums`) and the strict reader (`parse`: a name given twice, deep
  nesting and text after the value refused, faults by line and column).
- `vmdkit::files`: `home`, `path`, `target`, `ident`, `write_text`,
  `write_bytes`, `read_text`, `read_bytes`, `stamp`, the register (`wrote`,
  `ours`, `may_replace`; a user's file is never replaced unless the caller
  says the user allowed it), listeners, SHA-256 (`sha256`, `sha256_text`,
  `sha256_tool`: a system tool checked on FIPS 180's "abc", else Tcllib's,
  vendored).
- `vmdkit`: `tick` and `part` (progress, and stopping long work).
- `vmdkit::linalg` (phase 1): `zeros identity transpose matmul dot means
  eigsym eigtop gram gram2 cross congruent solve inverse levmar
  power_of_two`, the first VMDFlow's arithmetic bit for bit (314 results
  compared); against numpy's eigh within 3e-15 of the largest eigenvalue.
- `vmdkit::table` (phase 1): the value (`new from_rows is check columns
  ncols nrows has column row rows describe with_column take only stack
  groups numeric numeric_columns is_id`), `filter sort merge group choose
  calc pivot`, `parse to_text read_file write_file`. Changes from the first
  VMDFlow: `join` is `merge`, `read`/`write`/`text` are
  `read_file`/`write_file`/`to_text` (no procedure hides Tcl's `join` and
  `read`, T-NS2); `sort` is ascending unless `-order descending`; `group`
  sums cells written `010` as ten (the first VMDFlow read octal eight);
  `to_text` writes whole numbers in decimal form (`+3` as `3`); writing
  refuses a user's file.
- `vmdkit::stats` (phase 1): `summary summary_row quantile histogram smooth
  entropy fes fes_rows fes_summary basins`; histograms and surfaces read
  cells written `010` as ten; against numpy and scipy within 1e-15.
- `vmdkit::features` (phase 1): `matrix pca tica vamp kmeans`, bit for bit
  with the first VMDFlow (600 results compared); against numpy within
  1.4e-13.
- `vmdkit::num`: a computed number is told by its type as well (T-REP1:
  text held as a Unicode string has no string representation either; the
  parser kept `011` in a cpptraj file's second row).
- `vmdkit::testkit`: `begin check same near err skip note counts done`, the
  verdict file.
- Tests: T0 in Tcl 8.6 and 9 (`tests/run.sh`), the rules suite (layers,
  stdout, `?:`, names, versions, every command documented).
