# Changelog

Newest first.

## Unreleased

- **Changed** (2026-12-27): what Drug Invaders has too is in `shared/arcade`, once: the
  command's common subcommands (part `command`), the drive's screens, keys, controller and
  choices (`loop`), the sparks, rising words, shake and banner (`fx`). Nothing plays
  otherwise.
- **Changed** (2026-12-27): nothing of VMDKit is used any more (`shared/arcade` has what the
  game took from it).
- **Faster** in VMD (2026-12-27): the rules, the view and the gauges no longer call
  `lassign`, which VMD makes a script procedure ten times slower than Tcl's.

## 0.1.0 — not released

- A new game: a platformer in which a kinesin is small alone and big with its cargo.
- Long legs (an item, lost to a hit before the cargo is), ducking, crawling and sliding, a boost that burns ATP,
  and loops. The cargo is put down with C or B now: down ducks.
- Three more levels: Golgi heights (membranes, SNAREs), The proteasome (a boss), Catastrophe (a track that falls
  apart, taxol). A level is chosen at the title; finishing one opens the next. `kinesinquest play level`.
- Fifteen molecules are announced when first met, with a sourced sentence each.
- Level 1, First delivery: dynein, tau, lysosomes, crust, rides, a spring, three hidden cargoes.
