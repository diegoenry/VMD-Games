# racetrack::driver — scripted drivers, the rivals a player races (pure Tcl).
#
# They drive the player's car by the player's rules, 0.2 s slow to react:
#   hands-off  throttle down, nothing else
#   flat-out   never brakes, steers for the middle
#   careful    corners at 90% of what the grip allows, in the middle
#   expert     at all of it, on the inside line
#   boost      the expert, who also steers for pickups and uses them
# None of the RIVALS boosts, so there is always time left for a player to find.
# (The design's prototype.py, race, is what they are tested against.)

package require Tcl 8.6-
package require vmdkit
package require racetrack::car 0.2

namespace eval ::racetrack::driver {
    variable NAMES {hands-off flat-out careful expert boost}
    variable RIVALS {flat-out careful expert}
    variable SKILL {careful 0.9 expert 1.0 boost 1.0}
    variable REACTION 12       ;# ticks
    variable RACE 3500.0       ;# m: about how long a race is
    variable PATIENCE 1500     ;# s: a race not done by then never is,
    variable CRAWL 4.0         ;# unless it is so long that this many m/s would not do it
}

# The laps of a race on a circuit n metres long: 3, 2 or 1.
proc ::racetrack::driver::laps_for {n} {
    variable RACE
    expr {max(1, min(3, int(floor($RACE / $n + 0.5))))}
}

# What a driver knows of a circuit: smooth (the bends ahead, averaged), limit
# (the speed to be under at each metre) and line (where to drive, + left).
proc ::racetrack::driver::brief {who c} {
    variable SKILL
    set n [dict get $c n]
    set K [dict get $c K]
    # each bend over 21 m
    set around [concat [lrange $K end-9 end] $K [lrange $K 0 9]]
    set sum 0.0
    foreach k [lrange $around 0 20] { set sum [expr {$sum + $k}] }
    set smooth [list [expr {$sum / 21}]]
    foreach out [lrange $around 0 end-21] in [lrange $around 21 end] {
        set sum [expr {$sum + $in - $out}]
        lappend smooth [expr {$sum / 21}]
    }
    if {![dict exists $SKILL $who]} {
        return [dict create smooth $smooth limit "" line ""]
    }
    set skill [dict get $SKILL $who]
    set limit {}
    set line {}
    foreach k $smooth g [dict get $c grip] near [concat [lrange $smooth 8 end] [lrange $smooth 0 7]] {
        set k [expr {max(abs($k), 1e-9)}]
        set at 0.0
        if {$skill == 1} {
            # the inside line is wider, and shorter
            set k [expr {$k / (1 + 2.2 * $k)}]
            if {abs($near) > 0.003} { set at [expr {2.2 * (($near > 0) - ($near < 0)) * min(1.0, abs($near) / 0.02)}] }
        }
        lappend limit [expr {min(99.0, $skill * sqrt($::racetrack::car::GRIP * $g / $k))}]
        lappend line $at
    }
    # braking starts in time: twice round, backward
    set spare [expr {1.5 * $::racetrack::car::BRAKE}]
    set next [lindex $limit 0]
    foreach round {1 2} {
        for {set i [expr {$n - 1}]} {$i >= 0} {incr i -1} {
            set next [expr {min([lindex $limit $i], sqrt($next * $next + $spare))}]
            lset limit $i $next
        }
    }
    dict create smooth $smooth limit $limit line $line
}

# What the driver does now: {input car}. The car carries the driver's reaction
# (queue): what it decides now it does 12 ticks later.
proc ::racetrack::driver::input {who brief car c} {
    variable REACTION
    set idle {throttle 1 brake 0 steer 0 boost 0}
    if {![dict exists $car queue] || [dict get $car down] > 0} { dict set car queue {} }
    if {[dict get $car down] > 0 || [dict get $car air] ne ""} { return [list $idle $car] }
    set n [dict get $c n]
    set s [dict get $car s]; set d [dict get $car d]
    set v [dict get $car v]; set w [dict get $car w]
    set loop [expr {[dict get $car loop] ne ""}]
    set i [expr {int($s) % $n}]
    set gas 1; set brake 0; set steer 0; set boost 0
    set limit [dict get $brief limit]
    if {$limit ne "" && !$loop} {
        set top [lindex $limit [expr {int($s + 0.2 * $v) % $n}]]
        set gas [expr {$v <= $top}]
        set brake [expr {$v > $top + 0.7}]
    }
    if {$who ne "hands-off"} {
        set aim 0.0
        if {$limit ne ""} { set aim [lindex [dict get $brief line] $i] }
        if {$who eq "boost" && abs([lindex [dict get $brief smooth] $i]) < 0.008} {
            foreach p [dict get $c pickups] {
                set gap [expr {[lindex $p 0] - $s}]
                set gap [expr {$gap - $n * floor($gap / $n)}]
                if {$gap > 4 && $gap < 0.9 * $v} { set aim [lindex $p 1]; break }
            }
            if {[dict get $car charge] > 0} {
                set boost [expr {([dict get $car charge] > 0.25 && [lindex $limit [expr {int($s + 60) % $n}]] > 36)
                    || ([dict get $car boosting] && [lindex $limit [expr {int($s + 25) % $n}]] > $v)}]
            }
        }
        set asks 0.0
        if {!$loop} { set asks [expr {$v * $v * [lindex [dict get $c K] $i]}] }
        set help [expr {$::racetrack::car::ASSIST * $::racetrack::car::GRIP}]
        set u [expr {$asks - max(-$help, min($help, $asks)) + 6 * ($aim - $d - 0.28 * $w)}]
        set steer [expr {($u > 3) - ($u < -3)}]
    }
    dict lappend car queue [list $gas $brake $steer]
    set gas 1; set brake 0; set steer 0
    if {[llength [dict get $car queue]] > $REACTION} {
        foreach {gas brake steer} [lindex [dict get $car queue] 0] break
        dict set car queue [lrange [dict get $car queue] 1 end]
    }
    list [dict create throttle $gas brake $brake steer $steer boost $boost] $car
}

# A whole race from the lights: {t marks off wall fall trace}. trace is the
# car's place (car::spot, as {s phi d z}) ten times a second and at the finish;
# t is Inf for a driver who never gets there. progress, a kit progress command,
# hears the metres done and the metres in all every second.
proc ::racetrack::driver::race {c who laps {progress ""}} {
    variable PATIENCE
    variable CRAWL
    set brief [brief $who $c]
    set car [::racetrack::car::new $laps]
    set total [expr {$laps * [dict get $c n]}]
    set patience [expr {max($PATIENCE, $total / $CRAWL)}]
    set trace {}
    set off 0; set wall 0; set fall 0
    while {![dict get $car finished] && [dict get $car clock] < 60 * $patience} {
        set clock [dict get $car clock]
        if {$clock % 6 == 0} { lappend trace [dict values [::racetrack::car::spot $car $c]] }
        if {$clock % 60 == 0} { vmdkit tick $progress [expr {int(max(0, min($total, [dict get $car s])))}] $total }
        foreach {in car} [input $who $brief $car $c] break
        set car [::racetrack::car::tick $car $in $c]
        foreach e [dict get $car events] {
            switch -- [lindex $e 0] {
                grass { incr off }
                fence { incr wall }
                fell { incr fall }
            }
        }
    }
    vmdkit tick $progress $total $total
    lappend trace [dict values [::racetrack::car::spot $car $c]]
    set t Inf
    if {[dict get $car finished]} { set t [lindex [dict get $car marks] end] }
    dict create t $t marks [dict get $car marks] off $off wall $wall fall $fall trace $trace
}

package provide racetrack::driver 0.2.0
