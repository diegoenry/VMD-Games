# Working on FoldPark

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game.

FoldPark in VMD: ride a protein's chain, or a chromosome, as a roller coaster.
Its vectors, curves, cars and chain reader are in `shared/foldpark`, which RaceTrack uses
too; their tests are here.

```
foldpark.tcl         the package and its commands (namespace ::foldpark)
pkgIndex.tcl         its packages, read by the repository's index
lib/                 its code
                     (chromosome.tcl: .ndb files and bead molecules; the rest
                     asks a chain's isChromosome)
docs/commands.md     every command, a section each
docs/decisions/      the decisions, with their reasons
tests/               its suites: sh tests/run.sh foldpark, in the repository
tools/               its own tools
```
