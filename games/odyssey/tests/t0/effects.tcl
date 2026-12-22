# T0 · The effects: every event is answered, what is drawn dies out, is never more than 150
# shapes, and no more than three flashes come in a second; calm has none, and no kick.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin effects
package require odyssey::rules
package require odyssey::effects

proc st {course i {off 5.0}} { set st [::odyssey::rules::new $course 1 0 3 0]; dict replace $st s [expr {[lindex [dict get $st events] $i 1] - $off}] next $i }
proc shapes {st} { ::odyssey::effects::shapes [::odyssey::camera::chase $st 0.0] }
proc fresh {st} { ::odyssey::effects::reset; ::odyssey::camera::reset; ::odyssey::camera::chase $st 0.0 }
proc far {a b} { lassign $a x y z; lassign $b u v w; expr {sqrt(($x-$u)**2 + ($y-$v)**2 + ($z-$w)**2)} }

foreach {event course i drawn moved flash} {
    {thrust 1 0} 0 0 1 0 0          faster 0 0 1 0 0              slower 0 0 1 0 0
    {took log 1} 0 1 1 0 0          {took kit 1} 3 1 1 0 0        {took air 0} 2 0 1 0 0
    {took kite 4} 5 4 1 0 0         {passed cell 0 0.3} 0 0 1 0 0 {passed cell 0 2.0} 0 0 1 0 0
    {through valve 1 0.5} 1 1 1 0 0 {through exit 7 0.5} 6 7 1 0 0 {decoy 0} 4 0 1 0 0
    {hit cell 0} 0 0 1 1 1          lastshield 0 0 0 0 1          focus 0 0 1 0 0
    charge 0 0 1 0 0                {leg gold} 0 0 1 0 0          {leg clear} 0 0 0 0 0
    home 6 7 1 0 0                  beat 0 0 0 0 0                {nope steer} 0 0 0 0 0
    {missed log 1} 0 1 0 0 0        {lost air} 0 0 0 0 0          shrink 2 4 0 0 0
} {
    set st [st $course $i]
    set still [dict get [fresh $st] eye]
    ::odyssey::effects::heard $event $st 0
    ::odyssey::effects::step 0.03 $st
    set n [llength [shapes $st]]
    set by 0
    for {set k 0} {$k < 4} {incr k} { set by [expr {max($by, [far [dict get [::odyssey::camera::chase $st 0.02] eye] $still])}] }
    testkit same "$event: shapes, the view, a flash" [list [expr {$n > 0}] [expr {$by > 0.02}] [expr {[::odyssey::effects::flash] > 0}]] [list $drawn $moved $flash]
    for {set k 0} {$k < 100} {incr k} { ::odyssey::effects::step 0.02 $st }
    testkit same "$event: gone after 2 s" [list [llength [shapes $st]] [expr {[::odyssey::effects::flash] < 0.01}]] {0 1}
}

# the oxygen gets to Finch, who flies on meanwhile
set st [st 6 0 6.0]
array set ::odyssey::cell::Middle {oxy {28.6621 28.6621 0}}
set ::odyssey::cell::O2 {{10 10 10} {40 40 -10}}
fresh $st
::odyssey::effects::heard {took air 0} $st 1
set secs 0.54
::odyssey::effects::step $secs $st
set finch [list 0 0 [expr {-[dict get $st s] - $secs * [dict get $st speed]}]]
set near [lsort -real [lmap b $::odyssey::effects::S(bits) {
    lassign $b born life place v
    if {$life != 0.55} continue
    far $finch [lmap p $place u $v { expr {$p + $secs * $u} }]
}]]
testkit check "the oxygens are at Finch in half a second ($near)" {[llength $near] == 2 && [lindex $near end] < 0.4}

set st [st 0 0]
fresh $st
for {set k 0} {$k < 60} {incr k} { ::odyssey::effects::heard {hit cell 0} $st }
::odyssey::effects::heard {leg gold} $st
testkit check "sixty events at once stay within 150 shapes" {[llength [shapes $st]] <= 150 && [llength [shapes $st]] > 100}
testkit check "and the newest are kept" {[::odyssey::stage::hue gold] in [lmap x [shapes $st] { lindex $x 1 }]}

proc flashes {calm} {
    fresh $::st
    ::odyssey::effects::calm $calm
    set n 0; set was 0
    for {set k 0} {$k < 100} {incr k} {
        if {$k % 10 == 0} { ::odyssey::effects::heard {hit cell 0} $::st }
        ::odyssey::effects::step 0.01 $::st
        set now [::odyssey::effects::flash]
        if {$now > $was + 0.2} { incr n }
        set was $now
    }
    return $n
}
testkit check "ten hits in a second flash three times at most" {[flashes 0] in {2 3}}
testkit same "calm does not flash" [flashes 1] 0
set still [dict get [fresh $st] eye]
::odyssey::effects::heard {hit cell 0} $st
testkit near "nor kick" [far $still [dict get [::odyssey::camera::chase $st 0.02] eye]] 0 1e-9
for {set k 0} {$k < 30} {incr k} { ::odyssey::effects::step 0.016 $st 1 }
set calm [llength [shapes $st]]
::odyssey::effects::calm 0
for {set k 0} {$k < 60} {incr k} { ::odyssey::effects::step 0.016 $st 1 }
testkit check "what rushes by is seen, but not in calm" {[llength [shapes $st]] > 20 && $calm < 20}
fresh $st
for {set k 0} {$k < 60} {incr k} { ::odyssey::effects::step 0.016 $st 0 1 }
set focus [shapes $st]
testkit check "in a Focus the streaks are long, and cool" {[llength $focus] > 30 && [::odyssey::stage::hue cyan] in [lmap x $focus { lindex $x 1 }]}
testkit done -min 51
