# T0 · vectors, quaternions and three.js's curves, against what three.js
# itself computed (tests/fixtures/curves.json, tools/reference_tracks.mjs).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::vec
package require foldpark::curve
testkit begin curve
set V ::foldpark::vec
set C ::foldpark::curve
set ref [::fptest::json curves.json]

proc scaled {points L} { lmap p $points { lmap x $p {expr {$x / $L}} } }

foreach c [dict get $ref curves] {
    set name [dict get $c name]
    set cv [${C}::catmull [dict get $c points] [dict get $c closed] [dict get $c divisions]]
    set L [dict get $c length]
    testkit near ${name}_length [${C}::length $cv] $L [expr {1e-12 * $L}]
    set lengths [dict get $cv lengths]
    set mine [lmap i [dict get $c lengthIndex] {expr {[lindex $lengths $i] / $L}}]
    set want [lmap l [dict get $c lengths] {expr {$l / $L}}]
    testkit near ${name}_lengths [::fptest::maxdiff $mine $want] 0 1e-9
    testkit near ${name}_spaced [::fptest::maxdiff [scaled [${C}::spaced $cv 97] $L] [scaled [dict get $c spaced] $L]] 0 1e-9
    set got {}; set want {}
    foreach pair [dict get $c utot] {
        lappend got [${C}::u_to_t $cv [lindex $pair 0]]
        lappend want [lindex $pair 1]
    }
    testkit near ${name}_utot [::fptest::maxdiff $got $want] 0 1e-12
    set got {}; set want {}
    foreach pair [dict get $c points_at] {
        lappend got [${C}::point $cv [lindex $pair 0]]
        lappend want [lindex $pair 1]
    }
    testkit near ${name}_point [::fptest::maxdiff [scaled $got $L] [scaled $want $L]] 0 1e-9
    set got {}; set want {}
    foreach pair [dict get $c tangent] {
        lappend got [${C}::tangent $cv [lindex $pair 0]]
        lappend want [lindex $pair 1]
    }
    testkit near ${name}_tangent [::fptest::maxdiff $got $want] 0 1e-9
}

foreach b [dict get $ref beziers] {
    set name [dict get $b name]
    set cv [${C}::bezier {*}[dict get $b points]]
    set L [dict get $b length]
    testkit near ${name}_length [${C}::length $cv] $L [expr {1e-12 * $L}]
    set got {}; set want {}
    foreach pair [dict get $b at] {
        lappend got [${C}::point $cv [lindex $pair 0]]
        lappend want [lindex $pair 1]
    }
    testkit near ${name}_point [::fptest::maxdiff $got $want] 0 1e-9
}

set k 0
foreach s [dict get $ref slerps] {
    testkit near slerp_$k [::fptest::maxdiff [list [${V}::q_slerp [dict get $s a] [dict get $s b] [dict get $s t]]] \
        [list [dict get $s out]]] 0 1e-12
    incr k
}

testkit same jsround_neg [${V}::jsround -2.5] -2.0
testkit same jsround_pos [${V}::jsround 2.5] 3.0
testkit near emod_neg [${V}::emod -0.25 1] 0.75 0
testkit same norm_zero [${V}::norm {0 0 0}] {0.0 0.0 0.0}
set q [${V}::q_from_basis {0 0 1} {1 0 0} {0 1 0}]
testkit near basis_roundtrip [::fptest::maxdiff [${V}::q_basis $q] {{0 0 1} {1 0 0} {0 1 0}}] 0 1e-15
testkit near rotate_axis_angle [::fptest::maxdiff [list [${V}::q_rotate [${V}::q_axis_x 0.7] {0 1 0}]] \
    [list [${V}::axis_angle {0 1 0} {1 0 0} 0.7]]] 0 1e-15
testkit same smoothstep_low [${V}::smoothstep 0.1 0.15 0.55] 0
testkit near smoothstep_mid [${V}::smoothstep 0.35 0.15 0.55] 0.5 1e-15
testkit done -min 66
exit 0
