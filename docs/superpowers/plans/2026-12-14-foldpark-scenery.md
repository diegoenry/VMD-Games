# FoldPark Scenery and Ride Controls Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The website's nine scenery settings drawn around the track in VMD (with the website's real panorama pictures behind Aurora, Reef and Nebula where VMD has background pictures, two-colour skies elsewhere), and the website's Cruise, Pillars and camera/fold keys in the FoldPark window and the `foldpark` command.

**Architecture:** A pure maths package `foldpark::landscape` (the website's seeded random numbers, each setting's shapes in the track's world space, the park's fit, sky and fog values), checked against fixtures the website's own scenery code writes; a VMD package `foldpark::scenery` that draws a landscape into a molecule FoldPark owns and keeps and puts back everything else it changes (background, gradient, background picture, depth cueing, borrowed colours, a material), showing a panorama where the VMD can and falling back to the gradient otherwise; the cruise mode in `ride::step`; pillars in `scene`; then the command and the window.

**Tech Stack:** Tcl 8.6/9, Tk, VMD 2.1.0a3 built from branch `feature/background-images` (Metal on macOS), VMDKit 1.9.0 (vendored); Node 22 + three.js 0.187 and Python 3 + Pillow 9.4 for the reference tools only (Pillow is in the owner's user site-packages: run the Python tool as plain `python3`, not `python3 -I`, which hides it; the pictures it reads are the owner's own website's).

**Spec:** `docs/superpowers/specs/2026-12-14-foldpark-scenery-design.md` (it extends `2026-12-14-foldpark-vmd-design.md`, whose Global Constraints still hold).

## Global Constraints

- Plugin `P = /Users/deb0054/work/vmd-plugin-projects/FoldPark/VMD-FoldPark`, branch `foldpark-vmd`; the web app `W = /Users/deb0054/work/vmd-plugin-projects/FoldPark/Foldpark` is read, never changed.
- New sub-packages `foldpark::landscape` (`P/lib/landscape.tcl`, no VMD, no Tk) and `foldpark::scenery` (`P/lib/scenery.tcl`), version `0.1.0`, each added to `P/pkgIndex.tcl` by the task that creates it.
- The kit's rules as before: `vmdkit need FoldPark 1.9`, host `FoldPark`, no `update`, no `puts` in library code, errors `{FOLDPARK USAGE|VALUE|STATE}`, every VMD change kept and put back exactly. `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` finds nothing.
- Tests: `sh tests/run.sh` (tclsh 8.6 and 9.1, Tk 8.6 and 9.1) and `VMD=/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd sh tests/run.sh` (the VMD of branch `feature/background-images`, built by the VMD session in `/Users/deb0054/gitlab/VMD-2.0.1`: t0, t1, t2) green after every task. When that build is missing or being rebuilt, ask that session; never fall back to another VMD silently, and name the VMD that ran in every ledger line. Never `rm`: files to throw away are moved to the scratchpad.
- JavaScript numbers: `Math.round` is `::foldpark::vec::jsround`; `seededRandom(seed)` is `seed = (seed * 1664525 + 1013904223) & 0xFFFFFFFF; return seed / 4294967296.0` (Tcl's integers are exact; `Math.imul(…) >>> 0` gives the same).
- World space is the website's (track points are already in it); drawing in VMD converts with `::foldpark::track::to_angstrom $track $p` (÷ `WORLD_SCALE 1.65`, the `yShift` taken off). The park: `box` of the track's `points`; `center` its centre, `radius = 0.65 * max(box size)`; `size = max(1, radius / 60)`.
- Setting names and labels, in menu order: `off Off`, `cellular "Cellular Drift"`, `eclipse "Solar Eclipse"`, `aurora "Aurora Fjord"`, `reef "Twilight Reef"`, `nebula "Nebula Observatory"`, `night "Bioluminescent Night"`, `black "Black studio"`, `day "Sunny Theme Park"`, `lab "Clean Lab"`. Default `off`.
- Website values, verbatim (W/src/scenery.js, solarEclipse.js, cellularDrift.js, coasterScene.js `_buildEnvironment`): presets `aurora {fog #608295}`, `reef {fog #437e8e}`, `nebula {fog #0d142d}`; fog densities `.00072/size` (aurora, reef, nebula), `.00057/size` eclipse, `.00065/size` cellular, `.0018` day, `.0015` lab, `.0019` night, none black; fog colours eclipse `#231526`, cellular `#191642`, day `#bae6fd`, lab `#0f172a`, night `#050816`; backgrounds eclipse `#0a0921`, cellular `#080d27`, day `#7dd3fc`, lab `#0f172a`, night `#050816`, black `#000000`; random seeds aurora `29352`, reef `48253`, nebula `9385`, eclipse `75712`, cellular `6385`, night (unseeded on the website) `50816`.
- Borrowed colours: VMD named colour ids `17 18 19 20 21 22 23 24 25 26 28 29 30 31 32`, set with `color change rgb`, their earlier rgb kept and put back. The track's colours (`magenta yellow cyan purple silver white`, the colour scale) are never borrowed. Pillars use VMD's own `gray` (column) and `black` (foot): no borrowing.
- Ride display: far clip `max(FARCLIP 60, 1.1 * SCALE * reach)` where `reach` (Å) is the farthest scenery point from the cart's park centre plus the park's radius in Å (`0` with no scenery); near clip unchanged.
- Fog: VMD `display depthcue on`, `cuemode Exp2`, `cuedensity = density_web * WORLD_SCALE / s`, where `s` is the view's scale (the ride's `SCALE 0.18`; in Overview the source molecule's own view scale, the diagonal of its `scale_matrix`). VMD fades to `Display Background`, so `Background` is the setting's fog colour and, for gradient skies, `BackgroundBot`/`BackgroundTop` the two sky colours.
- Panoramas (aurora, reef, nebula): the pictures `P/scenery/<name>-panorama.jpg` (JPEG quality 90, 2560 × 1280, from `W/public/scenery/<name>-panorama.webp`). The feature is there when `catch {display get backgroundmode}` is 0 (the four modes `solid gradient image panorama` came together). Shown with `display backgroundimage <file>`, `display backgroundmode panorama`, `display backgroundrotation follow`, `display backgroundyaw 0` (`backgroundfit` is not touched), every call in one proc of `scenery.tcl`; an error from any of them puts the background settings back and uses the gradient instead. Kept before the first change and put back: `display get backgroundmode|backgroundimage|backgroundrotation|backgroundyaw` (the image put back last of all, after the mode, so that `image`/`panorama` modes the user had find their picture). The panorama is not fogged; `Background` is still the fog colour (the website's `scene.background = preset.fog`).
- Keys in the FoldPark window (bind tag `FoldParkKeys`, as Space): `1` Cockpit, `2` Chase, `3` Overview, `c`/`C` cycle cockpit → chase → overview → cockpit, `h`/`H` fold the window to its Ride part and status line and back.

## Review Focus

1. **One setting, then another, then Off**: Off puts back the display and colours from before the first setting, not the first setting's. Test: Task 4 `scenery_switch_then_off_original`.
2. **A display the user set up before choosing scenery**: a colour redefined (e.g. `color change rgb 23 …` for a figure), or their own background picture (`display backgroundmode image` with their file): Off gives back their values, not VMD's defaults. Tests: Task 4 `scenery_user_colour_kept`, `scenery_user_background_kept`.
3. **The source molecule deleted mid-ride with scenery on**: the ride stops as before, the scenery molecule goes and the display and colours come back, no Tcl error. Test: Task 4 `scenery_source_deleted`.
4. **The scenery molecule deleted by the user** (VMD's Molecule menu): the display and colours come back; choosing a setting again works. Test: Task 4 `scenery_molecule_deleted`.
5. **Scenery chosen before any track is built**: it is remembered (`foldpark scenery` returns it) and drawn when a track is built, refitted on every rebuild; a big park (size > 1) is scaled and the ride's far clip reaches it. Test: Task 4 `scenery_before_build`, `scenery_refits_big_park`.

---

### Task 1: Reference fixtures for scenery and cruise

**Files:**
- Create: `P/tools/reference_scenery.mjs`, `P/tools/panoramas.py`, `P/tests/fixtures/scenery.json`, `P/tests/fixtures/scenery_sky.json`, `P/scenery/<aurora|reef|nebula>-panorama.jpg`
- Modify: `P/tools/reference_tracks.mjs` (a `cruise` run per case), `P/tests/fixtures/case_*.json` (regenerated), `P/tools/README.md`, `P/tests/t0/fixtures.tcl`

**Interfaces:**
- Produces: `scenery.json` = `{random: {seed29352: [first 8 values], …}, icosahedron: [60 xyz], box: [36 xyz], shapes: {aurora|reef|nebula: [{kind rod|rock|hoop|crate, color "#rrggbb", position [x y z], quaternion [x y z w], scale [x y z]}…]}, eclipse: {sun: [x y z] (wide 1), stars: [{d [x y z], light [a b]}…3300]}, cellular: {cells: [{d [x y z], radius, tint [r g b a]}…97], particles: [the first 1500, same form]}}`. `scenery_sky.json` = `{aurora|reef|nebula: {top "#rrggbb", horizon "#rrggbb", source "<file> <sha256>", picture "scenery/<name>-panorama.jpg <sha256>"}}`; the three JPEGs. Each case gains `cruise: {speed 1.0, dt 1/60, steps 600, u, v, trace}` from `stepCoasterPhysics(..., {speedMultiplier: 1.0, physicsMode: 'constant'})`.

- [ ] **Step 1: Write the failing test** in `tests/t0/fixtures.tcl`: `scenery_fixture_loads` (the five keys present; `shapes aurora` has 36 rocks, `reef` 16 rocks and a multiple of 15 rods per patch, `nebula` 6 hoops, 3 rocks, 24 rods, 12 crates; 3300 stars; 97 cells), `sky_fixture_loads` (three settings, `#rrggbb` each), `panorama_files` (each `picture` exists under `P`, is a JPEG of 2560 × 1280 read from its header, and its SHA-256 is the one written down), `cases_have_cruise` (every case has `cruise` with 600 steps).
- [ ] **Step 2: Run** `sh tests/run.sh fixtures`. Expected: FAIL (`scenery.json` missing).
- [ ] **Step 3: Write `tools/reference_scenery.mjs`** with `patchedModule` as in `reference_tracks.mjs`, patching `scenery.js` so that its imports of `three/addons/…`, `./cellularDrift.js`, `./solarEclipse.js` point at absolute file URLs, `seededRandom` and `sceneryBatch` are exported, and the `add` helper records `{kind (from geometry.type), color, position, quaternion, scale}` into `globalThis.__shapes` before baking. Eclipse and cellular: call `installSolarEclipse` / `installCellularDrift` with a `THREE.Group`, a stub scene `{}`, a stub headlight `{}` and `seededRandom(seed)`, then read the stars' `position`/`light` and the particles' `origin`/`tint` attributes; the sun is `setFromSphericalCoords(1, π/2 − .296, π + .525 + .415)`. Never call `panorama()` (TextureLoader needs a browser).
- [ ] **Step 4: Write `tools/panoramas.py`** (`python3 tools/panoramas.py --web <W>`, run from `P`): for each `public/scenery/<name>-panorama.webp`, the mean sRGB of rows at elevation 20°–35° (`top`) and 0°–5° (`horizon`) of the equirectangular picture (row 0 is the zenith), written with the file's SHA-256; and the picture saved as `P/scenery/<name>-panorama.jpg` (RGB, quality 90, same size, no metadata), its SHA-256 written beside it.
- [ ] **Step 5: Add the cruise run** to `reference_tracks.mjs` and regenerate: `cd W && node P/tools/reference_tracks.mjs --web W && node P/tools/reference_scenery.mjs --web W && cd P && python3 tools/panoramas.py --web W`. Expected: every earlier key of every `case_*.json` byte-identical (check with a short `node -e` comparing the JSON minus `cruise` against `git show HEAD:<file>`).
- [ ] **Step 6: Run** `sh tests/run.sh fixtures` and the whole suite. Expected: PASS; every earlier suite unchanged.
- [ ] **Step 7: Commit** `git add tools tests/fixtures tests/t0/fixtures.tcl scenery && git commit -m "Fixtures: scenery shapes, sky colours, panoramas, cruise runs"`.

### Task 2: Cruise

**Files:**
- Modify: `P/lib/ride.tcl`, `P/lib/player.tcl`, `P/foldpark.tcl`, `P/tests/t0/ride.tcl`, `P/tests/t1/player.tcl`, `P/tests/t1/command.tcl`

**Interfaces:**
- Produces: `::foldpark::ride::step track state dt speed ?mode physics?` (`mode` `physics|constant`, else `FOLDPARK VALUE`); `::foldpark::player::cruise ?0|1?` → the value (sets it, `Tell cruise`); `status` gains `cruise 0|1`; `foldpark cruise ?on|off?` → `on|off`.

- [ ] **Step 1: Failing tests**: t0 `ride_cruise_matches_fixture` (each case's `cruise` run: `u` and `v` within `1e-9` relative after 600 steps, the trace within `1e-6`), `ride_cruise_bad_mode` (`step … sideways` → `FOLDPARK VALUE`); t1 `player_cruise_told` (a listener hears `cruise`, `status` has `cruise 1`), `player_cruise_steady` (with cruise on, 120 ticks of `1/60` keep `v` at `17.5 * 0.65` within `1e-9` once the multiplier has settled); t1 command `command_cruise` (`foldpark cruise on` → `on`, `foldpark cruise` → `on`, `foldpark cruise maybe` → `FOLDPARK USAGE`).
- [ ] **Step 2: Run** `sh tests/run.sh ride` and the t1 suites in VMD. Expected: FAIL (unknown argument / subcommand).
- [ ] **Step 3: Implement**: in `ride::step`, `constant` sets `speed = baseCruiseSpeed` and skips the gravity block, exactly as `stepCoasterPhysics`; the player keeps `variable Cruise 0` and passes `[expr {$Cruise ? "constant" : "physics"}]`; `cruise` added to `SUBCOMMANDS`.
- [ ] **Step 4: Run** the same. Expected: PASS; the whole suite green.
- [ ] **Step 5: Commit** `git commit -am "Cruise: the website's constant-speed ride"`.

### Task 3: The landscape (pure maths)

**Files:**
- Create: `P/lib/landscape.tcl`, `P/tests/t0/landscape.tcl`
- Modify: `P/pkgIndex.tcl`

**Interfaces:**
- Consumes: `scenery.json`, `scenery_sky.json` (Task 1); `::foldpark::track::to_angstrom` is NOT used here (world space only).
- Produces: `::foldpark::landscape::names` → the ten names in menu order; `labels` → `name label …`; `random seed` → a command prefix whose each call returns the next value; `park track` → `{center {x y z} radius r size s}`; `sky name` → `{background #rrggbb top #rrggbb|"" bottom #rrggbb|"" fog #rrggbb|"" density d|0 picture <name>-panorama.jpg|""}` (`picture` set for aurora, reef, nebula only; `top`/`bottom` are their fallback gradient) (density already divided by size when given `size`: `sky name ?size 1?`); `shapes name park` → a list of items in world space, each one of `{triangle colour p1 p2 p3}`, `{cylinder colour p1 p2 radius}`, `{sphere colour p radius}`, `{point colour p}`, `{line colour p1 p2}`, `{disc colour center radius segments material}`, where `colour` is a `#rrggbb` and `material` `opaque|floor`; `colours items` → the distinct colours in first-use order.

- [ ] **Step 1: Failing tests** (t0 `landscape.tcl`, all against the fixtures): `landscape_random` (each seed's first 8 values exact), `landscape_icosahedron`, `landscape_box` (the unit shapes' triangles equal three's within `1e-12`), `landscape_shapes_<aurora|reef|nebula>` (the recorded shapes' count, colours, positions, quaternions, scales equal to `1e-9`), `landscape_items_rock` (a rock becomes 20 triangles whose corners are `q·(s∘v)+p` of the icosahedron), `landscape_items_rod` (a rod becomes one cylinder between `p ± q·(0, s_y/2, 0)` with radius `0.8 * s_x`), `landscape_items_hoop` (48 cylinders of radius `0.035 * s` around the ring), `landscape_eclipse` (3300 stars, the sun direction), `landscape_cellular` (97 cells, their radii and tints), `landscape_night_stars` (1400 points, each 420–600 from the origin, seeded: two calls give the same list), `landscape_park` (a hand-made 3-point track: centre, radius, size; a 600-wide park gives size 6.5), `landscape_fit` (aurora shapes for size 2 are scaled by 2 about the origin and moved to `(cx, 0, cz)`), `landscape_sky` (every name's values; aurora/reef/nebula take `top`/`horizon` from `scenery_sky.json` and name their picture, the six others have `picture ""`), `landscape_counts` (every setting under 20,000 items), `landscape_off` (`shapes off` → `{}`, `sky off` → all empty).
- [ ] **Step 2: Run** `sh tests/run.sh landscape`. Expected: FAIL (package missing).
- [ ] **Step 3: Implement** `lib/landscape.tcl`. Floors and grounds: aurora `#254755` / reef `#748779` disc radius 600 at y −0.14, 72 segments, material `floor`, part of the fitted landscape; day ground `#15803d` disc 650 (64) at y 0 and grid 500/50 lines `#22c55e` (centre lines) / `#166534` at y 0.04; night ground `#080d1f` disc 650 and grid 520/52 `#0ea5e9` / `#1e1b4b` at 0.04; lab grid 500/60 `#334155` / `#1e293b` at 0.02 (no disc); day/night/lab grounds and night stars centred on the world origin and not scaled (as the website). Eclipse: stars as points at `R = 600 * size` from the park centre in their directions, coloured `#8ab8ff` or `#ffd4ab` by `light[1] < .5`, only those whose website brightness `light[0] * smoothstep(.09, .33, y)` is above `.15`; the sun a sphere `#0a0921` of angular radius `.076` at `R` and three translucent discs facing the park, `#ff9a57`, radii 1.15/1.4/1.8 × the sun's. Cellular: cells as spheres at `R` (radius `R * cell radius`), tint quantised to 4 shades between `#52dfed` and `#b992ff`; the first 1500 particles as points.
- [ ] **Step 4: Run** `sh tests/run.sh landscape`, then the whole suite, and the lint. Expected: PASS, lint clean.
- [ ] **Step 5: Commit** `git add lib/landscape.tcl tests/t0/landscape.tcl pkgIndex.tcl && git commit -m "Landscape: the website's scenery in world space"`.

### Task 4: Scenery drawn in VMD, put back exactly

**Files:**
- Create: `P/lib/scenery.tcl`, `P/tests/t1/scenery.tcl`
- Modify: `P/lib/player.tcl` (far clip, fog density on camera), `P/foldpark.tcl` (`scenery` subcommand; `clear` and `Build` call scenery), `P/pkgIndex.tcl`, `P/tests/t1/command.tcl`

**Interfaces:**
- Consumes: `landscape::*` (Task 3), `scene::Molecule key name`, `player::on`, `player::status`, `track::to_angstrom`.
- Produces: `::foldpark::scenery::show name` (`FOLDPARK VALUE` for an unknown name; remembers the name; draws when a track is loaded; `show off` puts everything back and remembers `off`), `::foldpark::scenery::shown` → the name, `::foldpark::scenery::putback` (everything back, the molecule deleted; the name stays, so the next track redraws it), `::foldpark::scenery::reach` → Å (0 with none), `::foldpark::scenery::fog camera` (density for the camera's scale), `::foldpark::scenery::sky` → `panorama|gradient|flat|""` (the sky shown; `""` with none), `::foldpark::scenery::Panorama` (feature found, set once at load; tests may set it 0), `::foldpark::scenery::Pictures` (the pictures' directory, `P/scenery`; tests may point it elsewhere); `foldpark scenery ?name?` → the name; `foldpark clear` → `scenery::show off`; the variable `::foldpark::scenery::Name` (the window traces it).

- [ ] **Step 1: Failing tests** (t1 `scenery.tcl`, on 1MBN built as in `t1/player.tcl`): `scenery_draws` (`show reef`: a molecule named `FoldPark scenery` with ≥ 1,000 graphics objects; `display get depthcue` on, `cuemode` Exp2; `colorinfo category Display Background` is a borrowed id whose rgb is `#437e8e` within 1/255), `scenery_panorama` (skipped with a reason when the VMD has no `backgroundmode`: `show reef` → `sky` is `panorama`, `display get backgroundmode` panorama, `backgroundimage` is `Pictures/reef-panorama.jpg`, `backgroundrotation` follow, `backgroundyaw` 0; `show aurora` swaps the picture; `show day` → mode `gradient`, `sky` gradient), `scenery_panorama_fallback` (in every VMD: `Pictures` set to a missing directory, `show reef` → `sky` gradient, `display get backgroundgradient` on with the fixture's two colours, no error; likewise with `Panorama 0`), `scenery_flat_sky` (`show night`: gradient off, `sky` flat), `scenery_user_background_kept` (skipped without the feature: the user's `backgroundimage` of a test picture in `image` mode, `backgroundyaw 30`; `show nebula`, `show off` → their mode, picture and yaw back), `scenery_off_puts_back` (every kept value — Background/BackgroundTop/BackgroundBot names, gradient, the four background picture settings where the VMD has them, depthcue, cuemode, cuedensity, the 15 ids' rgb, `material list` — equal to before; the molecule gone; views unchanged), `scenery_switch_then_off_original`, `scenery_user_colour_kept`, `scenery_source_deleted`, `scenery_molecule_deleted` (then `foldpark scenery` → `off`), `scenery_before_build`, `scenery_refits_big_park` (the 20-copy 1MBN of `t0/track.tcl`: the reach grows, the ride's far clip after `board` is `1.1 * 0.18 * reach` within 1e-6), `scenery_fog_follows_camera` (cuedensity in Cockpit = `.00072/size * 1.65 / 0.18`; after `overview` it uses the source's scale), `scenery_clear` (`foldpark clear` puts everything back and `foldpark scenery` → `off`), `scenery_bad_name` (`foldpark scenery mars` → `FOLDPARK VALUE`, nothing changed), `scenery_no_bgerror`.
- [ ] **Step 2: Run** `VMD=… TIERS=t1 sh tests/run.sh scenery`. Expected: FAIL (package missing).
- [ ] **Step 3: Implement** `lib/scenery.tcl`: keep, on the first `show` of a non-`off` setting, `{Background, BackgroundTop, BackgroundBot colour names, backgroundgradient, the four background picture settings (when `Panorama`), depthcue, cuemode, cuedensity, the 15 ids' rgb}`; the sky as in Global Constraints (panorama when `Panorama` and the setting has a `picture`, else its gradient or flat colour; switching from a pictured setting to a plain one sets the mode back to the kept one before the gradient); a later `show` redraws without keeping again; `putback` restores them and deletes the material `FoldParkFloor` (added as a copy of `Transparent`, opacity 0.61 aurora / 0.70 reef). Colours: `landscape::colours` assigned to the borrowed ids in order (error `FOLDPARK STATE` if more than 15). Draw every item with `graphics` into the owned molecule (`scene::Molecule scenery "FoldPark scenery"`), converting points with `to_angstrom` and lengths ÷ `1.65`; lines `width 1`. Listen to the player (`player::on`, registered once when the package loads): `load` → redraw for the new park, `camera` → `fog`, `stop` with no track → `putback`. While drawn, listen to VMD's molecules as the player does (`vmdkit vmd listen`, let go in `putback`): the scenery molecule gone → `putback` and the name `off`. Player: `RideDisplay` far clip as in Global Constraints.
- [ ] **Step 4: Run** the t1 suites in VMD, then the whole suite, and the lint. Expected: PASS.
- [ ] **Step 5: Commit** `git add -A lib tests foldpark.tcl pkgIndex.tcl && git commit -m "Scenery drawn in VMD and put back exactly"`.

### Task 5: Pillars

**Files:**
- Modify: `P/lib/scene.tcl`, `P/foldpark.tcl`, `P/tests/t0/track.tcl` (or a new `tests/t0/pillars.tcl`), `P/tests/t1/scene.tcl`

**Interfaces:**
- Produces: `::foldpark::scene::pillar_sites track` → anchors in world space (pure: no VMD); `::foldpark::scene::pillars ?0|1?` (redraws the track's molecule with or without them; the variable `::foldpark::scene::Pillars`, traced by the window); `foldpark pillars ?on|off?`; `foldpark status` gains `pillars`, `scenery` and `sky` (`scenery::sky`).

- [ ] **Step 1: Failing tests**: t0 `pillars_step` (one site every `max(12, jsround(26/ds))` samples, anchor = point − normal × `0.42`), `pillars_height_bounds` (anchors below y 1.2 or above 95 skipped), `pillars_blocked` (a hand-made track with a lower segment within 2.2 m horizontally and 1.2 below: that site skipped; samples `|j−i| < 18` ignored, every 4th sample checked); t1 `scene_pillars_drawn` (on: per site a `gray` cylinder from y 0 to the anchor, radius `0.2/1.65` Å, and a `black` foot radius `0.725/1.65`, height `0.35/1.65`), `scene_pillars_off` (off: the track's graphics as before), `command_pillars`.
- [ ] **Step 2: Run**. Expected: FAIL.
- [ ] **Step 3: Implement** from `_buildSupportColumns` (W/src/coasterScene.js ~750–810).
- [ ] **Step 4: Run** the whole suite and the lint. Expected: PASS.
- [ ] **Step 5: Commit** `git commit -am "Pillars: the website's support columns"`.

### Task 6: The window: Scenery, Cruise, Pillars, keys

**Files:**
- Modify: `P/lib/gui.tcl`, `P/tests/t2/window.tcl`

**Interfaces:**
- Consumes: `foldpark scenery|cruise|pillars`, the player's `cruise` event, the traces on `::foldpark::scenery::Name` and `::foldpark::scene::Pillars` (removed in `Destroyed`).
- Produces: `S(scenery)` (readonly combobox, labels from `landscape::labels`, in the Ride part's first row after Camera), `S(cruise)` (checkbutton "Cruise" after the speed value), `S(pillars)` (checkbutton "Pillars" beside "Return to start"), keys as in Global Constraints, `S(v,folded)`.

- [ ] **Step 1: Failing tests** (t2, VMD-only checks skipped in Tk as now): `window_scenery_menu` (choosing "Twilight Reef" → `foldpark scenery` is `reef`; `foldpark scenery night` from the console → the menu shows "Bioluminescent Night"), `window_cruise_switch` (ticking it → `status cruise 1`; `foldpark cruise off` → unticked), `window_pillars_switch`, `window_keys_cameras` (`1`, `2`, `3` → cockpit, chase, overview, with the focus on a button), `window_key_cycle` (`c` three times from cockpit → chase, overview, cockpit), `window_key_fold` (`h`: the Track and Tour parts unmapped, the Ride part and status line shown; `h` again: all back), `window_close_scenery_stays` (closing the window leaves the scenery, as the track), `window_no_bgerror`. Raise `testkit done -min` by the number added.
- [ ] **Step 2: Run** `VMD=… TIERS=t2 sh tests/run.sh window`. Expected: FAIL.
- [ ] **Step 3: Implement**; tooltips on the three new controls (`vmdkit tip add … -prefix Fp`) naming their keys where they have one.
- [ ] **Step 4: Run** the whole suite with both runners and the lint. Expected: PASS.
- [ ] **Step 5: Commit** `git commit -am "Window: scenery, cruise, pillars, camera and fold keys"`.

### Task 7: Docs and a real ride

**Files:**
- Modify: `P/README.md` (Use: scenery, cruise, pillars, keys; "What differs from the website": the real panoramas need a VMD with background pictures (branch `feature/background-images` for now), two-colour skies otherwise, and pictures rendered to files show the panorama's average colour; borrowed colours), `P/docs/commands.md` (`scenery`, `cruise`, `pillars`, `status`), `P/CHANGELOG.md` (an "Unreleased" section)
- Create: `P/docs/gallery/scenery-<reef|night>.png`

- [ ] **Step 1:** Ride 1MBN in the `feature/background-images` VMD through the window with each of the nine settings (cockpit, a lap each, rendered from VMD's own loop as the earlier gallery); check: no background error, the frame time per tick under 30 ms with Reef (the largest), the three pictured skies shown as panoramas and turning with the cart, Off puts everything back (compare the kept values). Then once more in a VMD without background pictures (`/Applications/VMD2.app`, said so in the ledger): the three show their gradients.
- [ ] **Step 2:** Write the docs; commit `git add -A docs README.md CHANGELOG.md && git commit -m "Docs: scenery and ride controls"`.
