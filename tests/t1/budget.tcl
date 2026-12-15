# T1 · the time budget: a tick (the car, the sway redrawn, the camera) on
# 1UBQ with a flexible stretch takes 6 ms or less on average; building
# 1EMA (238 residues) takes 10 s or less.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack
testkit begin budget
set data [file join $::plugintest::root tests data]
set ::racetrack::drive::Timer 0

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set s [atomselect $ubq "resid 8 to 14"]
set beta [$s get beta]
$s set beta 90
racetrack build -mol $ubq
$s set beta $beta
$s delete
testkit check "budget_tick: a stretch sways" {[llength [dict get [racetrack::stage_built] stretches]] >= 1}
racetrack drive
racetrack input throttle on
::racetrack::drive::step 0.016
set us [lindex [time {::racetrack::drive::step 0.016} 120] 0]
testkit note [format "budget_tick: %.0f µs a tick on 1UBQ with sway (%d stretches)" $us [llength [dict get [racetrack::stage_built] stretches]]]
testkit check "budget_tick: 6 ms or less" {$us <= 6000}
racetrack input throttle off
racetrack stop
racetrack clear
mol delete $ubq

set ema [mol new [file join $data 1EMA.pdb] waitfor all]
set t0 [clock milliseconds]
racetrack build -mol $ema
set ms [expr {[clock milliseconds] - $t0}]
testkit note [format "budget_build: 1EMA built in %.2f s (%.0f m)" [expr {$ms / 1000.0}] [dict get [racetrack status] length]]
testkit check "budget_build: 10 s or less" {$ms <= 10000}
racetrack clear
mol delete $ema
testkit done -min 3
