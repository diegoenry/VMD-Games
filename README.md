# FoldPark

FoldPark in VMD: ride a protein's chain as a roller coaster.

[FoldPark](https://contessotolab.org/foldpark/) turns a protein backbone into a
roller coaster you can ride. This plugin runs it inside VMD, on any protein or
nucleic-acid chain you have loaded: it builds the same track as the website,
draws it over your structure, and rides it from the front seat, behind the cart
or from your own view, with the contact map and guided stops. Status: in
development (0.1.0); chromosome rides are planned for a later version.

A VMD plugin built on VMDKit: it carries an exact copy of VMDKit 1.9.0 in
`vendor/vmdkit` (`VENDOR.json` names the release, its commit and every
file's SHA-256).

## Install

Put FoldPark's folder itself on Tcl's `auto_path`, then load it. In
`~/.vmdrc`:

```tcl
lappend auto_path /path/to/FoldPark
package require foldpark
```

(Its own folder, not the one above it: a folder above that also holds
VMDKit, or another plugin, would give Tcl their copies of the kit too.)

## Use

In VMD's console: `foldpark version`. `docs/commands.md` describes every
command.

## Tests

```sh
sh tests/run.sh                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`). The licence
is BSD 3-Clause (`LICENSE`).
