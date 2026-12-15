# FoldPark carts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** The website's five cars, lead and second car, drawn once and moved by their molecules' views.

**Architecture:** `lib/carts.tcl` (pure: the cars' parts in website units, ported from rideVehicles.js and three.js's generators) → `lib/scene.tcl` (two owned car molecules, drawn once, placed each tick by view matrices) → `lib/player.tcl` (where and how big) → `foldpark cart`, the window's Cart menu.

**Tech Stack:** Tcl 8.6/9, VMD 2.1, VMDKit 1.9.0; Node 22 + three 0.187 for the fixture only.

**Spec:** docs/superpowers/specs/2026-12-14-foldpark-carts-design.md

## Global Constraints

- Pure Tcl at run time; `vendor/vmdkit` and the website never edited; never `rm`.
- Errors `{FOLDPARK USAGE|VALUE|STATE}`; lint clean (`tclsh8.6 vendor/vmdkit/tools/lint.tcl .`).
- Colours only VMD ids 0–16 and 27.
- A tick never draws a car (graphics only on a new car or first show).
- Every Tcl file's header names FoldPark and three.js where it ports them.

## Review Focus

1. Changing the car mid-ride: the new car is drawn and placed at once, the old one gone.
2. `foldpark clear` / deleting the source mid-ride: both car molecules gone, views put back.
3. The user's own view camera ("overview") while riding: the cars follow the user's mouse moves.
4. Open track at the start: the second car hidden until u > 0.8·duTrail.
5. A rebuild with a different track: the cars keep the chosen car, no extra molecules.

---

### Task 1: Fixture
**Files:** Create `tools/reference_carts.mjs`, `tests/fixtures/carts.json`.
- [ ] Write the tool: patched copy of rideVehicles.js (three and addon imports to absolute URLs; `add` records finish name and final positions); writes, per website id and lead/second: per finish bbox and vertex count; plus `roundedBox` (1.14, 0.15, 2.12, r 0.07) and `hood` shell raw positions.
- [ ] Run with Node 22; commit.

### Task 2: lib/carts.tcl
**Interfaces — Produces:** `carts::names` → {comet pulse nova skylark orbit}; `carts::label name`; `carts::web name` (website id); `carts::parts name lead` → list of `{finish tri {v1 v2 v3} {n1 n2 n3}}`, `{finish cyl a b r}`, `{finish sph c r}` in website units; `carts::colors name` → dict finish → VMD colour name; `carts::rounded_box w h d r` and `carts::shell sections` (triangles).
- [ ] t0 tests `tests/t0/carts.tcl`: rounded box and hood vertices vs fixture (1e-6); per car/lead/finish bbox within 0.02; names; colours only allowed ids' names.
- [ ] Implement; t0 green in tclsh 8.6 and 9; commit.

### Task 3: Drawing and placing; `foldpark cart`
**Interfaces — Produces:** `scene::cars name` (draws both car molecules once), `scene::place which frame factor` / `scene::hide`, `player::car ?name?`; `foldpark cart ?name?`; status `cart`.
- [ ] t1 tests: graphics count unchanged after 20 ticks; a car point maps through the placed matrices to the frame's world point (chase and cockpit sizes); `cart` refused/kept across builds/status; clear removes both molecules; car change mid-ride; second car hidden at the start of an open track; colours.
- [ ] Implement (player Apply places lead and second car for every camera; cockpit size 1/1.65, else 0.52/0.48); docs/commands.md `cart`; commit.

### Task 4: Window, docs, real ride
- [ ] Cart menu next to Scenery (t2 check); README, CHANGELOG; gallery picture `docs/gallery/cart-comet.png`; ride each car in the branch VMD (ticks, look); commit; full suite.
