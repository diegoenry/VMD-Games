# T0 · The camera: always square, behind and over the runner; its kicks die out and calm
# leaves them out; the title's flight ends where the run begins.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin camera
package require kinesinrun::rules
package require kinesinrun::camera

set c [::kinesinrun::course::circuit 5]
set p [::kinesinrun::course::path $c]
proc dot {a b} { lassign $a x y z; lassign $b u v w; expr {$x*$u + $y*$v + $z*$w} }
proc sub {a b} { lmap i $a j $b { expr {$i - $j} } }
proc off_square {pose} {
    dict with pose {}
    set worst 0
    foreach {a b w} [list $right $right 1 $up $up 1 $back $back 1 $right $up 0 $up $back 0 $right $back 0] { set worst [expr {max($worst, abs([dot $a $b] - $w))}] }
    # (right-handed: right x up = back)
    lassign $right a b e; lassign $up u v w
    set cross [list [expr {$b*$w - $e*$v}] [expr {$e*$u - $a*$w}] [expr {$a*$v - $b*$u}]]
    expr {max($worst, 1 - [dot $cross $back])}
}
proc far {a b} { set d [sub $a $b]; expr {sqrt([dot $d $d])} }
proc at {s x y} { dict replace [::kinesinrun::rules::new $::c] s $s x $x lane $x y $y }

set worst 0
foreach {s x y} {0 0 0 40 3 0 130 6.5 2.5 333.3 -4.2 6 700 13 0 1190 -14 1} {
    ::kinesinrun::camera::reset
    set worst [expr {max($worst, [off_square [::kinesinrun::camera::chase $p [at $s $x $y] 0]])}]
}
testkit check "the chase camera is square ($worst)" {$worst < 1e-6}
::kinesinrun::camera::reset
set pose [::kinesinrun::camera::chase $p [at 40 3 0] 0]
lassign [::kinesinrun::course::at $p 40] at0 r u f
set feet [::kinesinrun::course::point $p 3 0 40]
set d [sub [dict get $pose eye] $feet]
testkit check "it is behind the runner" {[dot $d $f] < -5}
testkit check "and over the surface at its lane" {[far [dict get $pose eye] $at0] > 4.33 + 2}
testkit check "and sees the runner" {[dot $d [dict get $pose back]] > 4}
# the runner is never out of the picture, which is 0.55 up and down at 1 m
set worst 0
foreach {s x y} {0 0 0 40 3 6 300 6 6 900 -7 3} {
    ::kinesinrun::camera::reset
    set pose [::kinesinrun::camera::chase $p [at $s $x $y] 0]
    foreach h {0 3} {
        set d [sub [::kinesinrun::course::point $p $x [expr {$y + $h}] $s] [dict get $pose eye]]
        set worst [expr {max($worst, abs([dot $d [dict get $pose up]] / -[dot $d [dict get $pose back]]))}]
    }
}
testkit check "feet and cargo are in the picture, also in a mega jump ($worst)" {$worst < 0.52}

# kicks
proc settled {} { ::kinesinrun::camera::reset; ::kinesinrun::camera::chase $::p [at 40 0 0] 0 }
proc after_kick {what t} {
    set still [settled]
    ::kinesinrun::camera::$what 1.0
    set k [::kinesinrun::camera::chase $::p [at 40 0 0] $t]
    far [dict get $k eye] [dict get $still eye]
}
testkit check "a kick is seen at once" {[after_kick kick 0.016] > 0.1}
testkit check "a kick is over in 0.3 s" {[after_kick kick 0.3] < 0.01}
testkit check "a dip is seen" {[after_kick dip 0.03] > 0.1}
testkit check "a dip is over in 0.3 s" {[after_kick dip 0.32] < 0.02}
::kinesinrun::camera::calm 1
testkit near "calm: no kick" [after_kick kick 0.016] 0 1e-9
testkit near "calm: no dip" [after_kick dip 0.03] 0 1e-9
settled
::kinesinrun::camera::pull 1
set a [::kinesinrun::camera::chase $p [at 40 0 0] 1.0]
testkit near "calm: no pulling back" [far [dict get $a eye] [dict get [settled] eye]] 0 1e-9
::kinesinrun::camera::calm 0
set still [settled]
::kinesinrun::camera::pull 1
for {set i 0} {$i < 60} {incr i} { set a [::kinesinrun::camera::chase $p [at 40 0 0] 0.016] }
testkit check "a boost pulls the view back" {[far [dict get $a eye] [dict get $still eye]] > 1}

# the title looks down more than the run, whose view comes up by itself
proc down {pose} { lindex [dict get $pose back] 1 }
::kinesinrun::camera::reset
::kinesinrun::camera::tilted
set a [::kinesinrun::camera::chase $p [at 0 0 0] 0]
testkit near "a run begins with the title's view" [far [dict get $a back] [dict get [::kinesinrun::camera::rest $p] back]] 0 1e-9
for {set i 0} {$i < 90} {incr i} { set a [::kinesinrun::camera::chase $p [at 0 0 0] 0.016] }
settled
testkit check "and comes up in 1.5 s" {[far [dict get $a back] [dict get [::kinesinrun::camera::chase $p [at 0 0 0] 0] back]] < 0.02}

# the title, the replay
foreach t {0 1 2.9 4.4 6} { lappend sq [off_square [::kinesinrun::camera::flight $p $t 6]] }
testkit check "the flight is square" {[tcl::mathfunc::max {*}$sq] < 1e-6}
testkit near "the flight ends where the run begins" [far [dict get [::kinesinrun::camera::flight $p 6 6] eye] [dict get [::kinesinrun::camera::rest $p] eye]] 0 1e-6
testkit check "and begins far from there" {[far [dict get [::kinesinrun::camera::flight $p 0 6] eye] [dict get [::kinesinrun::camera::rest $p] eye]] > 25}
set jump 0
set was [::kinesinrun::camera::flight $p 0 6]
for {set i 1} {$i <= 360} {incr i} {
    set now [::kinesinrun::camera::flight $p [expr {$i / 60.0}] 6]
    set jump [expr {max($jump, [far [dict get $now eye] [dict get $was eye]])}]
    set was $now
}
testkit check "with no jump on the way ($jump m a frame)" {$jump < 1.0}
testkit check "the replay is seen square, from the side" {[off_square [set side [::kinesinrun::camera::side $p [at 40 3 0] 1.0]]] < 1e-6 && abs([dot [sub [dict get $side eye] $feet] $f]) < 5}
testkit done -min 20
