# T0 · the ride: seat frames, the cart's physics and the camera poses,
# against what the website's rideCamera.js, coasterMath.js and the camera of
# coasterScene.js made (tests/fixtures/case_*.json).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::track
package require foldpark::ride
testkit begin ride
set R ::foldpark::ride

# The largest difference between two lists of quaternions, q and −q the same.
proc qdiff {a b} {
    set worst 0.0
    foreach p $a q $b {
        set plus [::fptest::maxdiff [list $p] [list $q]]
        set minus [::fptest::maxdiff [list $p] [list [lmap x $q {expr {-$x}}]]]
        set worst [expr {max($worst, min($plus, $minus))}]
    }
    return $worst
}
proc posediff {pose want} {
    ::fptest::maxdiff [lmap k {eye right up back} {dict get $pose $k}] [lmap k {eye right up back} {dict get $want $k}]
}

foreach c [::fptest::cases] {
    set ref [::fptest::fixture $c]
    set in [dict get $ref input]
    set opts [dict get $in options]
    set t [::foldpark::track::build [::fptest::structure $c] [dict get $in chainId] \
        -smoothing [dict get $opts smoothing] -closed [dict get $opts closeLoop]]
    set frames [${R}::seat_frames $t]
    set seat [dict get $ref seat]
    set mine {}
    for {set i 0} {$i < [llength $frames]} {incr i [dict get $seat stride]} { lappend mine [lindex $frames $i] }
    testkit near ${c}_seat_frames [qdiff $mine [dict get $seat quats]] 0 1e-6
    testkit near ${c}_seat_probes [qdiff [lmap p [dict get $seat probes] {${R}::seat_at $t $frames [dict get $p progress]}] \
        [lmap p [dict get $seat probes] {dict get $p quat}]] 0 1e-6

    foreach run [dict get $ref physics] {
        set speed [dict get $run speed]
        set state {u 0}
        set end 0
        set trace {}
        for {set k 1} {$k <= [dict get $run steps]} {incr k} {
            set r [${R}::step $t $state [dict get $run dt] $speed]
            set state [dict get $r state]
            if {$k % 30 == 0} { lappend trace [list [dict get $state u] [dict get $state v]] }
            if {[dict get $r reachedEnd]} { set end 1; break }
        }
        testkit same ${c}_taken_$speed [expr {min($k, [dict get $run steps])}] [dict get $run taken]
        testkit near ${c}_u_$speed [dict get $state u] [dict get $run u] 1e-6
        testkit near ${c}_v_$speed [dict get $state v] [dict get $run v] 1e-6
        testkit near ${c}_trace_$speed [::fptest::maxdiff $trace [dict get $run trace]] 0 1e-6
        testkit same ${c}_end_$speed $end [dict get $run reachedEnd]
    }

    # the website's constant-speed ride ("Cruise")
    set run [dict get $ref cruise]
    set state {u 0}
    set trace {}
    for {set k 1} {$k <= [dict get $run steps]} {incr k} {
        set r [${R}::step $t $state [dict get $run dt] [dict get $run speed] constant]
        set state [dict get $r state]
        if {$k % 30 == 0} { lappend trace [list [dict get $state u] [dict get $state v]] }
        if {[dict get $r reachedEnd]} break
    }
    testkit near ${c}_cruise_u [dict get $state u] [dict get $run u] [expr {1e-9 * abs([dict get $run u])}]
    testkit near ${c}_cruise_v [dict get $state v] [dict get $run v] [expr {1e-9 * abs([dict get $run v])}]
    testkit near ${c}_cruise_trace [::fptest::maxdiff $trace [dict get $run trace]] 0 1e-6

    set worstC 0.0; set worstH 0.0
    foreach p [dict get $ref poses] {
        set worstC [expr {max($worstC, [posediff [${R}::cockpit_pose $t $frames [dict get $p u]] [dict get $p cockpit]])}]
        set worstH [expr {max($worstH, [posediff [${R}::chase_pose $t $frames [dict get $p u]] [dict get $p chase]])}]
    }
    testkit near ${c}_cockpit $worstC 0 1e-6
    testkit near ${c}_chase $worstH 0 1e-6
}

set t [::foldpark::track::build [::fptest::structure 1UBQ_A_s62_c] A]
set frames [${R}::seat_frames $t]
set prev [${R}::chase_pose $t $frames 0.30]
set cold [${R}::chase_pose $t $frames 0.31]
set damped [${R}::chase_pose $t $frames 0.31 $prev 0.016666666666666666]
set moved [::foldpark::vec::dist [dict get $damped eye] [dict get $prev eye]]
testkit check chase_damped_moves {$moved > 0}
testkit check chase_damped_behind {[::foldpark::vec::dist [dict get $damped eye] [dict get $cold eye]] < [::foldpark::vec::dist [dict get $prev eye] [dict get $cold eye]]}
set cf [${R}::cart_frame $t 0.5]
testkit near cart_frame_unit [::foldpark::vec::len [dict get $cf forward]] 1.0 1e-12
testkit err ride_cruise_bad_mode {${R}::step $t {u 0} 0.016 1.0 sideways} *sideways* {FOLDPARK VALUE*}
# given the track's sample at u (the player has it), each makes what it makes alone
set u 0.31
set s [::foldpark::track::sample $t $u]
set state [dict create u $u v 14.0]
testkit same ride_step_given_the_sample [${R}::step $t $state 0.02 1.0 physics $s] [${R}::step $t $state 0.02 1.0]
testkit same ride_cockpit_given_the_sample [${R}::cockpit_pose $t $frames $u $s] [${R}::cockpit_pose $t $frames $u]
testkit same ride_chase_given_the_sample [${R}::chase_pose $t $frames $u $prev 0.02 $s] [${R}::chase_pose $t $frames $u $prev 0.02]
testkit same ride_cart_given_the_sample [${R}::cart_frame $t $u $s] [${R}::cart_frame $t $u]
testkit done -min 242
