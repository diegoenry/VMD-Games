# T1 · racetrack's commands as a user calls them: calls written wrong
# refused as USAGE, values as VALUE, nothing built as STATE; building again
# while driving stops the drive first; the status says the flexibility used.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin command
set data [file join $::plugintest::repo tests data]
set ::racetrack::drive::Timer 0

foreach call {{drive x} {pause x} {stop x} {reset x} {clear x} {status x} {gui x} {version x} {camera a b} {car a b} {input throttle} {input a b c} {pieces a b} {map a b} {rival a b} {records a b} {build -bogus 1} {build -layout stage} {build -flex sideways} {build -laps 0} {build -laps x}} {
    set kind USAGE
    if {$call in {{build -flex sideways} {build -laps 0} {build -laps x}}} { set kind VALUE }
    testkit err "command_usage: racetrack $call" { racetrack {*}$call } * "RACETRACK $kind*"
}
foreach call {drive reset} {
    testkit err "command_state: racetrack $call before a build" { racetrack $call } "*build one first*" {RACETRACK STATE*}
}
testkit same "command_state: pause, stop before a build do nothing" [list [racetrack pause] [racetrack stop]] {{} {}}
testkit err "command_camera_bad" { racetrack camera sideways } "*chase, cockpit, overview*" {RACETRACK VALUE*}
testkit same "command_camera: the current one" [racetrack camera] chase
testkit same "command_car_list: the current car" [racetrack car] comet
testkit err "command_car_bad: names the five" { racetrack car bike } "*comet, pulse, nova, skylark, orbit*" {RACETRACK VALUE*}
testkit same "command_car: chosen" [list [racetrack car orbit] [racetrack car]] {orbit orbit}
racetrack car comet
testkit err "command_input_bad: an action" { racetrack input jump on } "*throttle, brake, left, right, boost*" {RACETRACK VALUE*}
testkit err "command_input_bad: on or off" { racetrack input throttle maybe } "*on or off*" {RACETRACK VALUE*}
testkit err "command_build: no molecule loaded" { racetrack build } "*no molecule is loaded*" {RACETRACK STATE*}

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $ubq
testkit err "command_build: no molecule 99" { racetrack build -mol 99 } "*racetrack build*99*" {RACETRACK VALUE*}
testkit err "command_build: -flex trajectory on one frame" { racetrack build -mol $ubq -flex trajectory } "*one frame*" {RACETRACK VALUE*}
testkit err "command_build: -piece not there" { racetrack build -mol $ubq -piece "chain Z" } "*not a piece*" {RACETRACK VALUE*}
racetrack build -mol $ubq
testkit same "command_status_flex: the B-factor for a crystal structure" [dict get [racetrack status] flex] bfactor
testkit same "command_status: its keys" [lsort [dict keys [racetrack status]]] {best camera car charge d element flex gap jumps lap lap_time laps length loops medal mutations residue result rival s state time v}
testkit same "command_input: none held" [racetrack input] {}
racetrack input throttle on
racetrack input left on
testkit same "command_input: held" [racetrack input] {left throttle}
racetrack input left off
testkit same "command_laps: auto, 3 on ubiquitin" [dict get [racetrack status] laps] 3
set st [racetrack status]
testkit same "command_status: the circuit" [list [dict get $st length] [dict get $st loops] [dict get $st jumps]] \
    [list [dict get [racetrack::circuit_built] circuit n] 1 0]
racetrack drive
for {set k 0} {$k < 80} {incr k} { ::racetrack::drive::step 0.05 }
testkit check "command_input: the throttle moves the car" {[dict get [racetrack status] v] > 0}

# building again while driving
set views [dict get $::racetrack::drive::Saved views]
set was [dict get [racetrack::circuit_built] id]
testkit err "command_rebuild_while_driving: a mutation refused" { racetrack build -mol $ubq -mutations K48Q9 } "*not a mutation*" {RACETRACK VALUE*}
testkit same "command_rebuild_while_driving: leaves the race going" [dict get [racetrack status] state] racing
racetrack build -mol $ubq -mutations I23K -laps 2
testkit same "command_rebuild_while_driving: the race over, a new circuit ready" [dict get [racetrack status] state] ready
testkit same "command_rebuild_while_driving: the views back" [vmdkit vmd views [list $ubq]] [dict filter $views key $ubq]
testkit same "command_rebuild_while_driving: the mutations, the laps" [lmap k {mutations laps lap} {dict get [racetrack status] $k}] {I23K 2 0}
testkit check "command_rebuild_while_driving: a mutant is another circuit" {[dict get [racetrack::circuit_built] id] ne $was}
testkit same "command_name_with_spaces" [racetrack pieces [lindex [molinfo $ubq get name] 0]] [racetrack pieces $ubq]
racetrack input throttle off
racetrack clear
testkit same "command_clear: idle" [dict get [racetrack status] state] idle
mol delete $ubq
testkit done -min 47
