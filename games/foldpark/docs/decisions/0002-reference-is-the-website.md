# 0002 · The reference is the website's own code

- **Date:** 2026-12-14
- **Status:** accepted

## What was decided

1. FoldPark's track, ride, colours, contacts and tour are ports of the web
   app's JavaScript (`Foldpark/src`: `coasterMath.js`, `exporters.js`,
   `coasterScene.js`, `contactMapMath.js`, `tourStops.js`, `pdbParser.js`),
   and the web app is the reference: when the two disagree, the plugin is
   wrong. The web app is read, never changed.
2. The proof is a set of fixtures that the website's own code writes:
   `tools/reference_tracks.mjs` imports the website's modules with Node and
   three.js and writes `tests/fixtures/*.json` (parsed structures, curves,
   the geometric secondary structure, and twelve track cases: 1MBN chain A
   at smoothing 0, 0.62 and 1, and 1UBQ A, 1EMA A, 1AOI I at 0.62, each
   closed and open, with their physics runs) and `tests/data/*.pdb` (the
   website's own PDB files). The t0 suites compare the Tcl ports with them,
   number by number.
3. Where the website computes a value and drops it (`ctrlMeta`,
   `nProteinCtrl`, `liftUp`), the tool imports a temporary copy of the
   module that also returns it; the website's files are not touched.
4. The fixtures in this repository were written from the web app at commit
   `d5cfbe3` (2026-12-13).

## Remaking the fixtures after the website changes

```sh
cd /path/to/Foldpark && npm ci                       # once: three.js
cd /path/to/VMD-FoldPark
node tools/reference_tracks.mjs --web /path/to/Foldpark
sh tests/run.sh                                      # the ports against the new fixtures
```

Then read what changed (`git diff --stat tests/fixtures tests/data`): a
suite that fails now names the port to bring up to date. A patch target the
tool no longer finds once in a module stops the tool with its name: the
website's code moved, and the tool's patch moves with it. Write the new
website commit in point 4.

## Why

The track's shape is the point of FoldPark: a ride in VMD that differs from
the website's would be a different ride. Checking the ports against values
the website itself computes, rather than against numbers copied by hand,
keeps the two the same, and says which port to change when the website
does.
