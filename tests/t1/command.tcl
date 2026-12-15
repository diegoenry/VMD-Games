# T1 · racetrack's commands as a user calls them: calls written wrong
# refused as USAGE, values as VALUE, nothing built as STATE; building again
# while driving stops the drive first; the status says the flexibility used.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin command
set data [file join $::plugintest::root tests data]
set ::racetrack::drive::Timer 0

foreach call {{drive x} {pause x} {stop x} {reset x} {runs x} {status x} {gui x} {version x} {camera a b} {car a b} {input throttle} {input a b c} {pieces a b} {build -bogus 1} {build -flex sideways}} {
    set kind USAGE
    if {$call eq {build -flex sideways}} { set kind VALUE }
    testkit err "command_usage: racetrack $call" { racetrack {*}$call } * "RACETRACK $kind*"
}
foreach call {drive reset} {
    testkit err "command_state: racetrack $call before a build" { racetrack $call } "*build a stage first*" {RACETRACK STATE*}
}
testkit same "command_state: pause, stop before a build do nothing" [list [racetrack pause] [racetrack stop]] {{} {}}
testkit err "command_camera_bad" { racetrack camera sideways } "*chase, cockpit, overview*" {RACETRACK VALUE*}
testkit same "command_camera: the current one" [racetrack camera] chase
testkit same "command_car_list: the current car" [racetrack car] comet
testkit err "command_car_bad: names the five" { racetrack car bike } "*comet, pulse, nova, skylark, orbit*" {RACETRACK VALUE*}
testkit same "command_car: chosen" [list [racetrack car orbit] [racetrack car]] {orbit orbit}
racetrack car comet
testkit err "command_input_bad: an action" { racetrack input jump on } "*throttle, brake, left, right*" {RACETRACK VALUE*}
testkit err "command_input_bad: on or off" { racetrack input throttle maybe } "*on or off*" {RACETRACK VALUE*}
testkit err "command_build: no molecule loaded" { racetrack build } "*no molecule is loaded*" {RACETRACK STATE*}

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $ubq
testkit err "command_build: no molecule 99" { racetrack build -mol 99 } "*racetrack build*99*" {RACETRACK VALUE*}
testkit err "command_build: -flex trajectory on one frame" { racetrack build -mol $ubq -flex trajectory } "*one frame*" {RACETRACK VALUE*}
testkit err "command_build: -piece not there" { racetrack build -mol $ubq -piece "chain Z" } "*not a piece*" {RACETRACK VALUE*}
racetrack build -mol $ubq
testkit same "command_status_flex: the B-factor for a crystal structure" [dict get [racetrack status] flex] bfactor
testkit same "command_status: its keys" [lsort [dict keys [racetrack status]]] {best camera car d finished flex length mutations s state time v}
testkit same "command_input: none held" [racetrack input] {}
racetrack input throttle on
racetrack input left on
testkit same "command_input: held" [racetrack input] {left throttle}
racetrack input left off
racetrack drive
::racetrack::drive::step 0.05
testkit check "command_input: the throttle moves the car" {[dict get [racetrack status] v] > 0}

# building again while driving
set views [vmdkit vmd views [list $ubq]]
::racetrack::drive::step 0.05
::racetrack::drive::set_car [expr {[dict get [racetrack status] length] - 82.0}] 20.0
for {set k 0} {$k < 20} {incr k} { ::racetrack::drive::step 0.05 }
testkit same "command_rebuild_while_driving: a run first" [llength [dict get [racetrack runs] last]] 1
set views [dict get $::racetrack::drive::Saved views]
racetrack build -mol $ubq -mutations K48R
testkit same "command_rebuild_while_driving: the drive stopped, a new stage ready" [dict get [racetrack status] state] ready
testkit same "command_rebuild_while_driving: the views back" [vmdkit vmd views [list $ubq]] [dict filter $views key $ubq]
testkit same "command_rebuild_while_driving: the runs cleared" [dict get [racetrack runs] last] {}
testkit same "command_rebuild_while_driving: the mutations" [dict get [racetrack status] mutations] K48R
testkit same "command_name_with_spaces" [racetrack pieces [lindex [molinfo $ubq get name] 0]] [racetrack pieces $ubq]
racetrack input throttle off
racetrack clear
testkit same "command_clear: idle" [dict get [racetrack status] state] idle
mol delete $ubq
testkit done -min 40
