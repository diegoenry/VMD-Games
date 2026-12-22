# A scripted pilot, for the tests and tools: it steers with the player's keys only. It looks
# where the next thing will be when Finch gets there, and picks a place that is right for it
# and lies near.

package require odyssey::rescue

namespace eval ::pilot {
    # places to steer for, the nearest first when nothing else decides
    variable Spots {{0.0 0.0}}
    foreach r {1.2 2.2 3.0 3.7} n {8 12 16 20} {
        for {set i 0} {$i < $n} {incr i} { lappend Spots [list [expr {$r * cos(6.2831853 * $i / $n)}] [expr {$r * sin(6.2831853 * $i / $n)}]] }
    }
}

# Where thing i of a state will be when Finch is beside it: {kind x y radius}.
proc ::pilot::Meet {st i} {
    lassign [::odyssey::rules::thing $st $i] kind d
    set secs [expr {max(0.0, $d) / ([dict get $st speed] * [dict get $st throttle])}]
    dict set st seconds [expr {[dict get $st seconds] + $secs}]
    lassign [::odyssey::rules::thing $st $i] - - x y r
    list $kind $x $y $r
}

# Where to be for the next thing, {x y}.
proc ::pilot::Aim {st branch} {
    variable Spots
    set i [dict get $st next]
    if {[::odyssey::rules::thing $st $i] eq ""} { return {0 0} }
    lassign [Meet $st $i] kind x y r
    switch $kind {
        fork { return [list [expr {$branch eq "rapids" ? 2 : -2}] 0] }
        log - kit - air - kite { lassign [::odyssey::rules::thing $st $i] - - x y; return [list $x $y] }
        valve - exit { return [list $x $y] }
    }
    # past an obstacle: far enough from it, near Finch and near what comes next
    set after [list [dict get $st x] [dict get $st y]]
    if {[::odyssey::rules::thing $st [expr {$i + 1}]] ne ""} {
        lassign [Meet $st [expr {$i + 1}]] nkind nx ny
        if {$nkind ni {cell drone fork}} { set after [list $nx $ny] }
    }
    set best 1e9
    set aim {0 0}
    foreach spot $Spots {
        lassign $spot a b
        set room [expr {hypot($a - $x, $b - $y) - $r}]
        set cost [expr {hypot($a - [dict get $st x], $b - [dict get $st y]) + 0.4 * hypot($a - [lindex $after 0], $b - [lindex $after 1]) + ($room < 1.1 ? 12 * (1.1 - $room) : 0)}]
        if {$cost < $best} { set best $cost; set aim $spot }
    }
    return $aim
}

# The keys pressed now, for a state of the rules.
proc ::pilot::keys {st branch} {
    set out {}
    lassign [::odyssey::rules::thing $st [dict get $st next]] kind d x y r err
    if {$kind eq "drone" && $d < 9 && [dict get $st cool] <= 0} { lappend out act }
    if {$kind in {log kit air kite} && $d < 9 && $err < $r} { lappend out act }
    if {$kind eq "valve" && $d < 14 && [dict get $st throttle] > 0.6} {
        # (an opening that would be narrow then: later)
        if {[lindex [Meet $st [dict get $st next]] 3] < 1.35} { lappend out slower }
    }
    lassign [Aim $st $branch] ax ay
    set drag [expr {[dict get $st towing] ? 1.8 : 3.2}]
    set kick [expr {[dict get $st towing] ? 0.6 : 0.55}]
    set e [expr {$ax - [dict get $st x] - [dict get $st vx] / $drag}]
    if {abs($e) > $kick} { lappend out [expr {$e > 0 ? "right" : "left"}] }
    set e [expr {$ay - [dict get $st y] - [dict get $st vy] / $drag}]
    if {abs($e) > $kick} { lappend out [expr {$e > 0 ? "up" : "down"}] }
    return $out
}

# A whole rescue flown home (or given up after three legs flown again), in steps of dt.
proc ::pilot::fly {run branch dt} {
    set every [expr {max(1, round(0.1 / $dt))}]
    set n 0
    while {[dict get $run at] ne "home" && [dict get $run retries] < 3} {
        if {[dict get $run at] ne "flight"} { lassign [::odyssey::rescue::press $run go] run; continue }
        if {$n % $every == 0} { foreach key [keys [dict get $run st] $branch] { lassign [::odyssey::rescue::press $run $key] run } }
        lassign [::odyssey::rescue::step $run $dt] run
        incr n
    }
    return $run
}

# One leg with no air saved: clean, or what went wrong.
proc ::pilot::leg {course level seed} {
    set st [::odyssey::rules::new $course $level $seed 3 0]
    set n 0
    while {[dict get $st over] eq ""} {
        if {$n % 2 == 0} { foreach key [keys $st shelter] { lassign [::odyssey::rules::press $st $key] st } }
        lassign [::odyssey::rules::step $st 0.05] st ev
        foreach e $ev { if {[lindex $e 0] in {hit lost}} { return $e } }
        incr n
    }
    if {[dict get $st made] < [dict get $st quota]} { return "made [dict get $st made]" }
    return clean
}
