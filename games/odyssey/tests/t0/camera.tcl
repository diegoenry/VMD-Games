# T0 · The camera: always square, behind Finch and inside the vessel; its kicks die out and
# calm leaves them out; the scenes begin or end where the flight's view is.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin camera
package require odyssey::rules
package require odyssey::camera

proc dot {a b} { lassign $a x y z; lassign $b u v w; expr {$x*$u + $y*$v + $z*$w} }
proc sub {a b} { lmap i $a j $b { expr {$i - $j} } }
proc far {a b} { set d [sub $a $b]; expr {sqrt([dot $d $d])} }
proc off_square {pose} {
    dict with pose {}
    set worst 0
    foreach {a b w} [list $right $right 1 $up $up 1 $back $back 1 $right $up 0 $up $back 0 $right $back 0] { set worst [expr {max($worst, abs([dot $a $b] - $w))}] }
    lassign $right a b e; lassign $up u v w
    expr {max($worst, 1 - [dot [list [expr {$b*$w - $e*$v}] [expr {$e*$u - $a*$w}] [expr {$a*$v - $b*$u}]] $back])}
}
proc at {s x y args} { dict replace [::odyssey::rules::new 3 1 5 3 0] s $s x $x y $y {*}$args }
proc chase {st {dt 0}} { ::odyssey::camera::reset; ::odyssey::camera::chase $st $dt }
# where a place is in the picture, 1 being its edge up or down
proc seen {pose p} {
    set d [sub $p [dict get $pose eye]]
    set z [expr {-[dot $d [dict get $pose back]]}]
    list [expr {[dot $d [dict get $pose right]] / $z / $::odyssey::camera::HALF}] [expr {[dot $d [dict get $pose up]] / $z / $::odyssey::camera::HALF}] $z
}

set places {{0 0 0} {40 4.4 0} {50 -4.4 0} {60 0 4.4} {70 0 -4.4} {80 3.1 3.1} {90 -3.1 -3.1}}
set worst 0; set out 0; set wide 0; set ahead 0
foreach p $places {
    lassign $p s x y
    set pose [chase [at $s $x $y]]
    set worst [expr {max($worst, [off_square $pose])}]
    lassign [dict get $pose eye] ex ey ez
    set out [expr {max($out, hypot($ex, $ey))}]
    lassign [seen $pose [list $x $y [expr {-$s}]]] u v z
    set wide [expr {max($wide, abs($u) / 1.5, abs($v))}]
    lassign [seen $pose [list 0 0 [expr {-$s - 30}]]] u v z
    set ahead [expr {max($ahead, abs($u), abs($v))}]
}
testkit check "the view is square ($worst)" {$worst < 1e-6}
testkit check "the eye stays off the vessel's wall ($out)" {$out < 4.9}
testkit check "Finch is in the picture wherever the ship is ($wide)" {$wide < 0.62}
testkit check "and so is the way ahead ($ahead)" {$ahead < 0.5}
testkit check "the eye is behind Finch" {[lindex [dict get [chase [at 40 0 0]] eye] 2] > -37}

proc settled {} { chase [at 40 0 0] }
proc after_kick {t} {
    set still [settled]
    ::odyssey::camera::kick 1.0
    far [dict get [::odyssey::camera::chase [at 40 0 0] $t] eye] [dict get $still eye]
}
testkit check "a kick is seen at once" {[after_kick 0.016] > 0.05}
testkit check "a kick is over in 0.3 s" {[after_kick 0.3] < 0.01}
settled; ::odyssey::camera::fast 1
for {set i 0} {$i < 60} {incr i} { set pose [::odyssey::camera::chase [at 40 0 0] 0.0167] }
testkit check "a boost draws the view back" {[lindex [dict get $pose eye] 2] > [lindex [dict get [settled] eye] 2] + 0.5}
::odyssey::camera::calm 1
testkit check "calm: no kick" {[after_kick 0.016] < 1e-9}
set flat [chase [at 40 0 0 vx 6.0]]
testkit check "calm: the view does not lean" {abs([lindex [dict get $flat right] 1]) < 1e-9}
::odyssey::camera::calm 0
testkit check "else it leans into a turn" {abs([lindex [dict get [chase [at 40 0 0 vx 6.0]] right] 1]) > 0.02}

# the replay: from ahead, looking back at Finch
set st [at 40 1 -1]
foreach t {0 0.5 1} {
    set pose [::odyssey::camera::ahead $st $t]
    lassign [seen $pose {1 -1 -40}] u v z
    testkit check "seen from ahead, $t" {[lindex [dict get $pose eye] 2] < -43 && [lindex [dict get $pose back] 2] < -0.8 && abs($u) < 0.6 && abs($v) < 0.6 && $z > 3 && [off_square $pose] < 1e-6}
}
# round both ships, and to the flight's place
set worst 0
set was ""
foreach t {0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0} {
    set pose [::odyssey::camera::round $st $t]
    lassign [dict get $pose eye] ex ey
    set worst [expr {max($worst, [off_square $pose], hypot($ex, $ey) > 5.2)}]
    if {$was ne ""} { set worst [expr {max($worst, [far $was [dict get $pose eye]] > 3.2)}] }
    set was [dict get $pose eye]
}
testkit check "round the ships, square, off the walls and without a jump" {$worst < 1e-6}
testkit check "it ends in the flight's view" {[far $was [dict get [chase $st] eye]] < 1e-6 && [far [dict get $pose back] [dict get [chase $st] back]] < 1e-6}
testkit done -min 16
