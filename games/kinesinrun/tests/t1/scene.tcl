# T1 · The scene: built in slices, drawn where the courses say, gone after the game.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin scene
package require kinesinrun::rules
package require kinesinrun::camera
package require kinesinrun::scene
set before [molinfo list]
proc shapes {m} { lmap i [graphics $m list] { graphics $m info $i } }
proc centres {m} { lmap s [shapes $m] { if {[lindex $s 0] ne "sphere"} continue; lindex $s 1 } }
proc far {a b} { lassign $a x y z; lassign $b u v w; expr {sqrt(($x-$u)**2 + ($y-$v)**2 + ($z-$w)**2)} }

::kinesinrun::stage::on ""
set c [::kinesinrun::course::circuit 5]
set p [::kinesinrun::course::path $c]
set t0 [clock milliseconds]
::kinesinrun::scene::begin $c $p
set begun [expr {[clock milliseconds] - $t0}]
set worst 0; set slices 0
while 1 {
    set t [clock microseconds]
    set done [::kinesinrun::scene::work 8]
    set worst [expr {max($worst, ([clock microseconds] - $t) / 1000.0)}]
    incr slices
    if {$done || $slices > 5000} break
}
testkit note "begin $begun ms, $slices slices, the longest $worst ms, [expr {[clock milliseconds] - $t0}] ms in all"
testkit check "circuit 6 is built in slices of at most 40 ms" {$done && $worst < 40 && $slices > 5}
testkit same "building again does nothing" [::kinesinrun::scene::work 8] 1

set st [dict replace [::kinesinrun::rules::new $c] s 300.0 next 0]
while {[lindex [dict get $c events] [dict get $st next] 0] < 300} { dict incr st next }
::kinesinrun::scene::show 300.0
set on [lmap m [::kinesinrun::scene::tracks] { if {![molinfo $m get drawn]} continue; set m }]
testkit check "only the track near the camera is shown" {[llength $on] > 2 && [llength $on] < 0.4 * [llength [::kinesinrun::scene::tracks]]}
# a surface bead under the runner's feet, unless the track is open there
set near 99
foreach m $on { foreach q [centres $m] { set near [expr {min($near, [far $q [::kinesinrun::course::point $p 0 0 300]])}] } }
testkit check "the track is under the runner ($near)" {$near < 1.4}
::kinesinrun::scene::objects $st $c $p 1.0
set out 0; set n 0
foreach w {solid glow} {
    foreach q [centres [::kinesinrun::stage::id $w]] {
        incr n
        if {[far $q [lindex [::kinesinrun::course::at $p 300] 0]] > $::kinesinrun::scene::SIGHT + 12} { incr out }
    }
}
# (graphics says a material by its number)
proc material_of {m} { foreach x [shapes $m] { if {[lindex $x 0] eq "material"} { return [lindex [material list] [lindex $x 1]] } } }
testkit same "the lights keep their material, drawn after drawn" [lmap w {glow solid} { material_of [::kinesinrun::stage::id $w] }] {KinesinRunGlow KinesinRunSurface}
testkit check "objects ahead are drawn, the far ones not ($n)" {$n > 10 && $out == 0}
set was $n
::kinesinrun::scene::objects [dict replace $st next [llength [dict get $c events]]] $c $p 1.0
testkit same "what is behind is not" [llength [centres [::kinesinrun::stage::id solid]]] 0

# the sweeper swings, and is where the rules look when it is met
set k [lsearch -index 1 [dict get $c events] sweep]
lassign [lindex [dict get $c events] $k] at - lane
proc bar {before t} {
    ::kinesinrun::scene::objects [dict replace $::st s [expr {$::at - $before}] next $::k] $::c $::p $t
    set middle [lindex [lmap x [shapes [::kinesinrun::stage::id glow]] { if {[lindex $x 0] ne "sphere" || abs([lindex $x 3] - 0.30) > 1e-4} continue; lindex $x 1 }] 3]
    far $middle [::kinesinrun::course::point $::p $::lane 1.8 $::at]
}
testkit check "met, the sweeper is where the rules look, at any time" {[bar 0.0 0.0] < 0.01 && [bar 0.0 1.3] < 0.01 && [bar 0.0 7.7] < 0.01}
testkit check "before that it swings" {[bar 3.3 1.0] > 1.5}
::kinesinrun::scene::runner $st $c 1.0
testkit check "the runner is drawn" {[llength [shapes [::kinesinrun::stage::id runner]]] > 20}
::kinesinrun::camera::reset
::kinesinrun::scene::look [::kinesinrun::camera::chase $p $st 0]
proc seen {m q} {
    lassign [molinfo $m get {global_matrix scale_matrix rotate_matrix center_matrix}] g s r t
    lrange [vectrans [transmult $g $s $r $t] [concat $q 1]] 0 2
}
# the runner's lowest ball, as it is seen, stands on the bead under it, as it is seen
set feet [::kinesinrun::course::point $p 0 0 300]
set low 99
foreach q [centres [::kinesinrun::stage::id runner]] { set low [expr {min($low, [far [seen [::kinesinrun::stage::id runner] $q] [seen [lindex $on 0] $feet]])}] }
testkit check "runner and track are seen as one ($low)" {$low < 1.0}
lassign [seen [lindex $on 0] $feet] x y z
testkit check "in front of the eye, below the middle ($x $y $z)" {$z < 2 - 5 && $y < 0 && abs($x) < 1.5}
testkit same "every molecule shown has the one view" [llength [lsort -unique [lmap m [::kinesinrun::stage::mine] { if {![molinfo $m get drawn]} continue; molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix} }]]] 1

::kinesinrun::scene::clear
testkit same "nothing is left of it" [molinfo list] $before
::kinesinrun::stage::putback
testkit same "nor after another beginning" [catch { ::kinesinrun::scene::clear }] 0
testkit done -min 14
