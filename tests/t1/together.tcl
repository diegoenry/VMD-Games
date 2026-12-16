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
# a race in the middle of FoldPark's scenery: its own sky, then FoldPark's again
proc looks {} {
    set out {}
    foreach i {Background BackgroundTop BackgroundBot} { lappend out [colorinfo category Display $i] }
    for {set i 0} {$i < 33} {incr i} { lappend out [colorinfo rgb $i] }
    foreach k {backgroundgradient depthcue cuemode cuestart cueend cuedensity projection nearclip farclip} { lappend out [display get $k] }
    if {![catch {display get backgroundmode} mode]} { lappend out $mode }
    lappend out [axes location] [molinfo top] [vmdkit vmd views [molinfo list]] [user list keys]
}
set ::racetrack::hotkeys::Able 1
foreach name {cellular aurora day} {
    foldpark scenery $name
    set was [looks]
    racetrack drive
    for {set k 0} {$k < 40} {incr k} { ::racetrack::drive::step 0.016 }
    testkit check "together_scenery: $name: the race's own sky" {[looks] ne $was}
    racetrack stop
    testkit same "together_scenery: $name: FoldPark's again" [looks] $was
}
foldpark scenery off
# a ride going on gives way to a race
foldpark ride
racetrack drive
testkit same "together_ride: the ride ends" [list [dict get [foldpark status] state] [dict get [racetrack status] state]] {built lights}
racetrack stop
racetrack clear
testkit same "together_clear: RaceTrack's clear leaves FoldPark's track" [dict get [foldpark status] state] built
foldpark clear
mol delete $ubq
testkit done -min 14
