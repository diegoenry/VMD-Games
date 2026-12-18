# T1 · the HUD in VMD: in its corners whatever the window's shape, still while
# the camera and the mouse move, showing what the status says, gone after a race.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-hud-[pid]-[clock clicks]"]
package require racetrack
testkit begin hud
set data [file join $::plugintest::repo tests data]
set ::racetrack::drive::Timer 0
proc st {key} { dict get [racetrack status] $key }
proc steps {n {dt 0.016}} { for {set k 0} {$k < $n} {incr k} { ::racetrack::drive::step $dt } }
proc hud {} { vmdkit vmd owned racetrack/hud -host RaceTrack }
proc live {} { vmdkit vmd owned racetrack/hudlive -host RaceTrack }
proc shapes {m} { lmap i [graphics $m list] { graphics $m info $i } }
proc texts {} { lmap s [concat [shapes [hud]] [shapes [live]]] { if {[lindex $s 0] ne "text"} continue; lindex $s 2 } }
# every corner, end and centre drawn
proc points {m} {
    concat {*}[lmap s [shapes $m] {
        switch -- [lindex $s 0] {
            triangle { lrange $s 1 3 }
            line { lrange $s 1 2 }
            sphere - text { lrange $s 1 1 }
            default { continue }
        }
    }]
}
proc matrices {m} { molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix} }

set cll [mol new [file join $data 1CLL.pdb] waitfor all]
set ema [mol new [file join $data 1EMA.pdb] waitfor all]
mol top $cll
racetrack build -mol $cll
testkit same "hud_gone: none before a race" [list [hud] [live]] {{} {}}
racetrack drive
testkit same "hud_text: the lights" [expr {"3" in [texts]}] 1
foreach shape {{1100 700 6 -2} {600 900 6 -2} {1600 500 6 -2} {1100 700 4 -1}} {
    lassign $shape w h dh dd
    display resize $w $h; display height $dh; display distance $dd
    # (text mode has no window to resize: the HUD takes the size VMD gives)
    set ::racetrack::hud::Window [list $w $h]
    steps 12
    set L [::racetrack::hud::layout $w $h $dh $dd]
    set out 0; set right -9
    foreach p [concat [points [hud]] [points [live]]] {
        lassign $p x y
        if {abs($x) > [dict get $L hw] || abs($y) > [dict get $L hh]} { incr out }
        set right [expr {max($right, $x)}]
    }
    testkit same "hud_corners: $shape: nothing off the screen" $out 0
    testkit check "hud_corners: $shape: the maps at its right edge" {$right > 0.95 * [dict get $L hw]}
}
# the times and the speed on panels of their own: whatever is behind them, they can be read
proc off_panel {} {
    set black 0; set boxes {}
    foreach s [shapes [hud]] {
        if {[lindex $s 0] eq "color"} { set black [expr {[lindex $s 1] in {black 16}}] }
        if {$black && [lindex $s 0] eq "triangle"} { lappend boxes [lrange $s 1 3] }
    }
    set out {}
    set letter [expr {$::racetrack::hud::LETTER * [dict get $::racetrack::hud::Drawn layout hh]}]
    foreach s [shapes [live]] {
        if {[lindex $s 0] ne "text"} continue
        lassign [lindex $s 1] x y
        if {$x > -0.25 * [dict get $::racetrack::hud::Drawn k]} continue
        set right [expr {$x + [string length [lindex $s 2]] * $letter * [dict get [lrange $s 3 end] size]}]
        set on 0
        foreach b $boxes {
            set xs [lsort -real [lmap p $b {lindex $p 0}]]; set ys [lsort -real [lmap p $b {lindex $p 1}]]
            if {$x >= [lindex $xs 0] && $right <= [lindex $xs end] && $y >= [lindex $ys 0] && $y <= [lindex $ys end]} { set on 1 }
        }
        if {!$on} { lappend out [lindex $s 2] }
    }
    return $out
}
# (with a best race and a rival on it too, and a gap of minutes)
set words {}
foreach {state gap} {lights "" racing -123.456} {
    set st [dict replace [racetrack status] state $state best 754.32 rival flat-out gap $gap time 754.32 v 60]
    ::racetrack::hud::refresh $st "" [incr ::later 100]
    lappend words [llength [texts]] {*}[off_panel]
}
testkit same "hud_readable: every word of the times and the speed on a panel" $words {7 7}
# small: what the panels cover of the screen, and letters that can still be read
set ::racetrack::hud::Window {1200 800}
display height 6; display distance -2
steps 12
set sum 0.0
foreach b [dict values [::racetrack::hud::Places]] { lassign $b x0 y0 x1 y1; set sum [expr {$sum + ($x1 - $x0) * ($y1 - $y0)}] }
set L [dict get $::racetrack::hud::Drawn layout]
set share [expr {100 * $sum / (4 * [dict get $L hw] * [dict get $L hh])}]
testkit check "hud_small: the panels cover [format %.1f $share]% of the screen (they covered 19)" {$share < 6}
set least [tcl::mathfunc::min {*}[lmap s [concat [shapes [hud]] [shapes [live]]] { if {[lindex $s 0] ne "text"} continue; dict get [lrange $s 3 end] size }]]
testkit check "hud_small: no letter smaller than half VMD's own" {$least >= 0.49}
set ::racetrack::hud::Window ""
display height 6; display distance -2
steps 200
set still [list [matrices [hud]] [matrices [live]]]
steps 30
racetrack pause
rotate y by 30; scale by 2; translate by 0.1 0.2 0
testkit same "hud_still: by the camera and by the mouse" [list [matrices [hud]] [matrices [live]]] $still
racetrack drive

# the dots and the words
set n [st length]
::racetrack::drive::set_car [expr {$n + $n / 2}] 20
steps 8
set map [dict get $::racetrack::hud::Drawn map]
set want [::racetrack::hud::onto $map [lindex [dict get [racetrack::circuit_built] circuit P] [expr {$n / 2}]]]
set best 9
foreach s [shapes [live]] {
    if {[lindex $s 0] ne "sphere"} continue
    lassign [lindex $s 1] x y
    set best [expr {min($best, hypot($x - [lindex $want 0], $y - [lindex $want 1]))}]
}
testkit near "hud_dot: the car halfway round" $best 0 [expr {0.015 * [dict get $::racetrack::hud::Drawn k]}]
set said [texts]
testkit check "hud_text: the lap" {"LAP 2/2" in $said}
set kmh [lindex [lsearch -inline $said "* km/h"] 0]
testkit near "hud_text: the speed" $kmh [expr {3.6 * [st v]}] 3
testkit check "hud_text: where, as status says" {[string trim "[st residue]  [st element]"] in $said}
proc marks {m color} { llength [lsearch -all -exact [lmap s [shapes $m] { if {[lindex $s 0] ne "color"} continue; lindex $s 1 }] $color] }
testkit same "hud_marks: 1CLL's 7 loops and no jump" [dict get $::racetrack::hud::Drawn marks] {loop 7 jump 0}

# a fall
set jumpy 0
::racetrack::drive::set_car [expr {2 * $n - 400}] 5
set loop [lindex [dict get [racetrack::circuit_built] circuit stands] 0 1]
::racetrack::drive::set_car [expr {$n + $loop - 1}] 8
steps 120
testkit check "hud_text: a fall says why" {"FELL: TOO SLOW" in [texts]}
steps 140
testkit check "hud_text: for 2 seconds" {"FELL: TOO SLOW" ni [texts]}

# the fence: it takes most of the speed, and says so
::racetrack::drive::set_car [expr {$n + 60}] 25 6.7
racetrack input left on
steps 40
racetrack input left off
testkit check "hud_text: the fence says so" {"INTO THE FENCE" in [texts]}

# the maps off and on
testkit same "hud_map: on at first" [racetrack map] on
set many [llength [graphics [hud] list]]
racetrack map off
testkit check "hud_map: off" {[racetrack map] eq "off" && [llength [graphics [hud] list]] < $many / 4}
racetrack map on
testkit same "hud_map: on again" [llength [graphics [hud] list]] $many
testkit err "hud_map: on or off" { racetrack map maybe } "*on or off*" {RACETRACK VALUE*}

# the finish
::racetrack::drive::set_car [expr {2 * $n - 5}] 30
steps 20
testkit same "hud_text: the finish, its time and its medal" [st state] finished
set said [texts]
testkit check "hud_text: the card" {"FINISH" in $said && [::racetrack::hud::clock_words [st time]] in $said}
racetrack camera overview
testkit same "hud_gone: not in the overview camera" [list [hud] [live]] {{} {}}
racetrack camera chase
testkit check "hud_gone: back with the chase camera" {[hud] ne ""}
racetrack stop
testkit same "hud_gone: nor after a race" [list [hud] [live]] {{} {}}
racetrack build -mol $ema
racetrack drive
testkit same "hud_marks: 1EMA's jumps and no loop" [dict get $::racetrack::hud::Drawn marks] [list loop 0 jump [st jumps]]
steps 200
set status [racetrack status]
set us [lindex [time {::racetrack::hud::refresh $status $::racetrack::drive::GhostSpot [incr ::tick]} 100] 0]
testkit note [format "hud_time: %.0f µs a tick" $us]
testkit check "hud_time: 1.5 ms or less" {$us <= 1500}
racetrack stop
racetrack clear
mol delete $cll; mol delete $ema
testkit done -min 32
