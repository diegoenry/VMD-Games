# T1 · The vessel, the cell and the ships: built in slices, shown as the rules have it, the
# shrink from one to the other, and what a VMD without instances gets.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin worlds
package require odyssey::rules
package require odyssey::camera
package require odyssey::world
set before [list [molinfo list] [material list]]

proc build {} {
    ::odyssey::world::begin
    set worst 0; set n 0
    set t0 [clock milliseconds]
    while {$n < 5000} {
        set t [clock microseconds]
        set done [::odyssey::world::work 8]
        set worst [expr {max($worst, ([clock microseconds] - $t) / 1000.0)}]
        incr n
        if {$done} break
    }
    testkit note "$n slices, the longest [format %.1f $worst] ms, [expr {[clock milliseconds] - $t0}] ms in all"
    list $done $n $worst
}
proc drawn {pattern} {
    set out {}
    dict for {key m} $::odyssey::stage::Mols { if {[string match $pattern $key] && [molinfo $m get drawn]} { lappend out $key } }
    lsort $out
}
proc shapes {key} { set m [::odyssey::stage::id $key]; lmap i [graphics $m list] { graphics $m info $i } }
proc at {course s args} { dict replace [::odyssey::rules::new $course 1 5 3 0] s $s {*}$args }
proc show {st} { ::odyssey::camera::reset; ::odyssey::world::show $st [::odyssey::camera::chase $st 0] 1.0 }
# where a molecule's point is, before the eye (VMD's own four matrices)
proc spot {key p} {
    set q [concat $p 1]
    foreach w {center_matrix rotate_matrix scale_matrix global_matrix} {
        set q [lmap row [lindex [molinfo [::odyssey::stage::id $key] get $w] 0] { expr {[lindex $row 0]*[lindex $q 0] + [lindex $row 1]*[lindex $q 1] + [lindex $row 2]*[lindex $q 2] + [lindex $row 3]*[lindex $q 3]} }]
    }
    lrange $q 0 2
}

::odyssey::stage::begin
testkit same "nothing is built yet" [::odyssey::world::built] 0.0
lassign [build] done n worst
testkit check "built in slices of at most 40 ms, but for the reading of a structure ($worst)" {$done && $n > 10 && $worst < 90}
testkit same "all of it" [list [::odyssey::world::built] [::odyssey::world::work 8]] {1.0 1}

# which world
testkit same "the vessel, up to the fork" [lmap st [list [at 0 10] [at 2 74 made 1] [at 2 80] [at 2 80 made 1]] { ::odyssey::world::part $st }] {0.0 0.0 0.0 0.0}
testkit near "past the fork with air aboard it shrinks" [::odyssey::world::part [at 2 83.5 made 1 route shelter]] 0.5 1e-9
testkit same "and stays small" [lmap st [list [at 2 92.1 made 1 route rapids] [at 3 0] [at 6 50]] { ::odyssey::world::part $st }] {1.0 1.0 1.0}
testkit same "without air it does not" [::odyssey::world::part [at 2 90 made 0 route shelter]] 0.0
show [at 0 10]
testkit check "in the vessel there is no crowd" {[llength [drawn vessel/*]] == 3 && ![llength [drawn crowd/*]]}
show [at 3 10]
testkit check "in the cell there is no vessel" {![llength [drawn vessel/*]] && [llength [drawn crowd/*]] == 6}
show [at 2 83.5 made 1 route shelter]
testkit check "half way something of the next world is seen" {[llength [drawn crowd/*]] || [llength [drawn vessel/*]]}
show [at 2 10]
testkit check "flown again from the start it is the vessel once more" {[llength [drawn vessel/*]] == 3 && ![llength [drawn crowd/*]]}

# things stand where the rules have them, before the eye as the ship is
set st [at 3 5.0]
show $st
lassign [::odyssey::rules::thing $st 0] kind d x y r
set key [lindex [drawn dark/*] 0]
set mid [::odyssey::cell::middle dark]
set a [spot $key $mid]
set pose [::odyssey::camera::chase $st 0]
set to [lmap p [list $x $y [expr {-5.0 - $d}]] e [dict get $pose eye] { expr {$p - $e} }]
set want [lmap v {right up back} { set u [dict get $pose $v]; expr {[lindex $u 0]*[lindex $to 0] + [lindex $u 1]*[lindex $to 1] + [lindex $u 2]*[lindex $to 2]} }]
lset want 2 [expr {[lindex $want 2] + 2}]
testkit check "an obstacle is drawn where the rules have it" {[tcl::mathfunc::max {*}[lmap p $a q $want { expr {abs($p - $q)} }]] < 1e-3}
proc apart {a b} { set n 0.0; foreach p $a q $b { set n [expr {$n + ($p - $q) ** 2}] }; expr {sqrt($n)} }
testkit near "at 20 A a unit" [apart $a [spot $key [lmap m $mid e {20 0 0} { expr {$m + $e} }]]] 1.0 1e-3

# what was passed goes by the camera before it is gone; what was taken is gone at once
set far [lindex [dict get [at 3 0] events] 0 1]
proc after_it {by} { at 3 [expr {$::far + $by}] next 1 }
show [after_it 2]
testkit same "an obstacle just passed is still seen" [llength [drawn dark/*]] 1
::odyssey::world::took [after_it 0] 0
show [after_it 2]
testkit same "one that is gone is not" [llength [drawn dark/*]] 0
::odyssey::world::fresh
show [after_it 12]
testkit same "nor one behind the camera" [drawn dark/0] ""
::odyssey::world::passed [after_it 20]
testkit same "shown again from here, what is behind counts as gone" $::odyssey::world::Taken 0
::odyssey::world::fresh
# the way in: neither world leaves the ship in the dark or inside a molecule
testkit same "the crowd opens round the ship" [lmap p {0.6 0.8 0.99} { lassign [::odyssey::world::Sizes $p] v c; expr {!$v && $c * 6.0 > 1.7} }] {1 1 1}

# enough molecules for every layout: whatever is in sight has one
set short {}
foreach course {3 4 5 6} {
    for {set s 0} {$s < 120} {incr s 3} {
        set st [at $course $s]
        set events [dict get $st events]
        set next 0
        while {$next < [llength $events] && [lindex $events $next 1] < $s} { incr next }
        dict set st next $next
        foreach {kind most} {cell 3 air 2} {
            set n 0
            foreach e [lrange $events $next end] { if {[lindex $e 0] eq $kind && [lindex $e 1] - $s < $::odyssey::world::SIGHT} { incr n } }
            if {$n > $most} { lappend short [list $course $s $kind $n] }
        }
    }
}
testkit same "there are enough for every leg" $short {}

# an untaken oxygen molecule gives way; a taken one turns, darkens and is gone
set st [at 6 0.0]
lassign [lindex [dict get $st events] 0] - far x y
proc room {st i} { lassign [::odyssey::cell::where $st $i] x y z; expr {hypot($x - [dict get $st x], $y - [dict get $st y])} }
testkit near "far off it stands where the rules have it" [room [dict replace $st s [expr {$far - 6}] x $x y $y] 0] 0.0 1e-9
testkit check "beside Finch it is out of the way ([room [dict replace $st s [expr {$far - 0.2}] x $x y $y] 0])" {[room [dict replace $st s [expr {$far - 0.2}] x $x y $y] 0] > 2.3}
::odyssey::world::took [dict replace $st s [expr {$far - 5}] x $x y $y] 0
testkit same "taken, it is still seen" [llength $::odyssey::cell::Gone] 1
testkit same "turned by nothing yet, then by all" [list [::odyssey::cell::turned 0.0] [format %.2f [::odyssey::cell::turned 0.5]]] {0.0 14.15}
::odyssey::cell::pass 1.5
testkit same "and gone soon after" [llength $::odyssey::cell::Gone] 0

# the turn is the one of the structures: the other half of 2DN1, turned, lies on 2HHB
set o [mol new [file join $::plugintest::root structures 2DN1.pdb] waitfor all]
set d [mol new [file join $::plugintest::root structures 2HHB.pdb] waitfor all]
set same "name CA and (altloc '' or altloc A or altloc ' ') and ((chain A C and resid 3 to 138) or (chain B D and resid 3 to 143))"
set oa [atomselect $o "$same and chain A B"]; set da [atomselect $d "$same and chain A B"]
set oc [atomselect $o "$same and chain C D"]; set dc [atomselect $d "$same and chain C D"]
testkit same "the same atoms" [list [$oa num] [$oc num]] [list [$da num] [$dc num]]
set whole [atomselect $o all]
$whole move [measure fit $oa $da]
set open [measure rmsd $oc $dc]
$whole move [transidentity]
mol delete $o
set o [mol new [file join $::plugintest::root structures 2DN1.pdb] waitfor all]
set oa [atomselect $o "$same and chain A B"]; set oc [atomselect $o "$same and chain C D"]; set whole [atomselect $o all]; set other [atomselect $o "chain C D"]
$other move [::odyssey::cell::screw 1.0]
$whole move [measure fit $oa $da]
testkit check "turned, the other half lies on the form without oxygen ([format "%.2f, was %.2f A" [measure rmsd $oc $dc] $open])" {[measure rmsd $oc $dc] < 1.2 && $open > 3.0}
foreach s [list $oa $oc $da $dc $whole $other] { $s delete }
mol delete $o; mol delete $d

# the ships
show [at 5 60.0 next 4]
testkit check "Finch and Kite are drawn, Kite only where it is met" {[drawn finch] eq "finch" && [drawn kite] eq "kite"}
show [at 5 10.0]
testkit same "not yet" [drawn kite] {}
show [at 6 10.0]
testkit same "towed" [drawn kite] kite
testkit check "the lights and the shapes are there" {[llength [shapes glow]] > 5 && [llength [shapes solid]] > 5}
# safe after a hit: its shell blinks at most three times a second, and in calm not at all
proc blinks {} {
    set n 0
    set was ""
    for {set g 1.99} {$g > 0.98} {set g [expr {$g - 0.02}]} {
        show [at 0 5 guard $g]
        set now [llength [shapes glow]]
        if {$was ne "" && $now > $was} { incr n }
        set was $now
    }
    return $n
}
testkit check "the shell blinks at most three times a second" {[blinks] in {2 3}}
::odyssey::camera::calm 1
testkit same "in calm it does not" [blinks] 0
::odyssey::camera::calm 0

# the heart: the vessel widens, in the cell the light does; calm has neither
proc wide {} { lindex [molinfo [::odyssey::stage::id vessel/0] get rotate_matrix] 0 0 0 }
proc ambient_now {} { lindex [material settings $::odyssey::stage::CROWD] 0 }
proc beats {what st} { lmap t {0.0 0.36 1.5} { show [dict replace $st seconds $t]; format %.2f [$what] } }
testkit same "a heartbeat widens the vessel" [beats wide [at 0 5]] {1.00 1.03 1.01}
testkit same "in the cell the light beats" [beats ambient_now [at 3 10]] {0.12 0.22 0.14}
::odyssey::camera::calm 1
testkit same "calm: neither" [list [beats wide [at 0 5]] [beats ambient_now [at 3 10]]] {{1.00 1.00 1.00} {0.12 0.12 0.12}}
::odyssey::camera::calm 0
::odyssey::world::clear
::odyssey::stage::putback
testkit same "nothing is left of it" [list [molinfo list] [material list]] $before

# a VMD without instances
rename ::mol ::real_mol
proc ::mol {args} { if {[lindex $args 0] in {addinstance showinstances instances}} { error "bad mol command" }; uplevel 1 [list ::real_mol {*}$args] }
::odyssey::stage::begin
set failed [catch { build } err]
testkit same "a VMD without instances builds its own crowd" [list $failed [lindex $err 0]] {0 1}
show [at 3 10]
testkit check "one layer of it" {[llength [drawn crowd/*]] == 3 && [llength [shapes crowd/0]] > 200}
::odyssey::stage::putback
rename ::mol {}; rename ::real_mol ::mol
testkit same "and leaves nothing" [list [molinfo list] [material list]] $before
testkit done -min 39
