# Working on VirusAssembler

For everyone who changes VirusAssembler: people and coding agents. Read this first.

## What it is

Build a virus shell from its own pieces, against the clock or calmly. It is built on VMDKit, release 1.9.0: what more than one plugin
needs is the kit's, not VirusAssembler's (VMDKit's `docs/plugins.md`).

```
virusassembler.tcl   the package and its commands
pkgIndex.tcl         its index; the copy of the kit declared
vendor/vmdkit/       the copy of VMDKit 1.9.0: never edited
docs/commands.md     every command, a section each
docs/decisions/      the decisions, with their reasons
tests/run.sh         the one entry point of the tests
tests/t0/            the suites
tools/               VirusAssembler's own tools (the kit's are in vendor/vmdkit/tools)
lint.allow           what the kit's lint finds that was looked at, and why it stays
```

## Rules that are never broken

1. **Commit and push only when the owner says so.**
2. **`vendor/` is never edited.** A fault in the kit is fixed in VMDKit,
   released, and copied again; `tests/t0/rules.tcl` fails when the copy
   was edited.
3. **Tests never touch the user's files**: `VMDKIT_HOME` is inside
   `tests/out` (`tests/setup.tcl`).
4. **Nothing of CageMatch** (GPL-3): its sources are not opened for this game, its
   code and files not used (`docs/decisions/0002`; a test looks for its name).
5. **A window never calls `update`** (VMDKit trap T-TK4), and leaves VMD's
   look as it is: VirusAssembler's styles and fonts have its own prefix (VMDKit
   decision 0004).

## How to

- **Run the tests:** `sh tests/run.sh`; it must end with `ALL GREEN`.
  Before a push, also in a clean Linux: `sh vendor/vmdkit/tools/ci.sh` (the
  committed tree, T0 in Debian's Tcl 8.6 and 9, in Apple's container; it
  must end `ci: passed`). A suite a clean Linux cannot run all of goes in
  `tests/ci_skips.txt` with the reason.
- **Add a command:** a procedure in `::virusassembler` (exported: a lower-case
  name), its section in `docs/commands.md` headed by the call
  (`` ## `virusassembler name args` ``), a test.
- **Lint:** `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` (the rules suite runs
  it too).
- **Move to a newer release of the kit:** in VMDKit's repository,
  `tclsh8.6 tools/vendor.tcl copy <this folder> -tag vX.Y.Z`; then the range
  in `vmdkit need` and the requires, after reading the kit's
  `CHANGELOG.md`; then the tests.

## Definition of done

All green in Tcl 8.6, Tcl 9 and VMD; every command documented; the
changelog says what changed; the lint finds nothing.
