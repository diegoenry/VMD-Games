# Make a new node's folder that keeps the node contract from the start:
# its spec, its code, its sample and the output it gives, its example, a
# test of known answers and its page. Then write the node's own
# computation, its sample, its tests, and check it (docs/nodes.md).
# Or a new plugin's folder (docs/plugins.md): the layout every project has,
# a package with its first command and its page, its tests, and a copy of
# a release of the kit, all of it passing its tests and the kit's lint.
#
#   tclsh8.6 tools/scaffold.tcl node <name> ?-in folder? ?-kind measure|table? ?-title "Title"?
#   tclsh8.6 tools/scaffold.tcl plugin <Name> ?-in folder? ?-title "What it does."? ?-tag vX.Y.Z?
#
# -kind measure (the default): atoms in, a table per frame out (the centre
# of the atoms: replace it); -kind table: a table in, a table out (a column
# scaled by a factor: replace it). The folder is <in>/<name>; nothing is
# written over: a folder that is there is refused. It runs in plain Tcl;
# check a measure node in VMD:
#
#   vmd -dispdev text -startup /dev/null -e tools/check_node.tcl -args <in>/<name> < /dev/null
#
# A plugin is <in>/<Name>, its package and command the name in lower case;
# its copy of the kit is made from the tag (by default this kit's version:
# the release must be tagged), as tools/vendor.tcl makes it. Nothing is
# written over, and a plugin is made whole or not at all.

namespace eval ::scaffold {
    variable root ""
    if {[info exists ::env(VMDKIT_ROOT)] && $::env(VMDKIT_ROOT) ne ""} {
        set root [file normalize $::env(VMDKIT_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
}

# The files of a measure node: name -> text (NAME and TITLE filled).
proc ::scaffold::measure_files {} {
    dict create \
        node.spec {# NAME: what it measures. docs/nodes.md says what each statement means.

name NAME
title "TITLE"
category measure
version 1
help {The centre of the atoms at each frame (Å), the atoms weighed equally.
    (Made by tools/scaffold.tcl: say here what the node measures, in what
    units, and what it needs.)}
task structure
in sel sel "Atoms"
out table table "Centre per frame" {frame {x unit Å} {y unit Å} {z unit Å}}
frames
} \
        node.tcl {# NAME: the centre of the atoms at each frame, the atoms weighed equally.
# (Made by tools/scaffold.tcl: write the node's own computation in run.)

package require vmdkit::table KITMINOR

proc run {ctx P in} {
    set v [dict get $in sel]
    set S [atoms $v]
    need_atoms $S "the selection"
    set frames [frames $ctx [molid $v]]
    set n [$S num]
    set rows {}
    set i 0
    foreach f $frames {
        $S frame $f
        set x 0.0; set y 0.0; set z 0.0
        foreach p [$S get {x y z}] {
            lassign $p a b c
            set x [expr {$x + $a}]; set y [expr {$y + $b}]; set z [expr {$z + $c}]
        }
        lappend rows [list $f [expr {$x / $n}] [expr {$y / $n}] [expr {$z / $n}]]
        tick [incr i] [llength $frames]
    }
    dict create table [vmdkit table from_rows {frame x y z} $rows]
}
} \
        sample/sample.spec {# The sample: four atoms at the corners of a square, over three frames
# (tools/scaffold.tcl wrote square.pdb: replace it with the node's own).
molecule square square.pdb
atoms sel square all
expect table expected/table.csv
} \
        sample/square.pdb {MODEL        1
ATOM      1  CA  ALA A   1       0.000   0.000   0.000  1.00  0.00           C
ATOM      2  CA  ALA A   2       2.000   0.000   0.000  1.00  0.00           C
ATOM      3  CA  ALA A   3       2.000   2.000   0.000  1.00  0.00           C
ATOM      4  CA  ALA A   4       0.000   2.000   0.000  1.00  0.00           C
ENDMDL
MODEL        2
ATOM      1  CA  ALA A   1       1.000   0.000   0.000  1.00  0.00           C
ATOM      2  CA  ALA A   2       3.000   0.000   0.000  1.00  0.00           C
ATOM      3  CA  ALA A   3       3.000   2.000   0.000  1.00  0.00           C
ATOM      4  CA  ALA A   4       1.000   2.000   0.000  1.00  0.00           C
ENDMDL
MODEL        3
ATOM      1  CA  ALA A   1       1.000   0.000   0.500  1.00  0.00           C
ATOM      2  CA  ALA A   2       3.000   0.000   0.500  1.00  0.00           C
ATOM      3  CA  ALA A   3       3.000   2.000   0.500  1.00  0.00           C
ATOM      4  CA  ALA A   4       1.000   2.000   0.500  1.00  0.00           C
ENDMDL
END
} \
        sample/expected/table.csv {frame,x,y,z
0,1.0,1.0,0.0
1,2.0,1.0,0.0
2,2.0,1.0,0.5
} \
        example.tcl {# NAME on its sample, run by the kit's host as a plugin or a script
# would run it. In VMD's console: source example.tcl
package require vmdkit::node KITMINOR
set here [file dirname [file normalize [info script]]]
vmdkit node add $here
set m [vmdkit vmd load_molecule [file join $here sample square.pdb] -views keep]
set r [vmdkit node run NAME -in [list sel [vmdkit node atoms_value $m all]]]
puts [vmdkit table to_text [dict get $r outputs table]]
mol delete $m
} \
        tests/v1_known.tcl {# The centre of atoms placed by hand: their mean, at every frame.
testkit begin NAME.v1_known
set m [nodetest new_molecule {atoms {{name A} {name B} {name C} {name D}}
    frames {{{0 0 0} {2 0 0} {2 2 0} {0 2 0}} {{1 1 1} {3 1 1} {3 3 1} {1 3 1}}}}]
set r [vmdkit node run [nodetest name] -in [list sel [vmdkit node atoms_value $m all]]]
set t [dict get $r outputs table]
testkit same "one row per frame" [vmdkit table column $t frame] {0 1}
foreach c {x y z} want0 {1 1 0} want1 {2 2 1} {
    testkit near "frame 0: $c" [lindex [vmdkit table column $t $c] 0] $want0 1e-12
    testkit near "frame 1: $c" [lindex [vmdkit table column $t $c] 1] $want1 1e-12
}
testkit done -min 7
}
}

# The files of a table node.
proc ::scaffold::table_files {} {
    dict create \
        node.spec {# NAME: what it makes of a table. docs/nodes.md says what each statement means.

name NAME
title "TITLE"
category table
version 1
help {A column of the table multiplied by a factor. (Made by tools/scaffold.tcl:
    say here what the node makes of its table, in what units.)}
task tables
in table table "Table"
out table table "Table" {}
param column column "" "Column" {The column to multiply.} required 1
param factor float 2 "Factor" {What the column is multiplied by.}
} \
        node.tcl {# NAME: a column of the table multiplied by a factor.
# (Made by tools/scaffold.tcl: write the node's own computation in run.)

package require vmdkit::num KITMINOR
package require vmdkit::table KITMINOR

proc run {ctx P in} {
    set t [dict get $in table]
    set c [dict get $P column]
    set f [vmdkit num dec [dict get $P factor]]
    set out {}
    foreach v [vmdkit table column $t $c] {
        if {![vmdkit num isnum $v]} { error "column $c holds \"$v\", not a number" }
        lappend out [expr {[vmdkit num dec $v] * $f}]
    }
    dict create table [vmdkit table with_column $t $c $out]
}
} \
        sample/sample.spec {# The sample: a table of three rows (tools/scaffold.tcl wrote it: replace
# it with the node's own).
table table rows.csv
param column value
param factor 3
expect table expected/table.csv
} \
        sample/rows.csv {frame,value
0,1.5
1,2
2,-0.25
} \
        sample/expected/table.csv {frame,value
0,4.5
1,6.0
2,-0.75
} \
        example.tcl {# NAME on its sample, run by the kit's host as a plugin or a script
# would run it. In VMD's console, or tclsh: source example.tcl
package require vmdkit::node KITMINOR
set here [file dirname [file normalize [info script]]]
vmdkit node add $here
set t [vmdkit table read_file [file join $here sample rows.csv]]
set r [vmdkit node run NAME -in [list table $t] -params {column value factor 3}]
puts [vmdkit table to_text [dict get $r outputs table]]
} \
        tests/v1_known.tcl {# A column multiplied by 2 is twice what it was; other columns stay.
testkit begin NAME.v1_known
set t [vmdkit table new {frame value} {{0 1 2} {1.5 2 -3}}]
set r [vmdkit node run [nodetest name] -in [list table $t] -params {column value factor 2}]
set got [dict get $r outputs table]
testkit same "the columns" [vmdkit table columns $got] {frame value}
testkit same "frame kept" [vmdkit table column $got frame] {0 1 2}
foreach v [vmdkit table column $got value] want {3.0 4.0 -6.0} { testkit near "$want" $v $want 1e-12 }
testkit err "a column of text is refused in the node's words" \
    {vmdkit node run [nodetest name] -in [list table [vmdkit table new {value} {{a}}]] -params {column value}} \
    "*column value holds \"a\", not a number*"
testkit done -min 6
}
}

# The kit's minor: 0.5 for 0.5.0.
proc ::scaffold::minor {{v ""}} {
    if {$v eq ""} { set v [vmdkit version] }
    join [lrange [split $v .] 0 1] .
}

# What a plugin asks of the kit for release v: before 1.0 its minor as a
# range (0.5-0.6: 0.5.x only), from 1.0 its minor (1.2: 1.2 and later 1.x);
# decision 0002.
proc ::scaffold::range {v} {
    lassign [split $v .] a b
    if {$a == 0} { return $a.$b-$a.[expr {$b + 1}] }
    return $a.$b
}

# The files of a new plugin: path -> text, with @NAME@ (its name), @PKG@
# (its package and command; @PKGFILE@ its file, padded), @TITLE@, @KIT@ (the kit's release), @RANGE@
# (what it needs), @MINOR@, @DATE@ and @YEAR@ to fill. (No line ends with a
# backslash: inside braces Tcl would join it to the next.)
proc ::scaffold::plugin_files {} {
    dict create \
        README.md {# @NAME@

@TITLE@

A VMD plugin built on VMDKit: it carries an exact copy of VMDKit @KIT@ in
`vendor/vmdkit` (`VENDOR.json` names the release, its commit and every
file's SHA-256).

## Install

Put @NAME@'s folder itself on Tcl's `auto_path`, then load it. In
`~/.vmdrc`:

```tcl
lappend auto_path /path/to/@NAME@
package require @PKG@
```

(Its own folder, not the one above it: a folder above that also holds
VMDKit, or another plugin, would give Tcl their copies of the kit too.)

## Use

In VMD's console: `@PKG@ version`. `docs/commands.md` describes every
command.

## Tests

```sh
sh tests/run.sh                    # tclsh 8.6 and 9
VMD=/path/to/vmd sh tests/run.sh   # inside VMD too
sh vendor/vmdkit/tools/ci.sh       # in a clean Linux (Apple's container): the committed tree
```

They end with `ALL GREEN` (the clean Linux with `ci: passed`). The licence
is BSD 3-Clause (`LICENSE`).
} \
        AGENTS.md {# Working on @NAME@

For everyone who changes @NAME@: people and coding agents. Read this first.

## What it is

@TITLE@ It is built on VMDKit, release @KIT@: what more than one plugin
needs is the kit's, not @NAME@'s (VMDKit's `docs/plugins.md`).

```
@PKGFILE@the package and its commands
pkgIndex.tcl         its index; the copy of the kit declared
vendor/vmdkit/       the copy of VMDKit @KIT@: never edited
docs/commands.md     every command, a section each
docs/decisions/      the decisions, with their reasons
tests/run.sh         the one entry point of the tests
tests/t0/            the suites
tools/               @NAME@'s own tools (the kit's are in vendor/vmdkit/tools)
lint.allow           what the kit's lint finds that was looked at, and why it stays
```

## Rules that are never broken

1. **Commit and push only when the owner says so.**
2. **`vendor/` is never edited.** A fault in the kit is fixed in VMDKit,
   released, and copied again; `tests/t0/rules.tcl` fails when the copy
   was edited.
3. **Tests never touch the user's files**: `VMDKIT_HOME` is inside
   `tests/out` (`tests/setup.tcl`).
4. **A window never calls `update`** (VMDKit trap T-TK4), and leaves VMD's
   look as it is: @NAME@'s styles and fonts have its own prefix (VMDKit
   decision 0004).

## How to

- **Run the tests:** `sh tests/run.sh`; it must end with `ALL GREEN`.
  Before a push, also in a clean Linux: `sh vendor/vmdkit/tools/ci.sh` (the
  committed tree, T0 in Debian's Tcl 8.6 and 9, in Apple's container; it
  must end `ci: passed`). A suite a clean Linux cannot run all of goes in
  `tests/ci_skips.txt` with the reason.
- **Add a command:** a procedure in `::@PKG@` (exported: a lower-case
  name), its section in `docs/commands.md` headed by the call
  (`` ## `@PKG@ name args` ``), a test.
- **Lint:** `tclsh8.6 vendor/vmdkit/tools/lint.tcl .` (the rules suite runs
  it too).
- **Move to a newer release of the kit:** in VMDKit's repository,
  `tclsh8.6 tools/vendor.tcl copy <this folder> -tag vX.Y.Z`; then the range
  in `vmdkit need` and the requires, after reading the kit's
  `CHANGELOG.md`; then the tests.

## Definition of done

All green in Tcl 8.6, Tcl 9 and VMD; every command documented; the
changelog says what changed; the lint finds nothing.
} \
        CLAUDE.md {# @NAME@ — notes for Claude

Read `AGENTS.md` first: it is the operating manual. @NAME@ is built on
VMDKit, release @KIT@ (`vendor/vmdkit`); the kit's documents are in its own
repository.
} \
        CHANGELOG.md {# Changelog

Newest first.

## 0.1.0 — not released

- Made by VMDKit's `tools/scaffold.tcl` on @DATE@, on VMDKit @KIT@
  (`vendor/vmdkit`).
} \
        lint.allow {# What VMDKit's lint (tclsh8.6 vendor/vmdkit/tools/lint.tcl .) finds in
# @NAME@ that was looked at and is not a problem: a rule, a file pattern
# and the reason, a line each.
} \
        .gitignore {tests/out/
} \
        pkgIndex.tcl {# The package index of @NAME@. The copy of VMDKit it carries is declared
# below by VMDKit's tools/vendor.tcl, so that Tcl knows the copy's
# packages before it loads any.

if {![package vsatisfies [package provide Tcl] 8.6-]} { return }

package ifneeded @PKG@ 0.1.0 [list source -encoding utf-8 [file join $dir @PKG@.tcl]]
} \
        @PKG@.tcl {# @PKG@ — @TITLE@
# Built on VMDKit (vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit @NAME@ takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need @NAME@ @RANGE@

namespace eval ::@PKG@ {
    variable version 0.1.0
    namespace export {[a-z]*}
    namespace ensemble create
}

# @NAME@'s version.
proc ::@PKG@::version {} { variable version; return $version }

package provide @PKG@ 0.1.0
} \
        docs/commands.md {# `@PKG@` — its commands

```tcl
package require @PKG@
```

@TITLE@ Each command has a section headed by its call: `tests/t0/rules.tcl`
fails when an exported command has none, or a section names no command.

## `@PKG@ version`

@NAME@'s version.
} \
        docs/decisions/0001-built-on-vmdkit.md {# 0001 · Built on VMDKit @KIT@

- **Date:** @DATE@
- **Status:** accepted (made with the folder by VMDKit's `tools/scaffold.tcl`)

## What was decided

1. @NAME@ is built on VMDKit, release @KIT@. It carries an exact copy in
   `vendor/vmdkit` (`VENDOR.json` names the release, the tag's commit and
   every file's SHA-256), declared in `pkgIndex.tcl`, and says when it loads
   which releases it takes: `vmdkit need @NAME@ @RANGE@` (VMDKit decision
   0002).
2. What more than one plugin needs is the kit's. A fault found in the kit
   is fixed in VMDKit, released, and copied again; @NAME@ never changes its
   copy.
3. Its licence is BSD 3-Clause, the kit's (change it here, and `LICENSE`,
   if @NAME@ needs another).

## Why

A plugin depends on one release of the kit; moving to a newer one is a
change of the plugin, made and tested on purpose (VMDKit decision 0002).
} \
        tools/README.md {# @NAME@'s tools

@NAME@'s own scripts go here. VMDKit's are in `vendor/vmdkit/tools`:
`lint.tcl` (the rules for plugins), `check_node.tcl` and `scaffold.tcl`
(nodes). `vendor.tcl` makes a copy from the kit's tags: run it from
VMDKit's repository.
} \
        tests/setup.tcl {# What every suite starts with: @NAME@'s folder first on auto_path (with
# the copy of VMDKit its pkgIndex.tcl declares), VMDKit's folder of its own
# (VMDKIT_HOME) inside tests/out, never the user's ~/.vmdkit, and the
# harness. A suite also runs alone: tclsh8.6 tests/t0/rules.tcl
#
# The folder: PLUGIN_ROOT (VMD's -e gives a script no [info script]), else
# the folder above this file's.

namespace eval ::plugintest {
    variable root
    if {[info exists ::env(PLUGIN_ROOT)] && $::env(PLUGIN_ROOT) ne ""} {
        set root [file normalize $::env(PLUGIN_ROOT)]
    } else {
        set root [file dirname [file dirname [file normalize [info script]]]]
    }
    variable out [file join $root tests out]
    file mkdir $out
    set ::env(VMDKIT_HOME) [file join $out home]
    if {![info exists ::env(VMDKIT_OUT)] || $::env(VMDKIT_OUT) eq ""} { set ::env(VMDKIT_OUT) $out }
    set ::auto_path [linsert $::auto_path 0 $root]
}
package require vmdkit::testkit
interp alias {} testkit {} ::vmdkit::testkit
} \
        tests/in_vmd.tcl {# Runs one suite inside VMD: vmd -dispdev text -startup /dev/null -e tests/in_vmd.tcl, with
# PLUGIN_ROOT the plugin's folder and PLUGIN_TEST the suite's file. The
# suite writes its verdict; whatever happens, VMD quits at the end.

if {[catch {source -encoding utf-8 $::env(PLUGIN_TEST)} err]} {
    puts "FAIL [file tail $::env(PLUGIN_TEST)]: $err"
    puts $::errorInfo
    # (an error fails the run, even one after the suite wrote its verdict)
    if {[info exists ::env(VMDKIT_VERDICT)] && $::env(VMDKIT_VERDICT) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_VERDICT) w]
            fconfigure $ch -encoding utf-8
            puts $ch "RESULT suite=[file rootname [file tail $::env(PLUGIN_TEST)]] pass=0 fail=1 skip=0 (the suite raised an error)"
            close $ch
        }
    }
}
quit
} \
        tests/run.sh {#!/bin/sh
# Run @NAME@'s tests and read their verdict files (never the exit codes:
# VMD's is 0 even when a script failed).
#
#   sh tests/run.sh             the suites (tests/t0/*.tcl) in tclsh 8.6 and 9
#   VMD=/path/to/vmd sh tests/run.sh
#                               inside VMD (text mode) too
#   sh tests/run.sh rules       only these suites
#   TIERS=t0 sh tests/run.sh    the tiers named only (t0; t1 and t2 when
#                               there are such suites): the clean-Linux job
#                               (sh vendor/vmdkit/tools/ci.sh) runs t0
#
# tclsh comes from $TCLSH86 and $TCLSH9 (default tclsh8.6, tclsh9.0). The
# reports are in tests/out: <suite>.<where>.log and .verdict.

cd "$(dirname "$0")/.." || exit 2
ROOT=$(pwd)
# (a run started by another project's tests leaves its settings behind;
# one started from VMD, its Tcl 8.6 library paths, which a tclsh 9.1 reads
# and cannot start with: VMDKit's trap T-VMD30)
unset VMDKIT_ROOT VMDKIT_TEST VMDKIT_VERDICT VMDKIT_TESTLOG VMDKIT_OUT VMDKIT_HOME
unset TCL_LIBRARY TK_LIBRARY
TIERS=${TIERS:-t0 t1 t2}
TCLSH86=${TCLSH86:-tclsh8.6}
TCLSH9=${TCLSH9:-tclsh9.0}
OUT="$ROOT/tests/out"
mkdir -p "$OUT"
failed=0; ran=0; skipped=""
ONLY="$*"

wanted() {  # suite name: in the list given, or every suite when none is
    [ -z "$ONLY" ] && return 0
    for w in $ONLY; do [ "$w" = "$1" ] && return 0; done
    return 1
}

tier() {  # a tier asked for in $TIERS
    for w in $TIERS; do [ "$w" = "$1" ] && return 0; done
    return 1
}

fresh() {  # the verdict and logs an earlier run left for this run
    /bin/rm -f -- "${OUT:?}/${1:?}.verdict" "${OUT:?}/${1:?}.log" "${OUT:?}/${1:?}.vmdout"
}

verdict() {  # name
    ran=$((ran+1))
    if [ ! -f "$OUT/$1.verdict" ]; then
        echo "FAIL $1: no verdict (see tests/out/$1.log)"
        failed=$((failed+1))
        return
    fi
    line=$(head -1 "$OUT/$1.verdict")
    echo "$line  [$1]"
    if ! printf '%s\n' "$line" | grep -q ' fail=0 '; then
        failed=$((failed+1)); grep -h -A2 '^FAIL' "$OUT/$1.log"
    fi
    if ! printf '%s\n' "$line" | grep -q ' skip=0 '; then skipped="$skipped $1"; fi
}

in_tclsh() {  # suite file tag shell
    if command -v "$4" >/dev/null 2>&1; then
        fresh "$1.$3"
        PLUGIN_ROOT="$ROOT" VMDKIT_VERDICT="$OUT/$1.$3.verdict" "$4" "$2" > "$OUT/$1.$3.log" 2>&1
        status=$?
        # (an error after the verdict, which would leave a good verdict behind, fails it)
        if [ "$status" -ne 0 ] && [ -f "$OUT/$1.$3.verdict" ]; then
            echo "RESULT suite=$1 pass=0 fail=1 skip=0 (tclsh exited $status after the verdict)" > "$OUT/$1.$3.verdict"
        fi
        verdict "$1.$3"
    else
        skipped="$skipped $1.$3(no $4)"
    fi
}

in_vmd() {  # suite file tag
    if [ -n "${VMD:-}" ]; then
        fresh "$1.$3"
        # (-startup /dev/null: not the user's ~/.vmdrc, which may load this plugin, or another with its copy of the kit, first)
        PLUGIN_ROOT="$ROOT" PLUGIN_TEST="$ROOT/$2" VMDKIT_VERDICT="$OUT/$1.$3.verdict" VMDKIT_TESTLOG="$OUT/$1.$3.log" "$VMD" -dispdev text -startup /dev/null -e tests/in_vmd.tcl < /dev/null > "$OUT/$1.$3.vmdout" 2>&1
        verdict "$1.$3"
    else
        skipped="$skipped $1.$3(no VMD)"
    fi
}

# (a loop of T1 or T2 suites added later starts with its own tier check)
for t in tests/t0/*.tcl; do
    tier t0 || break
    suite=$(basename "$t" .tcl)
    wanted "$suite" || continue
    in_tclsh "$suite" "$t" tcl86 "$TCLSH86"
    in_tclsh "$suite" "$t" tcl9 "$TCLSH9"
    in_vmd "$suite" "$t" vmd
done

if [ "$ran" -eq 0 ]; then echo "RED: no suite ran"; exit 1; fi
if [ "$failed" -ne 0 ]; then echo "RED: $failed of $ran runs failed"; exit 1; fi
if [ -n "$skipped" ]; then echo "GREEN, NOT COMPLETE ($ran runs; skipped:$skipped)"; else echo "ALL GREEN ($ran runs)"; fi
} \
        tests/t0/rules.tcl {# T0 · @NAME@'s rules: its copy of VMDKit is the release VENDOR.json
# names, unchanged and declared, and the copy is what loads; VMDKit's lint
# finds nothing in its files (lint.allow says what was looked at); every
# command has its section in docs/commands.md, and every section a
# command; its version is said alike everywhere.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::vendor
package require vmdkit::lint
package require @PKG@
testkit begin rules
set root $::plugintest::root

testkit same "its copy of VMDKit is the release VENDOR.json names, unchanged and declared" [vmdkit vendor check $root] {}
testkit same "the VMDKit loaded is its copy" [file normalize [vmdkit root]] [file normalize [file join $root vendor vmdkit]]
set found {}
foreach f [vmdkit lint project $root] {
    if {[dict get $f allowed] eq ""} { lappend found "[dict get $f rule] [dict get $f file]:[dict get $f line]: [dict get $f says]" }
}
testkit same "VMDKit's lint finds nothing (tclsh8.6 vendor/vmdkit/tools/lint.tcl . lists it)" $found {}
set page [file join $root docs commands.md]
testkit same "every command has its section in docs/commands.md, and every section a command" [vmdkit lint pages ::@PKG@ $page @PKG@] {}
set index [vmdkit files read_text [file join $root pkgIndex.tcl]]
set changelog [vmdkit files read_text [file join $root CHANGELOG.md]]
set indexed ""
regexp {package ifneeded @PKG@ (\S+) } $index -> indexed
set v [package provide @PKG@]
testkit same "its version is the same in @PKG@.tcl, pkgIndex.tcl and the changelog" [list [@PKG@ version] $indexed [expr {[string first "\n## $v " $changelog] >= 0}]] [list $v $v 1]
testkit done -min 5
} \
        tests/t0/@PKG@.tcl {# T0 · @PKG@'s commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require @PKG@
testkit begin @PKG@

testkit same "version: the package's" [@PKG@ version] [package provide @PKG@]
testkit done -min 1
}
}

# The commands of Tcl, VMD and Tk (a plugin's command must be none).
proc ::scaffold::known {} {
    set i [interp create]
    set out [interp eval $i {info commands}]
    interp delete $i
    concat $out [vmdkit vmd commands] [vmdkit ui commands]
}

# Delete what a plugin's folder being made holds, by name: the files given,
# the copy's files as its listing names them, then the folders, deepest
# first, once empty.
proc ::scaffold::unmake {d rels} {
    set listing [file join $d vendor vmdkit VENDOR.json]
    if {[file isfile $listing]} {
        foreach e [dict get [vmdkit json parse [vmdkit files read_text $listing]] files] { lappend rels vendor/vmdkit/[dict get $e path] }
        lappend rels vendor/vmdkit/VENDOR.json
    }
    set dirs {}
    foreach rel $rels {
        set p [file join $d {*}[split $rel /]]
        if {[file isfile $p]} { file delete -- $p }
        set up [file dirname $rel]
        while {$up ne "."} { lappend dirs $up; set up [file dirname $up] }
    }
    foreach up [lsort -unique -decreasing $dirs] {
        set p [file join $d {*}[split $up /]]
        if {![file isdirectory $p]} continue
        set left [lmap f [glob -nocomplain -tails -directory $p * .*] { if {$f in {. ..}} continue; set f }]
        if {![llength $left]} { file delete -- $p }
    }
    catch {file delete -- $d}
}

proc ::scaffold::make_plugin {name argv} {
    variable root
    package require vmdkit::vendor
    package require vmdkit::vmd
    package require vmdkit::ui
    set o [dict create -in [pwd] -title "" -tag ""]
    foreach {k v} $argv {
        if {![dict exists $o $k]} { error "no option $k: the options are -in, -title and -tag" }
        dict set o $k $v
    }
    if {![regexp {^[A-Za-z][A-Za-z0-9]{1,31}$} $name]} {
        error "\"$name\" is not a plugin's name: a letter, then letters or digits, 2 to 32 of them (VMDFlow, DihedralView)"
    }
    set pkg [string tolower $name]
    if {[string match vmdkit* $pkg] || $pkg in [known]} {
        error "the plugin's command would be $pkg, a command Tcl, VMD, Tk or the kit has (T-NS2): choose another name"
    }
    set title [dict get $o -title]
    if {$title eq ""} { set title "$name, a VMD plugin built on VMDKit." }
    if {[string length $title] > 100 || [regexp {[\n\r\\@]} $title]} {
        error "the title is one sentence on one line, at most 100 characters, with no backslash or @"
    }
    set tag [dict get $o -tag]
    if {$tag eq ""} { set tag v[vmdkit version] }
    if {[catch {vmdkit vendor release $root $tag} rel]} {
        error "$rel\n(a plugin is made on a release of the kit: tag it, or give -tag vX.Y.Z)"
    }
    set kit [dict get $rel version]
    set in [vmdkit files path [dict get $o -in]]
    if {![file isdirectory $in]} { error "there is no folder $in" }
    set d [file normalize [file join $in $name]]
    if {[file exists $d]} { error "$d is there already: choose another name, or another folder" }
    set now [clock seconds]
    set map [list @PKGFILE@ [format {%-20s } $pkg.tcl] @NAME@ $name @PKG@ $pkg @TITLE@ $title @KIT@ $kit @RANGE@ [range $kit] @MINOR@ [minor $kit] \
        @DATE@ [clock format $now -format %Y-%m-%d] @YEAR@ [clock format $now -format %Y]]
    # made beside, then renamed: whole or not at all
    set tmp [file join $in .$name.new-[pid]]
    set made {}
    try {
        file mkdir $tmp
        dict for {f text} [plugin_files] {
            set f [string map $map $f]
            set p [file join $tmp {*}[split $f /]]
            file mkdir [file dirname $p]
            lappend made $f
            vmdkit files write_text $p [string map $map $text] -note 0
        }
        # the kit's licence, its holder the plugin's authors
        set licence [vmdkit files read_text [file join $root LICENSE]]
        if {![regsub {Copyright \(c\) [0-9]+, the VMDKit authors} $licence "Copyright (c) [clock format $now -format %Y], the $name authors" licence]} {
            error "the kit's LICENSE has no line \"Copyright (c) YEAR, the VMDKit authors\" to make the plugin's from"
        }
        lappend made LICENSE
        vmdkit files write_text [file join $tmp LICENSE] $licence -note 0
        vmdkit vendor copy $root $tag $tmp
        file rename -- $tmp $d
    } on error {msg opts} {
        if {[file isdirectory $tmp]} { unmake $tmp $made }
        return -options $opts $msg
    }
    puts "made the plugin $name in $d, on VMDKit $kit ($tag):"
    foreach f [lsort $made] { puts "  $f" }
    puts "  vendor/vmdkit/ (VENDOR.json: [dict get [vmdkit vendor about $d] files] files)"
    puts "its licence is BSD 3-Clause, the kit's: change LICENSE and docs/decisions/0001 if it needs another."
    puts "next: its tests, then its first commands (AGENTS.md says how):"
    puts "  sh [file join $d tests run.sh]"
}

proc ::scaffold::main {argv} {
    variable root
    set ::auto_path [linsert $::auto_path 0 $root]
    package require vmdkit::nodetest
    lassign $argv what name
    if {$what eq "plugin" && $name ne ""} { return [make_plugin $name [lrange $argv 2 end]] }
    if {$what ne "node" || $name eq ""} {
        error "tools/scaffold.tcl node <name> ?-in folder? ?-kind measure|table? ?-title \"Title\"?\n   or: tools/scaffold.tcl plugin <Name> ?-in folder? ?-title \"What it does.\"? ?-tag vX.Y.Z?"
    }
    set o [dict create -in [pwd] -kind measure -title ""]
    foreach {k v} [lrange $argv 2 end] {
        if {![dict exists $o $k]} { error "no option $k: the options are -in, -kind and -title" }
        dict set o $k $v
    }
    if {![regexp {^[a-z][a-z0-9_]{0,31}$} $name]} {
        error "\"$name\" is not a node's name: a lowercase letter, then lowercase letters, digits or _ (at most 32)"
    }
    set kind [dict get $o -kind]
    if {$kind ni {measure table}} { error "-kind is measure or table, not \"$kind\"" }
    set title [dict get $o -title]
    if {$title eq ""} { set title [string totitle [string map {_ " "} $name]] }
    if {[string length $title] > 40 || [string first \" $title] >= 0} { error "the title is one line of at most 40 characters, with no quote" }
    set d [file normalize [file join [vmdkit files path [dict get $o -in]] $name]]
    if {[file exists $d]} { error "$d is there already: choose another name, or another folder" }
    set files [${kind}_files]
    file mkdir $d
    dict for {f text} $files {
        set p [file join $d $f]
        file mkdir [file dirname $p]
        vmdkit files write_text $p [string map [list NAME $name TITLE $title KITMINOR [minor]] $text] -by scaffold
    }
    vmdkit nodetest write_page $d
    # the page's part, then what is written by hand
    set readme [file join $d README.md]
    set text [vmdkit files read_text $readme]
    append text "\n## Method\n\nHow it computes what it gives, its limits, and where it comes from: written\nby hand. tools/check_node.tcl keeps the part above as the folder makes it.\n"
    vmdkit files write_text $readme $text -replace 1 -by scaffold
    puts "made the node $name in $d:"
    foreach f [vmdkit node folder_files $d] { puts "  $f" }
    puts "next: write its computation (node.tcl), its sample and its tests, then check it:"
    if {$kind eq "measure"} {
        puts "  vmd -dispdev text -startup /dev/null -e [file join $root tools check_node.tcl] -args -sample write -page write $d < /dev/null"
    } else {
        puts "  tclsh8.6 [file join $root tools check_node.tcl] -sample write -page write $d"
    }
}

if {[catch {::scaffold::main $::argv} err]} {
    puts stderr "scaffold: $err"
    exit 1
}
