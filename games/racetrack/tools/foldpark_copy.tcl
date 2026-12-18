# Copies FoldPark for VMD's pieces that RaceTrack uses into lib/fp, renamed,
# and records where they came from (lib/fp/FROM.json). The copies are never
# edited by hand: tests/t0/rules.tcl checks them against FROM.json.
#
#   tclsh8.6 tools/foldpark_copy.tcl /path/to/VMD-FoldPark
#
# Renamed as copied: ::foldpark:: → ::racetrack::fp::, foldpark:: →
# racetrack::fp::, FOLDPARK → RACETRACK (so that both plugins load in one
# VMD, each with its own packages).

if {[llength $argv] != 1} {
    puts stderr "usage: tclsh8.6 tools/foldpark_copy.tcl <FoldPark for VMD folder>"
    exit 2
}
set root [file dirname [file dirname [file normalize [info script]]]]
set ::auto_path [linsert $::auto_path 0 $root]
package require vmdkit
package require vmdkit::files
package require vmdkit::json

set from [file normalize [lindex $argv 0]]
set FILES {vec.tcl curve.tcl carts.tcl chain.tcl}
set MAP {::foldpark:: ::racetrack::fp:: foldpark:: racetrack::fp:: FOLDPARK RACETRACK}

proc readall {f} {
    set ch [open $f r]; fconfigure $ch -encoding utf-8 -translation lf
    set t [read $ch]; close $ch; return $t
}
proc writeall {f text} {
    set ch [open $f w]; fconfigure $ch -encoding utf-8 -translation lf
    puts -nonewline $ch $text; close $ch
}

foreach f $FILES {
    if {![file exists [file join $from lib $f]]} { puts stderr "no lib/$f in $from"; exit 1 }
}
set commit [string trim [exec git -C $from rev-parse HEAD]]
set dirty [string trim [exec git -C $from status --porcelain -- lib/vec.tcl lib/curve.tcl lib/carts.tcl lib/chain.tcl LICENSE LICENSE-FoldPark LICENSE-three.js]]
if {$dirty ne ""} { puts stderr "FoldPark's copied files have changes not committed:\n$dirty"; exit 1 }

set dest [file join $root lib fp]
file mkdir $dest
set sums {}
foreach f $FILES {
    set out [file join $dest $f]
    writeall $out [string map $MAP [readall [file join $from lib $f]]]
    lappend sums $f [vmdkit json str [vmdkit files sha256 $out]]
}
file copy -force [file join $from LICENSE] [file join $dest LICENSE-FoldPark-for-VMD]
file copy -force [file join $from LICENSE-FoldPark] [file join $root LICENSE-FoldPark]
file copy -force [file join $from LICENSE-three.js] [file join $root LICENSE-three.js]

writeall [file join $dest FROM.json] "[vmdkit json obj [list \
    source [vmdkit json str "FoldPark for VMD (https://contessotolab.org/foldpark/, https://github.com/contessoto/Foldpark)"] \
    commit [vmdkit json str $commit] \
    copied [vmdkit json str [clock format [clock seconds] -format %Y-%m-%dT%H:%M:%SZ -gmt 1]] \
    renamed [vmdkit json str "::foldpark:: -> ::racetrack::fp::, foldpark:: -> racetrack::fp::, FOLDPARK -> RACETRACK"] \
    files [vmdkit json obj $sums]]]\n"
puts "copied [llength $FILES] files from FoldPark $commit into lib/fp"
