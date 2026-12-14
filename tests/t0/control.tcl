# T0 · the control points of a protein track (smoothing, helix corkscrews,
# widened bends, rounded corners) and the return lift's waypoints, against
# what the website's coasterMath.js made (tests/fixtures/case_*.json).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::track
testkit begin control
set T ::foldpark::track

foreach c [::fptest::cases] {
    set ref [::fptest::fixture $c]
    set in [dict get $ref input]
    set opts [dict get $in options]
    set smoothing [dict get $opts smoothing]
    set loops [dict get $opts helixLoopScale]
    set w [${T}::world [::fptest::structure $c] [dict get $in chainId] $loops]
    set chain [dict get $w chain]
    set cm [${T}::control_points [dict get $chain residues] [dict get $w rawPoints] $smoothing $loops]
    set cp [dict get $cm controlPoints]
    set meta [dict get $cm ctrlMeta]
    set control [dict get $ref control]
    set n [dict get $control nProtein]
    # (the website lifts the track when it would touch the ground; none of these cases does)
    testkit same ${c}_no_lift [dict get $control liftUp] 0
    testkit same ${c}_count [llength $cp] $n
    set refPoints [lrange [dict get $control points] 0 [expr {$n - 1}]]
    testkit near ${c}_points [::fptest::maxdiff $cp $refPoints] 0 1e-6
    set refMeta [lrange [dict get $control meta] 0 [expr {$n - 1}]]
    testkit near ${c}_resFloat [::fptest::maxdiff [lmap m $meta {dict get $m resFloat}] [lmap m $refMeta {lindex $m 0}]] 0 1e-9
    testkit near ${c}_loopWeight [::fptest::maxdiff [lmap m $meta {dict get $m loopWeight}] [lmap m $refMeta {lindex $m 1}]] 0 1e-9
    if {[dict get $opts closeLoop]} {
        set refLift [lrange [dict get $control points] $n end]
        testkit near ${c}_return [::fptest::maxdiff [${T}::return_waypoints $cp] $refLift] 0 1e-6
    }
}
testkit done -min 66
exit 0
