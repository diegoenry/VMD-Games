# T1 · the time budget, on 1UBQ with a soft stretch, 1EMA (221 residues) and
# a chain of 884: a tick of a whole race (the car, the soft road, the camera,
# the ghost, the ball on the protein, the HUD) takes 6 ms or less on average, at
# the start and halfway round; 1EMA is built in 3 s or less, 884 residues in 5;
# 1EMA's rivals are there within 20 s.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-budget-[pid]-[clock clicks]"]
package require racetrack
testkit begin budget
set data [file join $::plugintest::root tests data]
set ::racetrack::drive::Timer 0

# the rivals of the circuit built, waited for; s
proc rivals {} {
    set t0 [clock milliseconds]
    while {[llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]]} { after 20 {set ::waited 1}; vwait ::waited }
    expr {([clock milliseconds] - $t0) / 1000.0}
}

# a tick of a race with everything in it: the mean of 120 at the start and of
# 120 halfway round, the larger; µs. A Mac with other work to do is slower now
# and then: the best of three means is the plugin's.
proc tick_us {} {
    racetrack rival flat-out
    racetrack drive
    racetrack input throttle on
    for {set k 0} {$k < 200} {incr k} { ::racetrack::drive::step 0.016 }
    set whole [expr {[::racetrack::road::mol_of ghost] ne "" && [llength [::racetrack::hud::mols]] == 2 && [::racetrack::road::mol_of marker] ne ""}]
    set most 0
    foreach s [list 60 [expr {[dict get [racetrack status] length] / 2}]] {
        set best 1e9
        for {set try 0} {$try < 3} {incr try} {
            ::racetrack::drive::set_car $s 20.0
            set best [expr {min($best, [lindex [time {::racetrack::drive::step 0.016} 120] 0])}]
        }
        set most [expr {max($most, $best)}]
    }
    racetrack input throttle off
    racetrack stop
    racetrack rival auto
    testkit check "budget_tick: the ghost, the HUD and the ball are in it" {$whole}
    return $most
}

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set s [atomselect $ubq "resid 8 to 14"]
set beta [$s get beta]
$s set beta 90
racetrack build -mol $ubq
$s set beta $beta
$s delete
testkit check "budget_tick: a stretch sways" {[llength [dict get [racetrack::circuit_built] stretches]] >= 1}
rivals
set us [tick_us]
testkit note [format "budget_tick: %.0f µs a tick on 1UBQ with sway (%d stretches)" $us [llength [dict get [racetrack::circuit_built] stretches]]]
testkit check "budget_tick: 6 ms or less" {$us <= 6000}
racetrack clear
mol delete $ubq

set ema [mol new [file join $data 1EMA.pdb] waitfor all]
set t0 [clock milliseconds]
racetrack build -mol $ema
set ms [expr {[clock milliseconds] - $t0}]
testkit note [format "budget_build: 1EMA built in %.2f s (%.0f m)" [expr {$ms / 1000.0}] [dict get [racetrack status] length]]
testkit check "budget_build: 3 s or less" {$ms <= 3000}
set waited [rivals]
testkit note [format "budget_rivals: 1EMA's three rivals in %.1f s" $waited]
testkit check "budget_rivals: 20 s or less" {$waited <= 20}
set us [tick_us]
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
rivals
set us [tick_us]
testkit note [format "budget_tick_long: %.0f µs a tick on 884 residues (%d stretches)" $us [llength [dict get [racetrack::circuit_built] stretches]]]
testkit check "budget_tick_long: 6 ms or less" {$us <= 6000}
# built again, as after a change of mutations or laps, and cleared
set t0 [clock milliseconds]
racetrack build -mol $m -laps 2
set again [expr {[clock milliseconds] - $t0}]
vmdkit job stop -host $::racetrack::drive::RIVALS_HOST
set t0 [clock milliseconds]
racetrack clear
set cleared [expr {[clock milliseconds] - $t0}]
testkit note [format "budget_again: 884 residues built again in %.2f s, cleared in %.2f s" [expr {$again / 1000.0}] [expr {$cleared / 1000.0}]]
testkit check "budget_again: built again in 5 s or less" {$again <= 5000}
testkit check "budget_again: cleared in 0.5 s or less" {$cleared <= 500}
mol delete $m
testkit done -min 12
