# 0002 · Arcade parts, placed in each game's namespace

- **Date:** 2026-12-22
- **Status:** accepted

Kinesin Run and Odyssey have a clock, a screen, sound, sparks, records, a replay, a stage
and keys that work alike. They are in `shared/arcade`, once.

`::vmdgames::arcade::use <part> <namespace> {SETTINGS}` evaluates a part's body in the
game's namespace: its procedures and its state are the game's, and two games never see each
other's. A setting left out, or one the part does not have, is an error by name.

(2026-12-27: Drug Invaders and Kinesin Quest, played in a window of their own, have parts
too, and all four games the part `command`. `AGENTS.md` says which game has which.)

- **A copy in each game** would be out of date sooner or later (0001).
- **Procedures that are given their state** at each call would keep 0001's words more
  exactly, but every call of both games would have to change.
