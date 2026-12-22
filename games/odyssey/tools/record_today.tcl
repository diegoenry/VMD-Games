# Records the first version (3d/odyssey, Pulse Rescue: not in this repository) for
# tests/t0/today.tcl, from the folder of the first games:
#   OUT=games/odyssey/tests/fixtures/today_0.txt LEVEL=0 VMDGAMES_SCORES=/dev/null \
#     vmd -dispdev text -startup /dev/null -e games/odyssey/tools/record_today.tcl
#
# A run a line: a dict of level, seed, branch, how (the pilot), keys {step key …}, rows
# {step {leg course s x y air shields points made} …} every 2 s and at each leg's end, and
# end {state gold retries shields score seconds}. A step is 0.05 s.
#
# Pilots: good steers for what comes; hasty is good and also boosts, brakes and uses Focus;
# idle never touches a key but D between legs; greedy is idle and presses D all the time.

source 3d/odyssey/odyssey.tcl
proc ::Odyssey::tick {args} {}
proc ::Pulse::tick {args} { set ::Pulse::S(hint) "" }

namespace eval rec {
    variable keys {}
    variable n 0
}
proc rec::key {k} { variable keys; variable n; lappend keys $n $k; ::Odyssey::input $k }
proc rec::row {} {
    upvar #0 ::Pulse::S F ::Odyssey::S S
    set out [list $S(index) $F(course)]
    foreach k {s x y air} { lappend out [format %.5f $F($k)] }
    lappend out $F(lives) $F(points) $F(made)
}
proc rec::fly {branch level seed how} {
    variable keys {}
    variable n 0
    upvar #0 ::Pulse::S F ::Odyssey::S S
    ::Odyssey::start {Pulse Rescue} $level $seed
    set rows {}
    set most [expr {$how in {idle greedy} ? 3 : 14}]
    for {set leg 0} {$leg < $most && $S(state) ne "won"} {incr leg} {
        while {$S(state) eq "flight"} {
            if {$how eq "greedy" && $n % 7 == 0} { key d }
            if {$how in {good hasty} && $n % 2 == 0} { steer $branch $how }
            ::Odyssey::step 0.05
            incr n
            if {$n % 40 == 0 || $S(state) ne "flight"} { lappend rows $n [row] }
        }
        after cancel $S(timer)
        if {$S(state) ne "won"} { key d }
    }
    set out [dict create level $level seed $seed branch $branch how $how keys $keys rows $rows \
        end [list $S(state) $S(medals) $S(attempts) $S(shields) $S(bank) [format %.3f $S(time)]]]
    ::Odyssey::endgame
    return $out
}
proc rec::steer {branch how} {
    variable n
    upvar #0 ::Pulse::S F ::Odyssey::S S
    lassign [::Pulse::event $F(next)] type d x y r err
    if {$type eq ""} { set x 0; set y 0 } elseif {$type in {cell drone}} {
        if {$type eq "drone" && $d < 9 && !$F(cool)} { key d }
        if {$how eq "hasty" && $d < 5 && $S(cells) > 0 && $S(focus) <= 0} { key g }
        if {abs($x) > abs($y)} { set x [expr {$x < 0 ? 2.9 : -2.9}]; set y 0 } else { set y [expr {$y < 0 ? 2.9 : -2.9}]; set x 0 }
    } elseif {$type eq "fork"} { set x [expr {$branch eq "rapids" ? 2 : -2}] } elseif {$type in {log kit air kite} && $d < 9 && $err < $r} { key d }
    if {$how eq "hasty" && $n % 36 == 0} { key [lindex {f b} [expr {$type eq "valve"}]] }
    foreach k {x y} neg {Left Down} pos {Right Up} {
        set e [expr {[set $k] - $F($k) - $F(v$k) / ($F(towing) ? 1.8 : 3.2)}]
        if {$e > 0.6} { key $pos } elseif {$e < -0.6} { key $neg }
    }
}

set ch [open $::env(OUT) w]
foreach branch {shelter rapids} {
    foreach seed {1 45 290} { puts $ch [rec::fly $branch $::env(LEVEL) $seed good] }
    puts $ch [rec::fly $branch $::env(LEVEL) 1200345 hasty]
}
puts $ch [rec::fly shelter $::env(LEVEL) 7 idle]
puts $ch [rec::fly shelter $::env(LEVEL) 7 greedy]
close $ch
quit
