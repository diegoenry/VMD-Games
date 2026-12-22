# T0 · The effects: every event is answered, what is drawn dies out, is never more than
# 150 shapes, and no more than three flashes come in a second; calm has none.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin effects
package require kinesinrun::rules
package require kinesinrun::effects

set c [::kinesinrun::course::circuit 0]
set p [::kinesinrun::course::path $c]
set st [dict replace [::kinesinrun::rules::new $c] s 40.0]
proc pose {} { ::kinesinrun::camera::chase $::p $::st 0.0 }
proc shapes {} { ::kinesinrun::effects::shapes [pose] }
proc fresh {} { ::kinesinrun::effects::reset; ::kinesinrun::camera::reset; pose }
proc far {a b} { lassign $a x y z; lassign $b u v w; expr {sqrt(($x-$u)**2 + ($y-$v)**2 + ($z-$w)**2)} }

foreach {event drawn moved flash} {
    {jump} 1 0 0
    {mega 0} 1 1 0
    {land 8.2} 1 1 0
    {step 1} 1 0 0
    {pickup gold 0 0 120} 1 0 0
    {hit wall 0} 1 1 1
    {shielded wall 0} 1 1 0
    {smash wall 0} 1 1 0
    {boost} 1 1 0
    {leg 2} 1 0 0
    {lastlife} 0 0 1
    {won} 1 0 0
    {lost wall} 0 0 0
    {clear wall} 0 0 0
    {miss gold} 0 0 0
} {
    set still [dict get [fresh] eye]
    ::kinesinrun::effects::heard $event $st $p
    ::kinesinrun::effects::step 0.03 $st $p
    set n [llength [shapes]]
    set by 0
    for {set i 0} {$i < 4} {incr i} { set by [expr {max($by, [far [dict get [::kinesinrun::camera::chase $p $st 0.02] eye] $still])}] }
    testkit same "$event: shapes, the view, a flash" [list [expr {$n > 0}] [expr {$by > 0.02}] [expr {[::kinesinrun::effects::flash] > 0}]] [list $drawn $moved $flash]
    ::kinesinrun::effects::heard boostend $st $p
    for {set i 0} {$i < 100} {incr i} { ::kinesinrun::effects::step 0.02 $st $p }
    testkit same "$event: gone after 2 s" [list [llength [shapes]] [expr {[::kinesinrun::effects::flash] < 0.01}]] {0 1}
}
fresh
for {set i 0} {$i < 60} {incr i} { ::kinesinrun::effects::heard {smash wall 0} $st $p }
::kinesinrun::effects::heard {pickup gold 0 0 100} $st $p
testkit check "sixty events at once stay within 150 shapes" {[llength [shapes]] <= 150 && [llength [shapes]] > 100}
testkit check "and the newest are kept" {[::kinesinrun::stage::hue gold] in [lmap x [shapes] { lindex $x 1 }]}

# a pickup's sparks fly to the counter, up at the left of the picture
fresh
::kinesinrun::effects::heard {pickup gold 0 0 100} $st $p
::kinesinrun::effects::step 0.45 $st $p
set pose [pose]
set side {}
foreach x [shapes] {
    set d [lmap a [lindex $x 2] e [dict get $pose eye] { expr {$a - $e} }]
    lappend side [expr {[::kinesinrun::camera::Dot $d [dict get $pose right]] < 0 && [::kinesinrun::camera::Dot $d [dict get $pose up]] > 0}]
}
testkit check "a pickup's sparks go to the counter" {[llength $side] > 0 && 0 ni $side}

proc flashes {calm} {
    fresh
    ::kinesinrun::effects::calm $calm
    set n 0; set was 0
    for {set i 0} {$i < 100} {incr i} {
        if {$i % 10 == 0} { ::kinesinrun::effects::heard {hit wall 0} $::st $::p }
        ::kinesinrun::effects::step 0.01 $::st $::p
        set now [::kinesinrun::effects::flash]
        if {$now > $was + 0.2} { incr n }
        set was $now
    }
    return $n
}
testkit check "ten hits in a second flash three times at most" {[flashes 0] in {2 3}}
testkit same "calm does not flash" [flashes 1] 0
::kinesinrun::effects::calm 0

fresh
set fast [dict replace $st boost 2.0]
for {set i 0} {$i < 30} {incr i} { ::kinesinrun::effects::step 0.016 $fast $p }
testkit check "a boost leaves a trail" {[llength [shapes]] > 8}
testkit done -min 35
