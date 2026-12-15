# T0 · the car (lib/physics.tcl): throttle, brake, rolling and steering;
# sliding wide where a bend asks more grip than the road has; leaving the
# road; jumps made and missed; gates; the run's time.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack::stage
package require racetrack::physics
testkit begin physics
set P ::racetrack::physics

# A synthetic stage: L m of road at curvature k, with gaps {ramp len} each.
proc flat_stage {L {k 0.0} {gaps {}}} {
    set n [expr {int($L) + 1}]
    set hs [lrepeat $n 0.0]
    set kind [lrepeat $n road]
    set gd {}
    set tn [expr {tan(6 * acos(-1) / 180)}]
    foreach g $gaps {
        lassign $g ramp len
        set lip [expr {$ramp + 12.0}]; set land [expr {$lip + $len}]
        for {set i [expr {int(ceil($ramp))}]} {$i < $land && $i < $n} {incr i} {
            if {$i < $lip} {
                lset kind $i ramp; lset hs $i [expr {$tn * ($i - $ramp)}]
            } else {
                lset kind $i break; lset hs $i [expr {12 * $tn * (1 - ($i - $lip) / $len)}]
            }
        }
        lappend gd [dict create after 0 missing 1 ramp $ramp lip $lip land $land len $len]
    }
    dict create length [expr {double($L)}] xs [lmap i [lrepeat $n 0] {incr x}] ys [lrepeat $n 0.0] hs $hs \
        ths [lrepeat $n 0.0] ks [lrepeat $n $k] bths [lrepeat $n 0.0] res [lrepeat $n 0] kind $kind \
        rs {} start 40.0 finish [expr {$L - 80.0}] gaps $gd turns {} notes {}
}
proc run {car input stage secs {dt 0.01} {grip ""}} {
    set events {}
    for {set t 0} {$t < round($secs / $dt)} {incr t} {
        set car [::racetrack::physics::step $car $input $stage $dt $grip]
        lappend events {*}[dict get $car events]
    }
    dict set car allevents $events
    return $car
}
proc kinds {car} { lmap e [dict get $car allevents] {lindex $e 0} }
set ON {throttle 1 brake 0 steer 0}
set OFF {throttle 0 brake 0 steer 0}

set st [flat_stage 2000]
set c [${P}::new $st]
testkit same "new: on the grid, 10 m before the start line" [list [dict get $c s] [dict get $c v] [dict get $c d]] {30.0 0.0 0.0}
set c [run $c $ON $st 1.0]
testkit near "phys_throttle: 7 m/s² from rest" [dict get $c v] 7.0 0.05
set c [run $c $ON $st 10.0]
testkit near "phys_throttle: capped at 32 m/s" [dict get $c v] 32.0 1e-9
set c [dict replace [${P}::new $st] v 20.0]
testkit near "phys_brake_roll: brake and rolling, 15.2 m/s²" [dict get [run $c {throttle 0 brake 1 steer 0} $st 1.0] v] 4.8 0.05
testkit near "phys_brake_roll: rolling 1.2 m/s²" [dict get [run $c $OFF $st 1.0] v] 18.8 0.05
testkit near "phys_steer_scaled: a stopped car does not slide" [dict get [run [${P}::new $st] {throttle 0 brake 0 steer 1} $st 0.5] d] 0.0 1e-12
set c [dict replace [${P}::new $st] v 12.0]
testkit near "phys_steer_scaled: 5 m/s across from 12 m/s" [dict get [run $c {throttle 0 brake 0 steer 1} $st 0.5] d] 2.5 0.1

# bends: radius 14 m, turning left
set bend [flat_stage 4000 [expr {1 / 14.0}]]
set c [dict replace [${P}::new $bend] v 20.0]
for {set t 0} {$t < 50} {incr t} { set c [${P}::step [dict replace $c v 20.0] $OFF $bend 0.01 ""] }
testkit check "phys_slide: at 20 m/s on a 14 m bend the car slides out (right, + d)" {[dict get $c u] > 0.5 && [dict get $c d] > 0.05}
set c [dict replace [${P}::new $bend] v 10.0]
for {set t 0} {$t < 50} {incr t} { set c [${P}::step [dict replace $c v 10.0] $OFF $bend 0.01 ""] }
testkit near "phys_slide: at 10 m/s it holds (7.1 m/s² under 9)" [dict get $c u] 0.0 1e-12
set c [dict replace [${P}::new $bend] v 10.0]
for {set t 0} {$t < 50} {incr t} { set c [${P}::step [dict replace $c v 10.0] $OFF $bend 0.01 {apply {{s} { return 0.4 }}}] }
testkit check "phys_slip_flex: on a slippery stretch it slides at 10 m/s" {[dict get $c u] > 0.1}

# off the road
set c [dict replace [${P}::new $st] v 15.0 d 3.5]
set c [run $c {throttle 0 brake 0 steer 1} $st 0.2]
testkit same "phys_off: put back on the centre line, stopped" [list [dict get $c d] [dict get $c v]] {0.0 0.0}
testkit same "phys_off: an event" [lsearch -inline [kinds $c] off] off
testkit near "phys_off: 2 s added" [dict get $c penalty] 2.0 1e-12

# jumps
set gst [flat_stage 2000 0.0 {{500.0 24.0}}]
set c [dict replace [${P}::new $gst] s [${P}::restart_s $gst 510.0]]
testkit near "restart_s: 60 m before the ramp" [dict get $c s] 440.0 1e-12
set c [run $c $ON $gst 6.0]
testkit same "phys_jump_made: full throttle from the restart point clears 24 m" [lsearch -all -inline -regexp [kinds $c] {jump|land|fall}] {jump land}
testkit check "phys_jump_made: beyond the break" {[dict get $c s] > 536.0}
set sst [flat_stage 2000 0.0 {{500.0 8.0}}]
set c [dict replace [${P}::new $sst] s 511.5 v 10.0 z [::racetrack::stage::height $sst 511.5] started 1]
set c [run $c $OFF $sst 2.0]
testkit same "phys_jump_missed: at 10 m/s the car falls short of 8 m" [lsearch -all -inline -regexp [kinds $c] {jump|land|fall}] {jump fall}
testkit near "phys_jump_missed: back 60 m before the ramp" [dict get $c s] 440.0 1e-9
testkit near "phys_jump_missed: 2 s added" [dict get $c penalty] 2.0 1e-12
testkit same "phys_jump_missed: stopped on the ground" [list [dict get $c v] [dict get $c air]] {0.0 0}

# gates
set gates [list [dict create label K48R s 100.0 d 0.0 state open] [dict create label I23K s 120.0 d 2.2 state open]]
set c [${P}::new $st $gates]
set c [dict replace $c s 90.0 v 20.0]
set c [run $c $OFF $st 2.0]
testkit same "phys_gates: through the first, the second missed" [lmap g [dict get $c gates] {dict get $g state}] {through missed}
testkit same "phys_gates: their events" [lsearch -all -inline -index 0 [dict get $c allevents] gate] {{gate K48R through} {gate I23K missed}}
testkit near "phys_gates: 1 s off" [dict get $c bonus] 1.0 1e-12
testkit near "phys_gates: 2 s on" [dict get $c penalty] 2.0 1e-12
set c [run $c $OFF $st 1.0]
testkit same "phys_gates: each judged once" [llength [lsearch -all -index 0 [dict get $c allevents] gate]] 0

# the run's time
set c [run [${P}::new $st] $OFF $st 1.0]
testkit near "phys_run_time: no clock before the first throttle" [dict get $c clock] 0.0 1e-12
set c [run $c $ON $st 1.0]
testkit near "phys_run_time: the clock runs" [dict get $c clock] 1.0 1e-9
set c [dict replace $c penalty 2.0 bonus 1.0]
testkit near "phys_run_time: clock + penalties − bonuses" [${P}::run_time $c] 2.0 1e-9

# the finish
set fst [flat_stage 300]
set c [dict replace [${P}::new $fst] s 210.0 v 20.0 started 1]
set c [run $c $ON $fst 1.0]
set fin [lsearch -inline -index 0 [dict get $c allevents] finish]
testkit check "phys_finish: an event with the time" {[llength $fin] == 2 && [lindex $fin 1] > 0}
testkit same "phys_finish: finished" [dict get $c finished] 1
set v0 [dict get $c v]
set c [run $c $ON $fst 0.5]
testkit check "phys_finish: throttle does nothing after it" {[dict get $c v] < $v0}
set c [run $c $ON $fst 30.0]
testkit same "phys_finish: stopped at the end" [list [dict get $c s] [dict get $c v]] {300.0 0.0}
set clock [dict get $c clock]
testkit near "phys_finish: the clock stopped" [dict get [run $c $ON $fst 1.0] clock] $clock 1e-12

# a long tick
set c [dict replace [${P}::new $st] v 10.0]
testkit same "phys_dt_clamped: a 1 s tick moves as a 0.05 s one" [dict get [${P}::step $c $ON $st 1.0 ""] s] [dict get [${P}::step $c $ON $st 0.05 ""] s]
testkit done -min 34
