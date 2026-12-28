# Working on the VMD games

For everyone who changes a game: people and coding agents. Read this first, then the
game's own `AGENTS.md`. `README.md` says what is where.

## Where code goes

- What one game needs is in its folder.
- What two games need is in `shared/`, once, with its package in `shared/pkgIndex.tcl`.
  It is never copied into a game. It keeps no state of a game: a shared procedure
  returns what it took, and the game keeps it. (`shared/hotkeys.tcl` keeps one thing:
  for each key of the 3D window, the games holding it, in order, so that games open
  together give the keys back in any order.) (The parts of `shared/arcade` are placed
  in a game's own namespace, where their state is: `docs/decisions/0002`.)
- What any VMD plugin needs belongs in VMDKit.
- `shared/foldpark` keeps FoldPark's names (`foldpark::vec`, `curve`, `carts`,
  `chain`). RaceTrack uses them too: run both games' tests after a change there.
- `shared/arcade` is Kinesin Run's and Odyssey's; Drug Invaders uses its `records`, `sound`
  and `pad`, and Kinesin Quest these and `canvas`, `loop` and `window`: the same holds for it.

## Rules that are never broken

1. **Commit and push only when the owner says so.**
2. **No file of `vendor/` is edited**, and it holds only what the games use of the kit
   (`tools/kit_needs.txt`, `docs/decisions/0003`). A fault in the kit is fixed in VMDKit,
   released, and copied again; `tests/t0/rules.tcl` fails when a file of the copy was
   edited, and when one is there that nothing uses.
3. **Tests never touch the user's files**: `VMDKIT_HOME` is inside `tests/out`
   (`tests/setup.tcl`).
4. **A window never calls `update`** (VMDKit trap T-TK4), and leaves VMD's look as it
   is: each game's styles and fonts have its own prefix (VMDKit decision 0004).

## How to

- **Run the tests:** `sh tests/run.sh`; it must end with `ALL GREEN`. A game, or suites
  of it: `sh tests/run.sh racetrack hud`. Before a push, also in a clean Linux:
  `sh vendor/vmdkit/tools/ci.sh` (the committed tree, T0 in Debian's Tcl 8.6 and 9, in
  Apple's container; it must end `ci: passed`). A suite a clean Linux cannot run all of
  goes in `tests/ci_skips.txt`, as `<game>_<suite>`, with the reason.
- **Time is measured** by some suites (frames, builds): on a busy computer they fail
  for that alone. Run them again with nothing else going on.
- **Add a command:** a procedure in the game's namespace (exported: a lower-case name),
  its section in the game's `docs/commands.md` headed by the call
  (`` ## `racetrack name args` ``), a test.
- **Add a game:** its folder in `games/` with a `pkgIndex.tcl`, a line in the
  repository's `pkgIndex.tcl`, its name in `tests/run.sh` and `tests/t0/rules.tcl`, and
  `tests/setup.tcl` as the other games have it.
- **Lint:** `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` (the rules suite runs it too).
- **Move to a newer release of the kit:** in VMDKit's repository,
  `tclsh8.6 tools/vendor.tcl copy <this folder> -tag vX.Y.Z`; here,
  `tclsh8.6 tools/kit.tcl trim`, which takes out what the games do not use; then the
  range in each game's `vmdkit need` and the requires, after reading the kit's
  `CHANGELOG.md` (in its repository: the copy has none); then the tests of all the games.
- **Use a package of the kit that is not in the copy:** its name in
  `tools/kit_needs.txt`, with who uses it; then the release copied again and trimmed, as
  above, with the tag the copy has.

## Definition of done

All green in Tcl 8.6, Tcl 9 and VMD; every command documented; the game's changelog
says what changed; the lint finds nothing.
