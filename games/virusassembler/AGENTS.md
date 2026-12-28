# Working on Virus Assembler

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game.

Build a virus shell from its own pieces, against the clock or calmly.
Shared code it uses: `shared/hotkeys.tcl` (with RaceTrack, Kinesin Run and Odyssey) and
`shared/vec.tcl` (every game's): `lib/vec.tcl` has the rigid moves, which are its own.

```
virusassembler.tcl   the package and its commands (namespace ::virusassembler)
pkgIndex.tcl         its packages, read by the repository's index
lib/                 its code
docs/commands.md     every command, a section each
docs/decisions/      the decisions, with their reasons
tests/               its suites: sh tests/run.sh virusassembler, in the repository
tools/               its own tools
```

## A rule of this game

**Nothing of CageMatch** (GPL-3): its sources are not opened for this game, its
code and files not used (`docs/decisions/0002`; a test looks for its name).
