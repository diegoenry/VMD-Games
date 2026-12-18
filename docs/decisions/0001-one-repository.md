# 0001 · One repository for the games, and shared code once

- **Date:** 2026-12-18
- **Status:** accepted by the owner

## What was decided

1. The three games are in one repository, `games/<game>`, with their histories: the
   commits keep their IDs.
2. What they share is there once: VMDKit in `vendor/`, the rest in `shared/`. Nothing is
   copied into a game, so RaceTrack's `lib/fp` and the tool that made it are gone.
3. One line on `auto_path` loads them all. A game's folder alone no longer loads.
4. Each game keeps its package, commands, version and licence.
5. The games' overlays, windows and Virus Assembler's vectors stay apart: their files
   have the same names, and little of the same code.

## What else was considered

- **Standalone games with generated copies of the shared code:** each folder could be
  given out alone, but a copy can be out of date, which is what this ends.
- **A repository a game and one for the shared code:** versions to match across four
  repositories, for three games with one owner.
