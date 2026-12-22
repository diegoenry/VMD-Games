# The scripted player who wins every circuit with every pickup: the keys it presses now,
# for a state and a circuit of kinesinrun::rules. It remembers which object it has jumped for.

namespace eval ::player { variable jumped -1 }
proc ::player::reset {} { variable jumped -1; set jumped -1 }

proc ::player::keys {state c} {
    variable jumped
    set keys {}
    set next [dict get $state next]
    lassign [lindex [dict get $c events] $next] d kind lane high
    if {$kind eq "" || [dict get $state over] ne ""} { return {} }
    set at [dict get $state lane]
    set ahead [expr {$d - [dict get $state s]}]
    if {$kind in {block mine}} { incr lane }
    if {$kind eq "sweep"} { incr lane [expr {$lane < $at ? 2 : -2}] }
    if {$kind eq "arch" && [dict get $state y] > 0} { lappend keys land }
    if {$kind in {gap breach arch}} { set lane $at }
    if {$kind eq "breach" && ![dict get $state boots] && ![dict get $state mega] && $ahead < 0.82 * [dict get $c speed] && $jumped != $next} {
        lappend keys mega
        set jumped $next
    }
    if {$lane != $at} { lappend keys [expr {$lane > $at ? "right" : "left"}] }
    if {($high || $kind in {wall gap}) && $ahead < 0.47 * [dict get $c speed] && $jumped != $next} {
        lappend keys jump
        set jumped $next
    }
    return $keys
}

# A whole run: {state events}, events with the time first. think 0: hands off.
proc ::player::whole {c {think 1} {dt 0.05}} {
    reset
    set st [::kinesinrun::rules::new $c]
    set log {}
    while {[dict get $st over] eq "" && [dict get $st time] < 300} {
        set said {}
        if {$think} {
            foreach k [keys $st $c] {
                lassign [::kinesinrun::rules::press $st $c $k] st ev
                lappend said {*}$ev
            }
        }
        lassign [::kinesinrun::rules::step $st $c $dt] st ev
        foreach e [concat $said $ev] { lappend log [linsert $e 0 [dict get $st time]] }
    }
    list $st $log
}
