# T0 · the guided tour's runner (the website's guidedRide.js), over a fake
# player and scene that record what they are asked: the first stop seen
# wide, a ride to the next stop and the stop reached, the jump to a
# contact's partner and back, the end clearing the pair line.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::guide
testkit begin guide
set G ::foldpark::guide

set track [::foldpark::track::build [::fptest::structure 1UBQ_A_s62_c] A]
set stops [::foldpark::tour::stops $track]

# the fakes: a player at u, in a state and a camera; the calls recorded
array set ::fake {u 0.0 prevU 0.0 state built camera cockpit}
set ::calls {}
set ::listener ""
proc ::foldpark::player::track {} { return $::track }
proc ::foldpark::player::status {} {
    dict create state $::fake(state) u $::fake(u) prevU $::fake(prevU) camera $::fake(camera)
}
proc ::foldpark::player::board {} { lappend ::calls board; set ::fake(state) riding }
proc ::foldpark::player::resume {} { lappend ::calls resume; set ::fake(state) riding }
proc ::foldpark::player::pause_ride {} { lappend ::calls pause; if {$::fake(state) eq "riding"} { set ::fake(state) paused } }
proc ::foldpark::player::seek_to {u} { lappend ::calls [list seek $u]; set ::fake(u) $u }
proc ::foldpark::player::camera {mode} { lappend ::calls [list camera $mode]; set ::fake(camera) $mode }
proc ::foldpark::player::on {cmd} { set ::listener $cmd; return tok1 }
proc ::foldpark::player::off {token} { set ::listener ""; return 1 }
proc ::foldpark::scene::pair {a {b ""}} { lappend ::calls [list pair $a $b] }

proc stop_u {i} { dict get [lindex $::stops $i] u }
proc wide {i} {
    expr {$i == 0 || [dict get [lindex $::stops $i] partnerU] ne "" || $i == [llength $::stops] - 1}
}

${G}::start
set st [${G}::state]
testkit same guide_start_active [list [dict get $st active] [dict get $st index] [dict get $st count]] [list 1 0 [llength $stops]]
testkit check guide_start_visits_first_wide {[list camera overview] in $::calls && [list seek [stop_u 0]] in $::calls && "board" in $::calls}
testkit same guide_start_paused $::fake(state) paused
testkit same guide_start_listens $::listener ::foldpark::guide::Heard
testkit same guide_stop_card [dict get $st stop] [lindex $stops 0]

# Ride ▶: riding toward stop 2, the chase camera; the stop reached when u passes it
set ::calls {}
${G}::travel
testkit same guide_travel_target [dict get [${G}::state] target] 1
testkit check guide_travel_rides {"resume" in $::calls && [list camera chase] in $::calls}
# paused on the way, Ride ▶ (or Space) goes on toward the same stop
::foldpark::player::pause_ride
set ::calls {}
${G}::travel
testkit same guide_travel_paused_resumes [list $::calls $::fake(state) [dict get [${G}::state] target]] {resume riding 1}
set ::fake(prevU) [expr {[stop_u 1] - 0.01}]
set ::fake(u) [expr {[stop_u 1] - 0.005}]
testkit same guide_advance_not_yet [${G}::advance $::fake(prevU)] 0
set ::fake(u) [expr {[stop_u 1] + 0.001}]
set ::calls {}
{*}$::listener tick [::foldpark::player::status]
set st [${G}::state]
testkit same guide_travel_then_advance [list [dict get $st index] [dict get $st target]] {1 -1}
testkit check guide_advance_camera {[list camera [expr {[wide 1] ? "overview" : "chase"}]] in $::calls}
testkit check guide_advance_seeks {[list seek [stop_u 1]] in $::calls}

# the contact stop: its pair line, the jump to the partner and back
set ci [lsearch -exact [lmap s $stops {dict get $s kind}] contact]
testkit check guide_has_contact_stop {$ci >= 0}
${G}::visit $ci
set want [lindex $stops $ci]
set ::calls {}
${G}::pair
set st [${G}::state]
testkit same guide_pair_toggles [dict get $st partner] 1
testkit check guide_pair_seeks_partner {[list seek [dict get $want partnerU]] in $::calls}
testkit check guide_pair_keeps_camera {[lsearch -index 0 $::calls camera] < 0}
set line [lindex [lsearch -inline -index 0 $::calls pair] 1]
testkit check guide_pair_drawn {[llength $line] == 3}
${G}::pair
testkit same guide_pair_back [dict get [${G}::state] partner] 0

# skip while travelling visits the target at once
${G}::visit 0
${G}::travel
${G}::skip
testkit same guide_skip [dict get [${G}::state] index] 1
${G}::back
testkit same guide_back [dict get [${G}::state] index] 0
${G}::next
testkit same guide_next [dict get [${G}::state] index] 1

set ::calls {}
${G}::end
testkit check guide_end_clears_pair {[list pair "" ""] in $::calls}
testkit same guide_end_inactive [dict get [${G}::state] active] 0
testkit same guide_end_unlistens $::listener ""
testkit err guide_needs_track {proc ::foldpark::player::track {} {return ""}; ${G}::start} * {FOLDPARK STATE*}
testkit done -min 25
