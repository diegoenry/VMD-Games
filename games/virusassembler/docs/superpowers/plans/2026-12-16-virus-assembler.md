# Virus Assembler Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (or superpowers:subagent-driven-development) to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A VMD plugin in which you build a virus shell from pieces of two to four capsomers, against the clock or calmly, on five real shells.

**Architecture:** The rules are pure Tcl (`level`, `pieces`, `game`, `players`, `view`): a game is a dict, every action returns a new one, so undo is keeping the old ones. Drawing (`scene`, `hud`) and time (`play`) sit on top and own everything that touches VMD. Levels are data files written by the game's own maker (`shell`, `tools/make_level.tcl`), which needs no VMD.

**Tech Stack:** Tcl 8.6 and 9, Tk, VMD 2.1 (Metal), VMDKit 1.9.0 vendored. Python 3 with numpy only to record the prototype.

**Spec:** `docs/superpowers/specs/2026-12-16-capsid-game-design.md` (approved), with its prototype `2026-12-16-capsid/prototype.py`.

## Global Constraints

- **Repository and branch.** `/Users/deb0054/work/vmd-plugin-projects/VMD-VirusAssembler`, branch `game`. Never commit on `main`. Never push.
- **Licence.** MIT. **Nothing of CageMatch**: its sources are not opened, called, adapted or copied, and no file it wrote is in this repository.
- **Names.** Package and command `virusassembler`, namespaces `::virusassembler::…`, title "Virus Assembler", host `VirusAssembler`, errors `{VIRUSASSEMBLER USAGE|VALUE|STATE}`.
- **Files.** Never run `rm`, `git rm` or `git clean`. Temporary files go in the session's scratchpad. Commits end with the attribution line the session gives.
- **VMDKit** 1.9.0; `vendor/vmdkit` is never edited. The lint finds nothing: `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` (no `?:` in expr on data; no procedure named like a Tcl, Tk or VMD command).
- **No `update`** anywhere (T-TK4).
- **The user's things are put back**: molecules, views, top molecule, display settings, the colour table, the 3D window's keys. `mol new` resets the view of every molecule loaded: keep the views and put them back round it.
- **The user's random numbers are theirs**: never `rand()` or `srand()`. The game has a generator of its own, in its state.
- **Tests never touch the user's files**: `VMDKIT_HOME` inside `tests/out`, in every script that loads the package.
- **The test VMD** is `/Users/deb0054/gitlab/VMD-2.0.1/worktrees/background/vmd/install/bin/vmd`, never another. Below, `VMD=…` means that path.
- **Every task ends with everything green and the lint at `findings=0`.**
- **Rules' numbers** (the prototype's, named as there): `BAG {2 3 3 4}`, `WEAK 1.5`, `SAVE 1`, `FELL 10`, `START 6`, `FLOOR 4`, `CLUMP 20`, offer at 16. A change goes in `CHANGELOG.md` with its reason and keeps the balance tests green.

## What was measured for this plan

| | |
|---|---|
| Rings from the distances between copies of one residue alone | the gap between "in the ring" and "out of it" is 4 to 19 times, on all six entries; the residue does not matter |
| Neighbours: the k nearest rings, k the ring's size | never one-sided; V − E + F = 2 on all six; the next ring is 1.5 times farther or more |
| HK97's two states | the same lattice and hand; chains pair A–A … G–G; each turns 17–36°, 3.4–4.3 Å left over |
| The nets, opened breadth first | no overlap on any level, the cone's 198 included. *So the cone shows its whole net, not two ends (a change from the design).* |
| The cone's file | 1.6 MB; unpacked, parsed and read in 0.25 s |
| Drawing | 3–5 ms a capsomer; hiding or showing one under 10 ms; the cone whole in 1.0 s |
| HK97 maturing, 104,000 α carbons as one surface | 28 ms a frame |
| The space bar in VMD's 3D window | a command on it never runs (a VMD bug). *So F docks too, there and in the game's window.* |

## Review Focus

1. **A level file that is not one of ours** (damaged, cut short, a huge number, a neighbour that does not exist, neighbours not mutual, text where numbers go): refused with its reason, nothing drawn, nothing evaluated. Test `level_refused` (Task 3).
2. **The game ending any way but `stop`** (window closed, a molecule of the game's or everything deleted, an error in a tick, `clear`, another level, RaceTrack or FoldPark started): keys, colours, display, views, top molecule back. Test `play_put_back_<how>` (Task 10).
3. **A key pressed while something is moving** (docking slide, fall, closing, maturing; a held key's repeats): no piece docked twice or lost, no step skipped in the state. Test `play_busy` (Task 10).
4. **Switching, undoing and falling together** (undo after a fall, undo to the switch, calm chosen while a piece trembles or at the moment of losing): shell, pieces and material add up after every step. Test `game_adds_up`, a thousand games of random actions (Task 5).
5. **The user's own molecules on screen, a window of another shape, another `display height` or `distance`**: theirs are hidden during play and shown again as they were; the HUD whole in its corners. Tests `scene_theirs_hidden` (Task 8), `hud_corners` (Task 9).

---

## File structure

| File | Responsibility |
|---|---|
| `virusassembler.tcl`, `pkgIndex.tcl` | the command and its subcommands |
| `lib/shell.tcl` | pure: entries read, rings, neighbours, normals, outlines, net, distinct chains, states paired |
| `lib/level.tcl` | pure: level files written, read, checked |
| `lib/pieces.tcl` | pure: the generator, `lay`, `cut`, `places`, `deal` |
| `lib/game.tcl` | pure: a game's state and what can be done to it |
| `lib/players.tcl` | pure: best, glance, anywhere; par |
| `lib/records.tcl` | records on disk |
| `lib/view.tcl` | pure: frames of sites, the camera, the cursor's moves, the piece's place |
| `lib/scene.tcl` | the molecules: shell, frame, cursor, piece, trembling and falling, loose protein, maturation |
| `lib/hud.tcl` | the text and the net on the screen |
| `lib/hotkeys.tcl` | the 3D window's keys taken and given back |
| `lib/play.tcl` | time: the clock, what moves, the display lent and put back, events |
| `lib/gui.tcl` | the window |
| `tools/make_level.tcl` | a level from an entry's file |
| `tools/record_prototype.py` | the prototype's games recorded for the tests |
| `levels/*.level` | the five levels |
| `tests/t0`, `t1`, `t2` | tclsh and VMD; VMD; windows |

---

### Task 1: The plugin, empty

**Files:** Create by `tools/scaffold.tcl plugin` of VMDKit (tag v1.9.0), moved round the `docs/` that is there: `virusassembler.tcl`, `pkgIndex.tcl`, `LICENSE` (MIT, the Virus Assembler authors), `README.md`, `CHANGELOG.md`, `vendor/vmdkit`, `VENDOR.json`, `tests/`. Modify: `tests/run.sh`, `tests/in_vmd.tcl`, `tests/in_tk.tcl`, `tests/setup.tcl` to RaceTrack's three tiers.

**Interfaces:**
- Produces: `package require virusassembler`; `virusassembler version` → `0.1.0`; `sh tests/run.sh ?suite …?`, `TIERS=…`, ending `ALL GREEN (n runs)` or `RED: …`.

- [ ] **Step 1:** Test `tests/t0/rules.tcl` (RaceTrack's, for this plugin): the kit's copy unchanged, lint empty, each command documented, version alike in three places, licence is MIT, and `no_cagematch`: no file in the repository outside `docs/superpowers` holds `cagematch` (any case).
- [ ] **Step 2:** Run `VMD=… sh tests/run.sh rules`. Expected: FAIL (no package).
- [ ] **Step 3:** Make the plugin. **Step 4:** Run. Expected: PASS in tclsh 8.6, 9 and VMD.
- [ ] **Step 5:** Commit "Virus Assembler: the plugin, empty".

### Task 2: A shell from its coordinates

**Files:** Create `lib/shell.tcl`, `tests/t0/shell.tcl`, `tests/data/3DKT_ca.pdb.gz` and `1CWP_ca.pdb.gz` (α carbons and the BIOMT lines of the entries, cut out by `tools/entry_ca.py`).

**Interfaces, in `::virusassembler::shell`:**
- `read file ?chains? ?progress?` → `{chains {name {resid {x y z} …} …} mats {12 numbers …}}`, from PDB or mmCIF, plain or gzipped; first model, first alternate.
- `copies entry` → `{xyz {copy → list of points} who {copy → {chain matrix}} resids {…}}`: chains at least half as long as the longest; the residues all of them have.
- `rings copies ?progress?` → list of rings, each a list of copies. For residues one in five: copies joined when closer than a cut; the cut that leaves groups of 5 and 6 only with the largest ratio between the nearest pair of different groups and the widest joint within one; refused under 1.5 with `{VIRUSASSEMBLER VALUE}` "no rings of five and six found".
- `lattice centres sizes` → `{nb {…} normals {…}}`: each ring's k nearest; refused unless mutual and V − E + F = 2; normals from the neighbours' polygon, pointing away from the centre of all; neighbours anticlockwise seen from outside, starting at the lowest number.
- `outline lattice centres` → for each capsomer a point for each pair of successive neighbours: the mean of the three centres, moved out along the mean normal by the sagitta so that it lies on the surface (mean height of the three).
- `net nb` → for each capsomer its flat polygon `{x y …}`, edge i facing neighbour i; opened breadth first from the root and turned (steps of 5°) so that nothing overlaps and the box is smallest for a width : height of 1.5 : 1.
- `distinct copies rings` → `{shapes {…} chains {{shape 12 numbers} …}}`: a copy within 1 Å rms of a stored shape after the best rigid move is that shape and its matrix; the move by the quaternion's largest eigenvector (Horn).
- `pair latticeA latticeB` → the map of capsomers keeping the hand, or an error; `tween shapeA shapeB matA matB steps` → the chain's points at each step, turned rigidly by the angle's share and bent by the rest.

- [ ] **Step 1: Failing tests.** `shell_t1_by_hand` (an icosahedron's 12 corners: 5 neighbours each, 30 edges, 20 faces), `shell_t3_by_hand` (its 12 corners and 20 face centres: 60 five–six edges and 30 six–six, checked by count), `shell_order` (turning about the normal from neighbour i to i+1 is always anticlockwise and adds up to 360°), `shell_mirror` (a mirrored lattice does not pair, a turned one does, 60 ways on an icosahedral shell), `shell_entry_3DKT` (12 rings of 5, 60 copies, 1 shape), `shell_entry_1CWP` (32: 12 and 20, 3 shapes), `shell_refused` (rings missing; a torus of hexagons: V − E + F = 0), `shell_net` (areas add up; every edge shared in the tree coincides; no overlap), `shell_tween` (step 0 and the last are the two states to 0.01 Å; every step's bond lengths within 8% of the states').
- [ ] **Step 2:** Run. Expected: FAIL. **Step 3:** Implement. **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit "A shell read from its coordinates: rings, neighbours, net".

### Task 3: Level files, and the five levels

**Files:** Create `lib/level.tcl`, `tools/make_level.tcl`, `levels/{1-encapsulin,2-ccmv,3-hepatitis-b,4-hk97,5-hiv}.level`, `docs/superpowers/specs/2026-12-16-capsid/lattices/*.txt`, `tests/t0/level.tcl`. Modify `docs/levels.md` (the file's format; how to make one).

**Interfaces, in `::virusassembler::level`:**
- A file is gzipped JSON, numbers in strings of tenths of an Å: `format "virus-assembler level"`, `version 1`, `name`, `title`, `T`, `entry`, `paper`, `about`, `pace`, `par`, `depth` (Å from a capsomer's centre to the point it turns about), `capsomers [{ring nb centre normal outline}]`, `net`, `open` (capsomers to build), `shapes`, `chains [capsomer shape 12 numbers]`, optional `then {entry paper name shapes chains}`.
- `write_level level file`; `load_level file` → the dict, with `n`, `nb`, `ring`, `centre`, `normal`, `outline`, `net`, `open`, `body`, `sha` (16 hex digits of the file's SHA-256), `file`; capsomers from 0. `points level capsomer` → its α carbons. `shipped` → the five files in order.
- `tools/make_level.tcl entry-file out-file -name … -title … -T … -entry … -paper … -about … -pace … ?-par n? ?-open "-400 250"? ?-depth d? ?-then file …?` in tclsh 8.6; prints what it found.

- [ ] **Step 1: Failing tests.** `level_round_trip`; `level_refused` for each: not gzip, gzip of junk, JSON of another kind, version 2, a ring of 4, a neighbour ≥ n, not mutual, not closed, coordinates with a word, a chain of a shape that is not there, `open` empty or repeated, pace ≤ 0, name with a newline, a file of 40 MB unpacked (refused before parsing); `level_shipped` (five, with 12/32/42/72/198 capsomers, 12 of ring 5 each, 70 open on the cone, names and papers not empty); `level_again`: the maker run on `3DKT_ca.pdb.gz` gives the shipped encapsulin, byte for byte after unpacking.
- [ ] **Step 2–4:** FAIL, implement, make the five levels from the entries downloaded from the PDB into the scratchpad, PASS. Write the lattices for the prototype from the levels and run `python3 prototype.py`: its table within 2 pieces and 5 points of the design's. (Compared with the old lattices in the scratchpad, as numbers: same neighbours. Done once, by hand; not a test.)
- [ ] **Step 5:** Commit "Five levels, and the tool that makes them".

### Task 4: Pieces

**Files:** Create `lib/pieces.tcl`, `tools/record_prototype.py`, `tests/fixtures/<entry>.json`, `tests/fixture.tcl`, `tests/t0/pieces.tcl`.

**Interfaces, in `::virusassembler::pieces`:**
- A piece: `{joins {{ring} {to edge ring} …} from {sites it was cut from} came {…}}`.
- `lay joins nb site spin free` → sites or `""`; `cut nb rng free shell size` → `{piece rng}`; `places joins nb free shell` → dict `{sorted sites} → {bonds n at {{site spin} …}}`; `deal nb rng free shell loose bag` → `{piece rng bag}`; `pick rng n` → `{0…n−1 rng}`; `seed` → a new seed from the clock.
- `free` and `shell` are dicts with a key for each site.

Fixtures, for each level two whole games of *glance* on the clock: at each step the piece's joins, every place with its bonds, the place docked, the time, what fell, what had come.

- [ ] **Step 1: Failing tests.** `pieces_by_hand` (on T = 1: a piece of two fits 30 ways on an empty shell, three in a triangle 20, three in a row 60 turns/2; on T = 3: a pentamer with a hexamer 60), `pieces_match_<entry>` (every place and its bonds as recorded), `pieces_round` (a piece turned by its first ring's size is where it was), `pieces_fit` (2,000 deals a level: each fits where it was cut from), `pieces_bag` (sizes in any eight: 2 2 3 3 3 3 4 4 while room is left), `pieces_rng` (`rand()` after a thousand picks gives what it would have).
- [ ] **Steps 2–5:** FAIL, implement, PASS, commit "Pieces cut from the gaps".

### Task 5: The game

**Files:** Create `lib/game.tcl`, `lib/players.tcl`, `tests/t0/game.tcl`, `tests/t0/balance.tcl`. Modify the five levels (par).

**Interfaces, in `::virusassembler::game`** (each takes and returns the state; a refused call is `{VIRUSASSEMBLER STATE}`):
- `start level mode seed` → state: `level mode seed rng bag free shell pieces {id sites …} weak {id n …} n fell hints came t piece coming over "" |closed|lost switched undo`.
- `tick g dt`; `dock g site spin`; `calm g`; `undo g`; `hint g` → state with `hinted {site spin}`; `again g`.
- `news g`: what the last call did, in order: `{docked sites} {fell sites …} {holds sites} {trembles sites} {swapped} {closed} {lost} {offer}`.
- Reading: `loose g`, `places_of g`, `here g site spin` → `{fits 0|1 sites … bonds b holds 0|1}`, `stands g` (the cursor's sites), `score g`, `medal level mode score`, `left g`.
- `players::choose g who` → `{site spin}`; `players::par level deals`.

Rules where the design leaves a choice: a piece dealt at the start of a turn, with what is loose then; a place "holds" when its bonds suffice, or fewer than three pieces would be on, or the shell closes.

- [ ] **Step 1: Failing tests.** `game_match_<entry>` (the recorded games replayed: places, falls, what had come, the end), `game_tremble` (by hand on T = 3: two weak, saved by a neighbour; not saved, falls at the next docking), `game_none_before_three`, `game_closed_never_falls`, `game_clock` (arrival at the pace, never under 4 loose, lost over 20, offer once at 16), `game_calm` (no time, never lost), `game_undo` (to the start; the same moves give the same pieces; hints stay), `game_switch` (shell, piece and count kept, all protein there, undo stops there, scored calm), `game_again` (the same deal), `game_adds_up` (1,000 games of random actions: free and shell part the open sites, every site in one piece, loose + built = come, never a dead end), `game_medals` (par × 6 and 12 seconds; +10% and +40% rounded up; a fall 10 s), `balance_<level>` for levels 2 to 5 with 40 deals: best < glance < anywhere in calm pieces; on the clock glance (7 s) loses less and wins at least as many medals as anywhere (4 s); level 1 never lost.
- [ ] **Steps 2–4:** FAIL, implement, PASS. `tools/make_level.tcl -par` from 200 deals of *best*: within 1 of 4, 12, 16, 27, 26.
- [ ] **Step 5:** Commit "The game: two modes, trembling, undo, medals".

### Task 6: Records

**Files:** Create `lib/records.tcl`, `tests/t0/records.tcl`.

**Interfaces, in `::virusassembler::records`:** `file_of sha`; `fetch sha` → `{clock {best s medal m n games} calm {best pieces medal m n games}}`; `improve records mode score medal` → `{records new}`; `keep sha records name` → 1, or 0 with one warning; `forget sha`. `<home>/VirusAssembler/records/<sha>.json`, whole or not at all, merged with what is there; a damaged one set aside, said once and truly.

- [ ] **Steps 1–5:** tests `records_round_trip`, `records_merge`, `records_damaged`, `records_damaged_readonly` (one warning, saying it could not be set aside), `records_readonly`; FAIL, implement, PASS, commit "Records kept between sessions".

### Task 7: Where things are

**Files:** Create `lib/view.tcl`, `tests/t0/view.tcl`.

**Interfaces, in `::virusassembler::view`** (matrices as nine numbers, row by row):
- `frame_of level site spin` → `{e1 e2 n centre}`, e1 toward the neighbour `spin`.
- `carry level from-site from-spin site spin ?out 0.0?` → the 12 numbers of the rigid move that puts a piece cut at the first place on the second, `out` Å off along the normal.
- `turned R level site` → the rotation nearest R that shows the site's axis 60° off the line of sight, to the right and level; `between R1 R2 u` (slerp).
- `focus level site` → the point looked at: `depth` under the site.
- `step level sites site R direction` → the next site: of `sites`, the nearest whose direction on the surface, seen on the screen, is within 60° of the key's, the angle counting double; when there is none, the next of `sites` in order. `kept_spin level site spin to ring` → the turn there that keeps the piece's direction.
- `matrices R focus scale shift` → VMD's four.

- [ ] **Step 1: Failing tests.** `view_angle` (60° ± 0.1 for every site of every level), `view_level` (the shortest turn: from a site to itself nothing moves), `view_carry` (the capsomers of a piece laid by `carry` fall on the sites `lay` gives, centres within 0.35 of the spacing, the first within 0.01 Å), `view_step` (right goes right on the screen; from every site of `stands`, the four keys reach all the others, on 50 positions a level), `view_spin` (moving there and back gives the spin back on levels 1 to 4).
- [ ] **Steps 2–5:** FAIL, implement, PASS, commit "Where the eye, the cursor and the piece are".

### Task 8: The scene

**Files:** Create `lib/scene.tcl`, `tests/t1/scene.tcl`.

**Interfaces, in `::virusassembler::scene`:** `open_level level ?progress?`, `shut`, `sync g` (shell, frame, loose protein as the state says), `cursor here`, `piece piece`, `seat R focus scale ?move12?` (every molecule's view; the piece's with its move), `shake u`, `fly u`, `hide_shell on`, `mature progress`, `mature_at u`, `mols`.

Molecules, owned by host `VirusAssembler`, left out of the top: *shell* (every open capsomer's α carbons, a hidden QuickSurf representation each, `2.6 1.1 2.2`; the cone's body one representation `4.0 1.0 4.0`), *weak* (the same again: what trembles or falls, moved as one by its matrix: shaken by turning ±0.4°, flying off by its scale), *frame* (outlines of empty sites as lines; the cursor's as cylinders: green, yellow, red), *piece* (four slots of α carbons), *loose* (a small ring of 5 or 6 beads for each loose capsomer, on a sphere round the shell, turned as one). Pentamers orange, hexamers blue, the piece lighter. Colours are VMD's 17–20, lent.

- [ ] **Step 1: Failing tests.** `scene_open` (one representation a capsomer, all hidden on levels 1 to 4; the body drawn on 5; 3 s and 12 s budgets), `scene_sync` (shown = docked and not trembling, the rest in *weak* or hidden, after docking, trembling, falling, undo, again), `scene_piece` (four slots, ring colours, its α carbons where `carry` puts them), `scene_cursor` (colours; as many edges as the sites' rings), `scene_theirs_hidden` (the user's molecules not drawn during play, drawn or not afterwards exactly as before, also one loaded meanwhile), `scene_shut` (only the user's things left, views and top as they were), `scene_times` (a docking's drawing ≤ 100 ms, a cursor move ≤ 20 ms on every level).
- [ ] **Steps 2–4:** FAIL, implement, PASS. **Step 5: Look** at snapshots of levels 1, 3, 5 in VMD with a window. **Step 6:** Commit "The shell, the piece, the frame".

### Task 9: On the screen

**Files:** Create `lib/hud.tcl`, `tests/t0/hud.tcl`, `tests/t1/hud.tcl`.

**Interfaces, in `::virusassembler::hud`:** `show level`, `hide`, `refresh status now`, `say text ?seconds?`, `mols`, pure `layout`, `net_points level box`, `clock_words`. Two molecules with a view of their own just behind the near clipping plane, fixed (`mol fix`). Top left, on a panel: level, mode, time or pieces, par; the loose gauge (clock), red from 16. Top right: the net, filling in orange and blue, the trembling yellow, the cursor outlined, the body grey; under it the next piece, flat. Bottom: this place in words ("8 bonds: holds", "2 bonds: will tremble", "does not fit") and the keys that matter now. In the middle: messages; at the end a card with the shell's name, T, capsomers, chains, score and medal.

- [ ] **Step 1: Failing tests.** `hud_corners` (three window shapes and another display height: nothing off the screen), `hud_panels` (all words on panels), `hud_net_<level>` (inside its box, as many cells as capsomers, colours as the state), `hud_words` (the three states of a place; time; the gauge), `hud_seen` (T2, pixels: the panel's black is there in front of the shell), `hud_time` (≤ 2 ms when nothing but the time changed).
- [ ] **Steps 2–5:** FAIL, implement, PASS, look, commit "The net, the gauge, the words".

### Task 10: Playing

**Files:** Create `lib/play.tcl`, `lib/hotkeys.tcl`, `tests/t1/play.tcl`, `tests/t1/hotkeys.tcl`, `tests/t1/command.tcl`. Modify `virusassembler.tcl`, `docs/commands.md`.

**Interfaces:**
- `::virusassembler::play`: `begin level mode ?seed?`, `stop`, `halt`, `go_on`, `again`, `act what ?arg?` (`left right up down`, `turn ±1`, `dock`, `calm`, `undo`, `hint`), `site n`, `status`, `step dt`, `on cmd`, `off token`; variable `Timer` (0: stepped by hand).
- What moves is a queue: dock slide 0.25 s, fall 0.6 s, view 0.25 s, closing 4 s, maturing 3 s. The state changes at once; the scene follows. A docking during a slide is refused silently; moves of the cursor are not.
- `status` → `{level mode state playing|paused|closed|lost time pieces hints fell loose left bonds fits holds site spin par score medal best …}`.
- Commands as the design's table, and `virusassembler play <file>`.
- Keys in the 3D window: arrows, `w a s d q e f t z h p r` and their capitals, Escape; each acts, and gives the game's window, when it is open, the keyboard.
- The sky: dark blue, as the mock-up; depth cueing off; perspective; all put back.

- [ ] **Step 1: Failing tests.** `play_whole` (*best* plays levels 1 to 4 to the end through the commands, both modes; the record is kept), `play_lost`, `play_switch`, `play_pause` (clock and shell hidden; nothing moves), `play_busy` (dock twice within a slide docks once; undo, calm, again, stop in the middle of each movement leave scene and state alike), `play_put_back_<how>` for stop, clear, another level, a tick that fails, a start that fails, each molecule deleted, all deleted, `hotkeys_round_trip`, and the command page's errors.
- [ ] **Steps 2–5:** FAIL, implement, PASS, commit "Play it: the clock, the keys, the commands".

### Task 11: Closing, and HK97 grown up

**Files:** Modify `lib/scene.tcl`, `lib/play.tcl`, `lib/hud.tcl`. Test `tests/t1/closing.tcl`.

The shell turns once (4 s). On HK97, 13 steps from prohead to head are worked out in a job from the first docking on (a chain of each kind by `shell::tween`, placed by the matrices), drawn as two surfaces `4.0 1.0 4.0`, played in 3 s, the eye going back so that it stays whole. Not ready: the closing waits for it, saying so.

- [ ] **Step 1: Failing tests.** `closing_turns` (one whole turn; the card), `mature_states` (first and last step are the two entries to 0.1 Å rms; radius 229 → 281 ± 3 Å), `mature_job` (VMD held ≤ 80 ms at a time, best of three; stopped by stop, again and another level), `mature_time` (≤ 60 ms a frame).
- [ ] **Steps 2–5:** FAIL, implement, PASS, look at three steps, commit "The shell closes, and HK97 matures".

### Task 12: The window

**Files:** Create `lib/gui.tcl`, `tests/t2/window.tcl`. Modify `docs/commands.md`.

Level and mode menus, Play/Pause, Calm, Undo, Hint, Start again, Stop; the board: for each level best and medal in both modes; the line of keys; a page on the shell (`about`, entry, paper) and "What is the game's, not nature's". Space or F docks; held keys repeat for the cursor and the turn, not for the rest; the menu entry Extensions › Visualization › Virus Assembler.

- [ ] **Steps 1–5:** tests `window_parts`, `window_plays`, `window_board`, `window_follows_console`, `window_keys` (each once; repeats as above; typing nowhere), `window_closed_mid_game` (all put back), `hud_seen`; FAIL, implement, PASS, look, commit "The window".

### Task 13: Played, measured, documented

- [ ] **Step 1: Budgets** (`tests/t1/budget.tcl`): a tick ≤ 6 ms, a docking ≤ 100 ms, a cursor move ≤ 20 ms, a level open in 3 s (the cone 12 s), opened again and cleared as fast, all five levels.
- [ ] **Step 2: Together** with RaceTrack and FoldPark in one VMD: each put back over the other.
- [ ] **Step 3: Play** every level at real speed in VMD with a window, a script pressing the keys; look at it; right what looks wrong, test first.
- [ ] **Step 4: Papers.** README (what it is, keys, rules, what is not nature's, gallery), CHANGELOG, `docs/commands.md`, `docs/levels.md`.
- [ ] **Step 5:** Everything green, lint empty. Commit "Virus Assembler 0.1.0: played, measured, documented".
