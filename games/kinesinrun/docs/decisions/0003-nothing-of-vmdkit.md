# 0003 · Nothing of VMDKit

- **Date:** 2026-12-27
- **Status:** accepted (in the place of 0001)

Kinesin Run uses Tcl, Tk, VMD's own commands and the repository's shared code
(`shared/arcade`, `shared/hotkeys.tcl`), and nothing of VMDKit: the owner wants the games
to reuse as little of other software as they can.

What the kit did for it is now a few lines of `shared/arcade`:

- a line in VMD's console (`vmdgames::arcade::say`), in the place of `vmdkit log`;
- the records' file read and written, and its JSON, in the part `records`
  (`vmdkit files`, `vmdkit json`). The file is where it was, `~/.vmdkit/KinesinRun/records.json`
  (`VMDKIT_HOME` names another folder, as the tests do): nobody's records are lost. Only
  the folder's name is left of the kit;
- the panel is the part `panel`: Tk's own widgets in the look VMD's Tk has, a line at the
  foot, tips (`vmdkit window`, `theme`, `fonts`, `tip`). It makes and changes no style.

The suites still run in VMDKit's test harness, as every game's do (`tests/setup.tcl`):
that is the repository's, not the game's.
