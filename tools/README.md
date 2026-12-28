# The repository's tools

`kit.tcl` keeps in `vendor/vmdkit` the part of VMDKit the games use, which
`kit_needs.txt` names: `tclsh8.6 tools/kit.tcl trim` after a release was copied,
`tclsh8.6 tools/kit.tcl check` for what is wrong (`docs/decisions/0003`).

Each game's own scripts are in `games/<game>/tools`. VMDKit's are in
`vendor/vmdkit/tools`: `lint.tcl` (the rules for plugins), `ci.sh` (the tests in a
clean Linux); its others are not carried.
