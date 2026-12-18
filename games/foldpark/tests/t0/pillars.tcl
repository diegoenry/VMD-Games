# T0 · the pillars' sites, as the website's _buildSupportColumns
# (coasterScene.js) chooses them: one every max(12, round(26 / ds))
# samples, under the central rail (0.42 below the centre line); none below
# y 1.2 or above 95; none where another part of the track, more than 18
# samples away and checked every 4th sample, passes within 2.2 below it.
# Hand-made tracks: only points, normals, M and ds are read.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::scene
testkit begin pillars
set S ::foldpark::scene

# A track of M samples ds apart whose sample i is at [point i], facing up.
proc track_of {M ds point} {
    set points {}
    for {set i 0} {$i < $M} {incr i} { lappend points [{*}$point $i] }
    dict create M $M ds $ds points $points normals [lrepeat $M {0 1 0}]
}
proc level {y i} { list [expr {double($i)}] $y 0.0 }

# the step: max(12, round(26 / ds)); the anchor 0.42 under the point
set t [track_of 200 1.0 {level 10.0}]
set want {}
for {set i 0} {$i < 200} {incr i 26} { lappend want [list [expr {double($i)}] 9.58 0.0] }
testkit near pillars_step [::fptest::maxdiff [${S}::pillar_sites $t] $want] 0 1e-12
testkit same pillars_step_count [llength [${S}::pillar_sites $t]] 8
testkit same pillars_step_fine [llength [${S}::pillar_sites [track_of 200 0.5 {level 10.0}]]] 4
testkit same pillars_step_least [llength [${S}::pillar_sites [track_of 200 3.0 {level 10.0}]]] 17

# the heights: an anchor below 1.2 or above 95 has none
proc steps {i} {
    if {$i < 26} { return [list [expr {double($i)}] 1.5 0.0] }
    if {$i < 52} { return [list [expr {double($i)}] 100.0 0.0] }
    list [expr {double($i)}] 1.62 0.0
}
testkit near pillars_height_bounds [::fptest::maxdiff [${S}::pillar_sites [track_of 60 1.0 steps]] {{52.0 1.2 0.0}}] 0 1e-12

# blocked: the track comes back 15 below itself (sample i ≥ 60 at x 119 − i);
# the site above the lower part (26) is skipped, the site whose lower
# neighbour is within 18 samples (52) is not; 78 and 104 are on the lower part
proc back {i} {
    if {$i < 60} { return [list [expr {double($i)}] 20.0 0.0] }
    list [expr {119.0 - $i}] 5.0 0.0
}
set sites [${S}::pillar_sites [track_of 120 1.0 back]]
testkit near pillars_blocked [::fptest::maxdiff [lmap s $sites { lindex $s 0 }] {0.0 52.0 41.0 15.0}] 0 1e-12

# only every 4th sample is checked: a lone low point at 61 blocks nothing, at 60 it does
proc dip {at i} {
    if {$i == $at} { return {26.0 5.0 0.0} }
    list [expr {double($i)}] 20.0 0.0
}
testkit same pillars_blocked_every_4th [lmap s [${S}::pillar_sites [track_of 100 1.0 {dip 61}]] { lindex $s 0 }] \
    {0.0 26.0 52.0 78.0}
testkit same pillars_blocked_on_a_4th [lmap s [${S}::pillar_sites [track_of 100 1.0 {dip 60}]] { lindex $s 0 }] \
    {0.0 52.0 78.0}
testkit done -min 7
