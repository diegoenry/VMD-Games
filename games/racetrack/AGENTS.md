# Working on RaceTrack

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game.

Race round a protein: its chain as a closed circuit, driven against the clock.
Shared code it uses: `shared/foldpark` (with FoldPark: its vectors, cars, chain reader and
`kit`, what both do alike around VMDKit) and `shared/hotkeys.tcl` (with Virus Assembler).

```
racetrack.tcl        the package and its commands (namespace ::racetrack)
pkgIndex.tcl         its packages, read by the repository's index
lib/                 its code
docs/commands.md     every command, a section each
docs/decisions/      the decisions, with their reasons
tests/               its suites: sh tests/run.sh racetrack, in the repository
tools/               its own tools
```
