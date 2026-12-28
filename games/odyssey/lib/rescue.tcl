# odyssey::rescue — a whole rescue (pure Tcl): six legs one after the other, with what is
# carried from each to the next, Focus, a leg flown again, and the medal. As the rules, it
# takes a state (a run) and gives {run events}.
#
# A run: level seed, index (0 to 5) and course (0 to 6) of the leg, st (its state of the
# rules), at (flight card retry home), shields airbank (carried on), bank golds retries
# seconds (so far), branch ("" shelter rapids), charges (of Focus) focus (s of it left)
# reserves earned, and last, what the leg before came to: {points gold air made quota why
# restored}.
#
# Events beside the rules': focus {nope focus} charge {begins index} {leg gold|clear}
# {again why} home

package require Tcl 8.6-
package require odyssey::rules 0.1

namespace eval ::odyssey::rescue {
    namespace export new press step medal deal
    variable FOCUS 3.0         ;# s of a Focus, in which time goes at 40%
}

proc ::odyssey::rescue::new {level seed} {
    lindex [Begin [dict create level $level seed $seed index 0 course 0 st "" at flight shields 3 airbank 0 bank 0 golds 0 \
        retries 0 seconds 0.0 branch "" charges 1 focus 0.0 reserves 1 earned 0 last {}]] 0
}

# A seed for a new rescue.
proc ::odyssey::rescue::deal {} { expr {int(rand() * 1000000)} }

# The leg at index, from its start.
proc ::odyssey::rescue::Begin {run} {
    set i [dict get $run index]
    set course [lindex [::odyssey::legs::route [dict get $run branch]] $i]
    dict set run course $course
    dict set run st [::odyssey::rules::new $course [dict get $run level] [expr {([dict get $run seed] + 7919 * $i) & 0x7fffffff}] \
        [dict get $run shields] [dict get $run airbank]]
    dict set run at flight
    dict set run charges [dict get $run reserves]
    dict set run focus 0.0
    dict set run earned 0
    list $run [list [list begins $i]]
}

# A key: the rules', focus, or go (on from a card; in flight it is act, and act is go on a
# card).
proc ::odyssey::rescue::press {run key} {
    variable FOCUS
    switch [dict get $run at] {
        flight {
            if {$key eq "focus"} {
                if {[dict get $run charges] < 1 || [dict get $run focus] > 0} { return [list $run {{nope focus}}] }
                dict incr run charges -1
                dict set run focus $FOCUS
                return [list $run focus]
            }
            if {$key eq "go"} { set key act }
            foreach {st said} [::odyssey::rules::press [dict get $run st] $key] break
            dict set run st $st
            return [list $run $said]
        }
        card { if {$key in {go act}} { dict incr run index; return [Begin $run] } }
        retry { if {$key in {go act}} { dict incr run retries; return [Begin $run] } }
    }
    list $run {}
}

# dt seconds of the player's time on (at most 0.05).
proc ::odyssey::rescue::step {run dt} {
    if {[dict get $run at] ne "flight"} { return [list $run {}] }
    set slow [expr {min($dt, [dict get $run focus])}]
    dict set run focus [expr {max(0, [dict get $run focus] - $dt)}]
    foreach {st said} [::odyssey::rules::step [dict get $run st] [expr {$dt - 0.6 * $slow}]] break
    dict set run st $st
    set earned [expr {[dict get $st made] / 2}]
    if {$earned > [dict get $run earned]} {
        dict set run charges [expr {min(3, [dict get $run charges] + $earned - [dict get $run earned])}]
        dict set run earned $earned
        lappend said charge
    }
    if {[dict get $st over] ne ""} { return [Ends $run $said] }
    list $run $said
}

# The leg over: what it was worth, and what goes on.
proc ::odyssey::rescue::Ends {run said} {
    set st [dict get $run st]
    set met [expr {[dict get $st made] >= [dict get $st quota]}]
    set last [dict create points 0 gold 0 air [dict get $st air] made [dict get $st made] quota [dict get $st quota] why "" restored 0]
    if {[dict get $st over] eq "lost" || !$met} {
        set why objective
        if {[dict get $st over] eq "lost"} { set why [dict get $st reason] }
        dict set last why $why
        dict set run last $last
        dict set run at retry
        return [list $run [lappend said [list again $why]]]
    }
    set gold [expr {$met && [dict get $st crashes] == 0}]
    set points [expr {[dict get $st points] + 100 + 200 * $gold}]
    set left [expr {[dict get $st lives] + ([dict get $st course] == 3)}]
    dict set run shields [expr {min(3, $left + $gold)}]
    dict set run airbank [expr {min(6, int([dict get $st air]))}]
    dict set run reserves [dict get $run charges]
    if {[dict get $st route] ne ""} { dict set run branch [dict get $st route] }
    dict incr run bank $points
    dict incr run golds $gold
    dict set run seconds [expr {[dict get $run seconds] + [dict get $st seconds]}]
    dict set run last [dict replace $last points $points gold $gold restored [expr {[dict get $run shields] > [dict get $st lives]}]]
    lappend said [list leg [expr {$gold ? "gold" : "clear"}]]
    if {[dict get $run index] == 5} {
        dict set run at home
        lappend said home
    } else { dict set run at card }
    list $run $said
}

# none, bronze: home; silver: four gold legs; gold: six, and none flown twice.
proc ::odyssey::rescue::medal {run} {
    if {[dict get $run at] ne "home"} { return none }
    if {[dict get $run golds] >= 6 && [dict get $run retries] == 0} { return gold }
    if {[dict get $run golds] >= 4} { return silver }
    return bronze
}

package provide odyssey::rescue 0.1.0
