# 0002 · Nothing of CageMatch

- **Date:** 2026-12-16
- **Status:** decided by the owner

## What was decided

Virus Assembler contains, calls and adapts nothing of CageMatch, which is
GPL-3. The game is MIT.

1. The level maker (`tools/make_level.tcl`, `lib/shell.tcl`) finds rings,
   neighbours and nets from the coordinates with geometry written for this
   game. CageMatch's sources are not opened while working on it.
2. No file CageMatch wrote is in this repository. The design's rules were
   first tried on lattices exported with it; those were replaced by this
   game's own before the first code, and compared with them as numbers once.
3. `tests/t0/rules.tcl` (`no_cagematch`) fails when a file of the game names
   it.

## Why

The owner licenses all the games under MIT, and code or adaptations of a
GPL-3 program could not be given out that way.
