# T1 · FoldPark and RaceTrack in one VMD: loading RaceTrack redefines no
# procedure of FoldPark's, and both build on the same molecule. (FoldPark
# for VMD: $FOLDPARK_ROOT, else beside this plugin's folder.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin together
set data [file join $::plugintest::root tests data]
if {[info exists ::env(FOLDPARK_ROOT)]} {
    set fp $::env(FOLDPARK_ROOT)
} else {
    set fp [file join [file dirname $::plugintest::root] FoldPark VMD-FoldPark]
}
if {![file exists [file join $fp pkgIndex.tcl]]} {
    testkit skip together_procs "FoldPark is not at $fp"
    testkit done
    return
}
lappend ::auto_path $fp
package require foldpark
proc bodies {ns} {
    set out [dict create]
    foreach p [info procs ${ns}::*] { dict set out $p [list [info args $p] [info body $p]] }
    foreach child [namespace children $ns] { set out [dict merge $out [bodies $child]] }
    return $out
}
set before [bodies ::foldpark]
package require racetrack
set after [bodies ::foldpark]
testkit same "together_procs: FoldPark's procedures untouched" [dict size $after] [dict size $before]
set changed [lmap p [dict keys $before] { if {[dict get $after $p] eq [dict get $before $p]} continue; set p }]
testkit same "together_procs: none redefined" $changed {}
testkit same "together_procs: RaceTrack's copies apart" [llength [info procs ::foldpark::carts::*]] [dict size [dict filter $before key ::foldpark::carts::*]]
set ::racetrack::drive::Timer 0
set ::foldpark::player::Timer 0
set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
foldpark build -mol $ubq
racetrack build -mol $ubq
testkit same "together_builds: FoldPark's track kept" [dict get [foldpark status] state] built
testkit same "together_builds: RaceTrack's circuit" [dict get [racetrack status] state] ready
testkit check "together_builds: their molecules apart" {[llength [lsort -unique [concat [dict values [vmdkit vmd owned_all -host FoldPark]] [dict values [vmdkit vmd owned_all -host RaceTrack]]]]] == [llength [dict values [vmdkit vmd owned_all -host FoldPark]]] + [llength [dict values [vmdkit vmd owned_all -host RaceTrack]]]}
racetrack clear
testkit same "together_clear: RaceTrack's clear leaves FoldPark's track" [dict get [foldpark status] state] built
foldpark clear
mol delete $ubq
testkit done -min 7
