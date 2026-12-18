# FoldPark carts — design

Date: 2026-12-14. Owner's request: "Now work on the cart"; the design below
was proposed and approved ("follow your leans and continue").

## Intent

The plugin's cart is a placeholder (an orange capsule on four silver balls).
The website (`src/rideVehicles.js`, `createCartMesh`) rides five cars, built
from its own shapes, with a second car behind the first. The plugin is a
port: its cars should be the website's.

## Goals

- The five cars, the website's ids and names: `comet` Comet (the default),
  `pulse` Pulse, `nova` Nova, `jet` → `skylark` Skylark, `capsule` →
  `orbit` Orbit. The plugin uses the website's display names, lower case,
  as its names.
- Both cars: the lead car, and the second car (the website's `isLead =
  false`: scaled 0.865 along its length) behind it, shown on an open track
  only once the ride has left the start (`u > 0.8·duTrail`), always on a
  closed one.
- `foldpark cart ?name?` (FOLDPARK USAGE for an unknown name) returns or
  sets the car; `foldpark status` gains `cart`; the window gains a Cart menu
  in the Ride part, next to Scenery. The car is kept across builds.
- The cockpit camera rides in the lead car's seat, as on the website: the
  nose and lap bar in front of the eye.

## Non-goals

- No rider figure (the website has none), no lights (the website's
  headlight), no emissive paint: VMD has no emissive material.
- The thumbnails of the website's picker.

## Constraints

- Pure Tcl at run time; the website and `vendor/vmdkit` untouched.
- Ticks stay well under 30 ms: a car is a few thousand triangles, drawn
  once (on the first ride, on a new car), then moved each tick through its
  molecule's view matrices (VMD keeps only the translation of a center
  matrix: the turn goes into the rotate matrix, see below).
- Colours: VMD's named colours 0–16 and 27, the nearest to the website's
  (by RGB distance to VMD's default values), never 17–26 or 28–32 (lent to
  the scenery).
- Every change put back: the car molecules are owned and deleted on Clear,
  as the cart molecule is today.

## Approaches

1. **Draw once, move by the view (chosen).** Each car is a molecule of its
   own, its graphics in the car's frame (website units). Each tick sets its
   view to the source's composed with the car's frame: with VMD's order
   global·rotate·scale·center and a car at position p, turn Rc, size f, the
   car's matrices are global G, rotate R·Rc, scale S·f, center
   translate(Rcᵀ(p + c)/f) where R, S, G and translate(c) are the source's.
   Cost per tick: two `molinfo set`. Mouse moves stay consistent (VMD applies
   them on the left of every molecule's matrices).
2. **Redraw each tick** (today's cart): ~5,000 triangles per car every 30 ms
   in Tcl is 100+ ms per tick. Rejected.
3. **A simplified car** (cylinders and spheres only): cheap to redraw, not
   the website's cars. Rejected.

## Sizes (the builder's to settle; settled here)

The plugin's rails follow the website's PDB-space exporter (half gauge 0.52
Å for the website's 0.48), larger than the world scale (1/1.65 Å per website
unit) the cameras use. Hence:

- Chase and overview: the cars at the rails' size, f = 0.52/0.48 Å per
  website unit, so the wheels ride the rails; the second car TRAIL·f Å
  behind (2.85 website units at that size).
- Cockpit: the lead car at the world size, f = 1/1.65, so the seat, nose
  and lap bar sit where the website's camera sees them; the eye is the
  plugin's (the website's seat offset, at world size).

## Shapes

Ported from `rideVehicles.js` with three.js's generators: RoundedBoxGeometry
(segments 1), BoxGeometry, the website's `shell`, SphereGeometry (scaled
spheres and the half dome), TorusGeometry as triangles; the discs
(CylinderGeometry, 20 sides) as VMD's filled cylinders; the rails
(TubeGeometry on a centripetal Catmull–Rom curve) as cylinders and spheres
along the curve's points; Skylark's foils (ExtrudeGeometry) as prisms
without the 0.01 bevel. The second car's 0.865 scale moves its parts'
positions; its discs and rails stay round.

## Checks

A fixture written by the website's own `createCartMesh` (every part's
vertices, by finish, both cars, the five ids): per car and finish the
bounding box within 0.02 website units; the rounded box's and the shell's
vertices exactly (float32 tolerance). In VMD: the car drawn once (graphics
count unchanged across ticks), its placed matrices put a car point where
the track frame says, `cart` refused/kept/status, the colours the nearest
allowed names, the window's Cart menu.
