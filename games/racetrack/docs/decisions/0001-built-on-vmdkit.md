# 0001 · Built on VMDKit 1.9.0

- **Date:** 2026-12-15
- **Status:** accepted (made with the folder by VMDKit's `tools/scaffold.tcl`)
- **Since 2026-12-18:** the copy of VMDKit is the repository's, one for all the games
  (the repository's `docs/decisions/0001`).
- **Since 2026-12-27:** the copy holds what the games use of the release, each file as
  released (the repository's `docs/decisions/0003`).

## What was decided

1. RaceTrack is built on VMDKit, release 1.9.0. It carries an exact copy in
   `vendor/vmdkit` (`VENDOR.json` names the release, the tag's commit and
   every file's SHA-256), declared in `pkgIndex.tcl`, and says when it loads
   which releases it takes: `vmdkit need RaceTrack 1.9` (VMDKit decision
   0002).
2. What more than one plugin needs is the kit's. A fault found in the kit
   is fixed in VMDKit, released, and copied again; RaceTrack never changes its
   copy.
3. Its licence is MIT, as all the owner's games (2026-12-16; BSD 3-Clause
   before). The kit's copy and the files from FoldPark keep their notices.

## Why

A plugin depends on one release of the kit; moving to a newer one is a
change of the plugin, made and tested on purpose (VMDKit decision 0002).
