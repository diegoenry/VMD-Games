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
testkit check "budget_tick: a stretch sways" {[llength [dict get [racetrack::circuit_built] stretches]] >= 1}
racetrack drive
racetrack input throttle on
for {set k 0} {$k < 200} {incr k} { ::racetrack::drive::step 0.016 }
set us [lindex [time {::racetrack::drive::step 0.016} 120] 0]
testkit note [format "budget_tick: %.0f µs a tick on 1UBQ with sway (%d stretches)" $us [llength [dict get [racetrack::circuit_built] stretches]]]
testkit check "budget_tick: 6 ms or less" {$us <= 6000}
racetrack input throttle off
racetrack stop
racetrack clear
mol delete $ubq

# a tick on a chain: the mean of 120, driving from the start; µs
proc tick_us {m} {
    racetrack drive
    racetrack input throttle on
    for {set k 0} {$k < 200} {incr k} { ::racetrack::drive::step 0.016 }
    set us [lindex [time {::racetrack::drive::step 0.016} 120] 0]
    ::racetrack::drive::set_car [expr {[dict get [racetrack status] length] / 2}] 20.0
    set us2 [lindex [time {::racetrack::drive::step 0.016} 60] 0]
    racetrack input throttle off
    racetrack stop
    expr {max($us, $us2)}
}

set ema [mol new [file join $data 1EMA.pdb] waitfor all]
set t0 [clock milliseconds]
racetrack build -mol $ema
set ms [expr {[clock milliseconds] - $t0}]
testkit note [format "budget_build: 1EMA built in %.2f s (%.0f m)" [expr {$ms / 1000.0}] [dict get [racetrack status] length]]
testkit check "budget_build: 10 s or less" {$ms <= 10000}
set us [tick_us $ema]
testkit note [format "budget_tick_ema: %.0f µs a tick on 1EMA (%d stretches)" $us [llength [dict get [racetrack::circuit_built] stretches]]]
testkit check "budget_tick_ema: 6 ms or less" {$us <= 6000}
racetrack clear
mol delete $ema

# 1EMA's chain 4 times in one chain (884 residues), written to tests/out
set ch [open [file join $data 1EMA.pdb]]
set lines [lsearch -all -inline -regexp [split [read $ch] \n] {^ATOM  }]
close $ch
set big [file join $::plugintest::out budget-big4.pdb]
set out [open $big w]
set serial 1
for {set k 0} {$k < 4} {incr k} {
    foreach l $lines {
        if {[string index $l 21] ne "A"} continue
        scan [string trim [string range $l 22 25]] %d resid
        set x [expr {[string trim [string range $l 30 37]] + 60.0 * $k}]
        puts $out [format "%-6s%5d %s%4d%s%8.3f%s" ATOM $serial [string range $l 12 21] [expr {$resid + 300 * $k}] [string range $l 26 29] $x [string range $l 38 end]]
        incr serial
    }
}
puts $out END
close $out
set m [mol new $big waitfor all]
set t0 [clock milliseconds]
racetrack build -mol $m
set ms [expr {[clock milliseconds] - $t0}]
testkit note [format "budget_build_long: 884 residues built in %.2f s (%.0f m)" [expr {$ms / 1000.0}] [dict get [racetrack status] length]]
testkit check "budget_build_long: 5 s or less" {$ms <= 5000}
set us [tick_us $m]
testkit note [format "budget_tick_long: %.0f µs a tick on 884 residues (%d stretches)" $us [llength [dict get [racetrack::circuit_built] stretches]]]
testkit check "budget_tick_long: 6 ms or less" {$us <= 6000}
racetrack clear
mol delete $m
testkit done -min 6
