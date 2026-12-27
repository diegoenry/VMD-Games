# 0003 · Of VMDKit, only what the games use

- **Date:** 2026-12-27
- **Status:** accepted by the owner ("Only copy what's needed. I don't want to
  redistribute the entire vmdkit with this app.")

## What was decided

1. `vendor/vmdkit` holds the part of the release that the games, their tests and their
   tools use: the packages and files `tools/kit_needs.txt` names, the kit's packages
   those require, the kit's base and index, and its licences. Of 1.9.0 that is 105 of
   160 files, 0.6 MB of 2.7. The analysis packages, the plots, the compiled
   accelerator's sources and the kit's changelog are not here.
2. A file is kept as the release has it, or not at all: 0001's "never edited" stands
   for each file. `VENDOR.json` lists the files kept, with the release's SHA-256 of
   each, so VMDKit's own check of the copy and its lint hold as before, and a later
   `tools/vendor.tcl copy` replaces the copy as it would a whole one.
3. `tclsh8.6 tools/kit.tcl trim` takes the rest out after a release was copied.
   `tools/kit.tcl check`, which `tests/t0/rules.tcl` runs, fails when a file is there
   that nothing uses, when one that is used is not, and when code names a package of
   the kit that was left out.
4. The kit's index is the release's, so it still declares the packages left out:
   requiring one fails, with the name of the file that is not there.

## What else was considered

- **An option of VMDKit's `tools/vendor.tcl copy`** that copies a part of a release:
  where this belongs, since any plugin could use it. VMDKit's repository was not on
  the computer this was made on. When the kit has it, `tools/kit.tcl` goes.
- **VMDKit installed beside the games**, not carried: two things to install, and a
  release to match by hand (VMDKit decision 0002).
- **A git submodule:** the whole kit again in every clone, and none in a download.

## What it does not change

The commits before this one hold the whole copy (0.75 MB, packed): a clone still has
it in its history.
