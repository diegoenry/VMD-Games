# Working on FoldPark

Read the repository's `AGENTS.md` first (two folders up): the rules, the tests and how
to do things are the same for every game.

FoldPark in VMD: ride a protein's chain, or a chromosome, as a roller coaster.
Its vectors, curves, cars and chain reader are in `shared/foldpark`, which RaceTrack uses
too, with `kit` (what both do alike around VMDKit); their tests are here. The plain
arithmetic of vectors is everybody's, `shared/vec.tcl`.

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

- VMD's `lassign` is a script procedure (1 to 5 µs a call): none in `shared/foldpark`, the
  track, the ride or the player (`tests/t0/rules.tcl`), nor in a loop of a build. Instead
  `foreach {x y z} $v break` where the list is never empty (an empty one leaves the
  variables as they were), `lindex` where it may be.
- A tick of the ride asks little of VMD and of the kit (`tests/t1/player.tcl` counts): the
  player keeps the track's sample at the cart's place (`player::sample_at`), the scene its
  own molecules (`scene::Owned`).
