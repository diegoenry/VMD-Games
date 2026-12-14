# FoldPark scenery and ride controls — design

Date: 2026-12-14. Approved by the owner ("proceed") as proposed in the
conversation; this writes that proposal down. It extends
`2026-12-14-foldpark-vmd-design.md`, where scenery was a non-goal.

## Intent

The owner rode myoglobin in VMD and found it fun; they want it to feel like
the website's ride: the website's scenery around the track, and the ride
controls the website has and the FoldPark window lacks. "Controllers" was
read as controls and keys in the window; physical controllers (gamepad, 3D
mouse) are not part of this.

## Goals

1. **Scenery.** A *Scenery* menu in the FoldPark window and the console
   command `foldpark scenery ?name?`, with *Off* and the website's nine
   settings, named and ordered as its Environment menu (index.html,
   `theme-select`): Cellular Drift (`cellular`), Solar Eclipse (`eclipse`),
   Aurora Fjord (`aurora`), Twilight Reef (`reef`), Nebula Observatory
   (`nebula`), Bioluminescent Night (`night`), Black studio (`black`), Sunny
   Theme Park (`day`), Clean Lab (`lab`). With no name, the command returns
   the setting shown.
2. Each setting draws, from the website's code (scenery.js,
   solarEclipse.js, cellularDrift.js, coasterScene.js `_buildEnvironment`):
   - **Sky:** VMD's background. Flat, or a gradient (`display
     backgroundgradient`) where the website has a sky that is not flat:
     Aurora, Reef and Nebula take their two colours from their panorama
     pictures (the average of the top band and of the horizon band, measured
     once by the fixture tool from `public/scenery/*-panorama.webp` and
     written down with where they came from); Day from `#7dd3fc` to its fog
     `#bae6fd`; Eclipse from `#0a0921` to its fog `#231526`; Cellular from
     `#080d27` to its fog `#191642`. Night (`#050816`), Lab (`#0f172a`) and
     Black (`#000000`) are flat.
   - **Fog:** VMD's depth cueing, Exp2, which fades to VMD's background
     colour: that colour is the website's fog colour (the horizon), and the
     density is the website's `FogExp2` density divided by the park's size
     (`.00072/size` for Aurora, Reef, Nebula; `.00057/size` Eclipse;
     `.00065/size` Cellular; `.0018` Day, `.0015` Lab, `.0019` Night; Black
     none), converted to VMD's units by the view's scale.
   - **Ground:** the website's floor disc (radius 600, world y −0.14) in its
     base colour for Aurora (`#254755`) and Reef (`#748779`), translucent;
     Day's green disc (`#15803d`) and grid (500, 50 divisions, `#22c55e` /
     `#166534`); Night's dark disc (`#080d1f`) and neon grid (520, 52,
     `#0ea5e9` / `#1e1b4b`); Lab's grid only (500, 60, `#334155` /
     `#1e293b`). Nebula, Black, Eclipse and Cellular have no ground. The
     website's wave patterns on the Aurora and Reef floors are not drawn.
   - **Distant shapes**, with the website's seeded random numbers
     (`seededRandom`, seeds 29352, 48253, 9385) so that they stand where the
     website puts them: Aurora's 18 islands, Reef's 16 coral patches with
     their branching sprigs, Nebula's three orbital instruments (rings,
     spokes, hubs, crates), in the website's colours.
   - **Stars and suspended things:** Night's 1,400 stars on a dome 420–600
     out; Eclipse's 3,300 stars, its sun (the website's direction, the wide
     composition) as a dark disc with an orange glow; Cellular's 97 cells as
     translucent spheres and a share of its particles as points, cyan to
     violet. The website's Night stars use unseeded random numbers; here
     they are seeded, so a picture can be made again.
   - The website's lights are not copied: VMD's lights have no colour.
3. **Placement** as the website's `fitScenery`: the landscape scaled by
   `size = max(1, parkRadius / 60)` and centred under the park, where
   `parkRadius` is 0.65 × the largest side of the track points' box and the
   centre that box's centre, in the track's world space, then drawn in the
   structure's Ångström space (`track::to_angstrom`), like the track.
   Building another track refits the scenery.
4. **Put back exactly.** The scenery lives in a molecule FoldPark owns
   ("FoldPark scenery"). Everything else it changes — the background
   colour, the gradient switch and its two colours, depth cueing (on/off,
   mode, density), the colours it borrows — is kept when a setting is first
   chosen and put back exactly by *Off*, by `foldpark clear`, and when the
   scenery's molecule is deleted.
5. **Controls** in the window, each also a console command:
   - **Cruise**: a switch beside Speed for the website's constant-speed
     ride (`physicsMode 'constant'` in `stepCoasterPhysics`,
     coasterMath.js), checked against the website by the fixture tool;
     `foldpark cruise ?on|off?`.
   - **Keys**: 1, 2, 3 for Cockpit, Chase and Overview; C cycles Cockpit →
     Chase → Overview → Cockpit (the website's order, with Overview where it
     has Orbit); H folds the window down to the ride bar and back. Like
     Space, they work whatever control has the keyboard, in the FoldPark
     window (not in VMD's 3D window, whose keys are VMD's own).
   - **Pillars**: a switch, off by default, drawing the website's support
     columns (`_buildSupportColumns`: every `max(12, round(26/ds))`
     samples, from under the rail to the ground, skipped where another part
     of the track is below) in the track's molecule; `foldpark pillars
     ?on|off?`.

## Non-goals

- The five cart models (a later step), audio, VR, look-around by phone
  motion, share links.
- The panorama pictures themselves, and the animated sky shaders. VMD has
  no way to show a picture behind the scene; a proposal to VMD's developers
  for that is a separate document.
- Physical controllers.

## Anti-goals

- A user's display, colours or representations left changed after Off or
  `foldpark clear`.
- A ride that stutters: the scenery is drawn once per setting and track, not
  per tick, and stays under 20,000 graphics objects.
- Scenery that hides the structure or the track: it is all outside the park
  or below it.

## Constraints

- Pure Tcl at run time, on VMDKit 1.9.0; `vendor/vmdkit` is not edited.
  The website's code is the reference and is not changed.
- Colours: VMD's 33 named colours cannot show the website's, and the
  colour-scale ids (33–1056) are the track's value modes. The scenery
  borrows named ids 17–26 and 28–32 (the numbered shades: yellow2 to
  violet2, magenta2 to orange3), which the track does not use, and sets
  them with `color change rgb` (measured in VMD 2.1a1: any id 0–1056 can be
  changed). Cost, accepted: while scenery is on, the user's representations
  coloured by a method that cycles through those ids (Chain, ResID,
  Segname…) show the scenery's shades for them.
- VMD fades everything in the scene with depth cueing, so nothing can sit
  "at infinity" outside the fog: the website's sky things (Eclipse's stars
  and sun, Cellular's cells) are placed on a sphere at the horizon's distance
  (600 × size) and are dimmed by the fog as the website's are not. The
  ride's far clip grows to reach the scenery. In the Overview camera the
  user's own clipping planes stay, and may cut distant scenery.
- Tests: t0 for the geometry (positions against values the fixture tool
  writes from the website's code), t1 for what is drawn and put back in VMD,
  t2 for the window's menu, switches and keys; every suite green in VMD
  2.1a1, Tcl 8.6 and 9.1, the lint clean.

## Approaches

- **A. Shapes, gradient and fog drawn in VMD** — chosen. Everything the
  website builds from shapes VMD can draw; the pictures become two-colour
  gradients.
- **B. A coarse coloured dome showing each panorama** (a sphere of
  triangles whose corners take the picture's colours) — declined: VMD's fog
  would fade a dome at that distance to the background colour, and it would
  borrow dozens of VMD's colours.
- **C. A picture behind the scene in VMD itself** — needs a change to VMD;
  written up separately as a proposal for VMD's developers.

## Left to the builder

The number of points drawn for Cellular's particles, the glow of the
Eclipse sun, the translucent material of the floors (a material FoldPark
adds and deletes), the conversion of fog density to VMD's units, and the
pillar's radius (from coasterScene.js). The pillars use VMD's own `gray`
and `black`, not the website's slate, so that they borrow no colours.
