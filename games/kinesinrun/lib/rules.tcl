# kinesinrun::rules — one step of the game (pure Tcl). It draws nothing and plays nothing:
# it takes a state and a time and returns the new state and what happened, a list of
# events the picture, the HUD and the sound listen to:
#
#   {jump} {mega auto} {land speed} {step side}     the runner; auto: the boots did it
#   {pickup kind lane high reward} {miss kind}
#   {clear kind} {hit kind lane} {shielded kind lane} {smash kind lane}
#   {boost} {boostend} {leg n} {lastlife} {won} {lost kind}
#
# The rules are those of the first Kinesin Run 3D, held to it by tests/fixtures. A state is
# a dict: s the metre, x the place round the tube and lane the one asked for, y the height
# and vy its speed, life, score, count (pickups), combo (without a miss), time, atp
# (charges), boost magnet spring (seconds left), mega boots shield (0 or 1), next (the
# object ahead), over ("", won, lost).

package require Tcl 8.6-
package require kinesinrun::course 0.1

namespace eval ::kinesinrun::rules {
    namespace export new press step medal next_up
    variable STEP 0.02         ;# s: the longest step the run is reckoned in
    variable STRIDE 1.6        ;# m from one footfall to the next
    variable BOOST 2.4
    variable SILVER 0.80       ;# of all pickups
    variable GOLD 0.95
}

proc ::kinesinrun::rules::new {c} {
    dict create s 0.0 x 0.0 lane 0 y 0.0 vy 0.0 life 3 score 0 count 0 combo 0 time 0.0 \
        atp 1 boost 0 mega 0 boots 0 shield 0 magnet 0 spring 0 next 0 over ""
}

# A key: left right jump mega land boost. {state events}
proc ::kinesinrun::rules::press {st c key} {
    variable BOOST
    set events {}
    if {[dict get $st over] ne ""} { return [list $st {}] }
    dict with st {
        switch -- $key {
            left - right {
                # one lane more is kept waiting, no further; the other way at once
                set way [expr {$key eq "left" ? -1 : 1}]
                if {($lane - $x) * $way < 0} { set lane [expr {round($x)}] }
                if {($lane - $x) * $way <= 1} { incr lane $way }
            }
            jump {
                if {$y <= 0 || ($spring > 0 && $vy < 0)} { set vy 8.2; lappend events jump }
            }
            mega {
                if {!$y && !$vy} { set mega 1; set vy 14.4; lappend events {mega 0} }
            }
            land { set vy -9 }
            boost {
                if {$atp > 0 && !$boost} { incr atp -1; set boost $BOOST; lappend events boost }
            }
        }
    }
    list $st $events
}

# dt seconds on. {state events}
proc ::kinesinrun::rules::step {st c dt} {
    variable STEP
    set events {}
    while {$dt > 1e-9 && [dict get $st over] eq ""} {
        set h [expr {min($STEP, $dt)}]
        set dt [expr {$dt - $h}]
        foreach {st said} [One $st $c $h] break
        lappend events {*}$said
    }
    list $st $events
}

proc ::kinesinrun::rules::One {st c h} {
    variable STRIDE
    set events {}
    # (what is ahead, all "" after the last one)
    set obj [lindex [dict get $c events] [dict get $st next]]
    set at [lindex $obj 0]; set kind [lindex $obj 1]; set where [lindex $obj 2]; set high [lindex $obj 3]
    set speed [dict get $c speed]
    # the boots jump a wide break by themselves
    if {$kind eq "breach" && [dict get $st boots] && ![dict get $st y] && ![dict get $st vy]} {
        set ahead [expr {$at - [dict get $st s]}]
        if {$ahead <= 0.82 * $speed && $ahead > 0} {
            dict set st boots 0
            dict set st mega 1
            dict set st vy 14.4
            lappend events {mega 1}
        }
    }
    dict with st {
        set time [expr {$time + $h}]
        set magnet [expr {max(0, $magnet - $h)}]
        set spring [expr {max(0, $spring - $h)}]
        set fast [expr {$boost > 0}]
        set boost [expr {max(0, $boost - $h)}]
        if {$fast && !$boost} { lappend events boostend }
        set was $s
        set s [expr {$s + $h * $speed * ($boost > 0 ? 1.6 : 1.0)}]
        set x [expr {$x + max(-4 * $h, min(4 * $h, $lane - $x))}]
        set vy [expr {$vy - 18 * $h}]
        set ceiling [expr {$mega ? 6.0 : 3.0}]
        set above $y
        set y [expr {min($ceiling, max(0, $y + $h * $vy))}]
        if {$above > 0 && $y <= 0} { lappend events [list land [expr {-$vy}]] }
        if {$y <= 0 || $y >= $ceiling} { set vy 0 }
        if {!$y} {
            set mega 0
            set foot [expr {int($s / $STRIDE)}]
            if {$foot != int($was / $STRIDE)} { lappend events [list step [expr {$foot % 2}]] }
        }
    }
    set leg [expr {int([dict get $st s] / [dict get $c span])}]
    if {$leg != int($was / [dict get $c span]) && $leg < 4} { lappend events [list leg [expr {$leg + 1}]] }
    # a wide break is open from rim to rim
    if {$kind eq "breach"} {
        set half [expr {0.48 * $speed}]
        if {$s < $at - $half || ($s < $at + $half && $mega && $y > 0.25)} { return [list $st $events] }
    }
    if {$kind ne "" && ($kind eq "breach" || $s >= $at)} {
        dict incr st next
        foreach {st said} [Meet $st $kind $where $high] break
        lappend events {*}$said
        if {[dict get $st over] ne ""} { return [list $st $events] }
    }
    if {$s >= [dict get $c length]} {
        dict set st s [dict get $c length]
        if {[dict get $st count] >= [dict get $c goal]} {
            dict set st over won
            dict incr st score [expr {100 * [dict get $st life]}]
            lappend events won
        } else {
            dict set st over lost
            lappend events {lost short}
        }
    }
    list $st $events
}

# The runner at an object.
proc ::kinesinrun::rules::Meet {st kind where high} {
    dict with st {}
    set off [expr {abs([::kinesinrun::course::delta $where $x])}]
    if {$kind in $::kinesinrun::course::HAZARDS} {
        switch $kind {
            block { set clear [expr {$off >= 0.55 || $y > 0.98}] }
            wall { set clear [expr {$off >= 1.55 || $y > 0.98}] }
            gap { set clear [expr {$y > 0.3}] }
            sweep { set clear [expr {$off >= 1.5 || $y > 3.6}] }
            arch { set clear [expr {$y < 0.35}] }
            mine { set clear [expr {$off >= 0.55 || $y > 3.6}] }
            breach { set clear [expr {$mega && $y > 0.25}] }
        }
        if {$boost > 0 && $kind in {block wall mine sweep}} {
            dict incr st score 125
            return [list $st [list [list smash $kind $where]]]
        }
        if {$clear} {
            dict incr st score 50
            return [list $st [list [list clear $kind]]]
        }
        if {$shield} {
            dict set st shield 0
            return [list $st [list [list shielded $kind $where]]]
        }
        dict set st combo 0
        dict incr st life -1
        set events [list [list hit $kind $where]]
        switch [dict get $st life] {
            1 { lappend events lastlife }
            0 { dict set st over lost; lappend events [list lost $kind] }
        }
        return [list $st $events]
    }
    if {$magnet > 0 || ($off < 0.55 && abs($y - 1.65 * $high) < 1.05)} {
        dict incr st count
        dict incr st combo
        set reward [expr {100 + 20 * min(5, $combo)}]
        dict incr st score $reward
        switch $kind {
            boots { dict set st boots 1 }
            shield { dict set st shield 1 }
            atp { dict set st atp [expr {min(3, $atp + 1)}] }
            magnet { dict set st magnet 5 }
            spring { dict set st spring 6 }
        }
        return [list $st [list [list pickup $kind $where $high $reward]]]
    }
    dict set st combo 0
    list $st [list [list miss $kind]]
}

proc ::kinesinrun::rules::medal {st c} {
    variable SILVER
    variable GOLD
    if {[dict get $st over] ne "won"} { return none }
    # (whole numbers compared: 0.95 * 40 is not quite 38)
    set part [expr {[dict get $st count] / double([dict get $c pickups]) + 1e-9}]
    if {$part >= $GOLD && [dict get $st life] == 3} { return gold }
    if {$part >= $SILVER} { return silver }
    return bronze
}

# The lanes to go (right positive) from a lane to the nearest one that an object at where,
# reach lanes to each side, does not touch; 0 when it is safe already.
proc ::kinesinrun::rules::Aside {lane where reach} {
    foreach n {0 1 -1 2 -2 3 -3} {
        if {abs([::kinesinrun::course::delta $where [expr {$lane + $n}]]) >= $reach} { return $n }
    }
    return 0
}

# What the player does next: {kind words turn eta}, turn the lanes to go (right positive):
# to what is to be taken, or aside from what is not; eta the seconds left; "" when nothing
# is ahead.
proc ::kinesinrun::rules::next_up {st c} {
    set obj [lindex [dict get $c events] [dict get $st next]]
    set kind [lindex $obj 1]
    if {$kind eq ""} { return "" }
    foreach {at kind where high} $obj break
    dict with st {}
    set far [expr {max(0.0, ($at - $s) / [dict get $c speed])}]
    set eta [expr {max(0.0, $far - 0.6 * min($boost, $far / 1.6))}]
    set turn [expr {round([::kinesinrun::course::delta $where $x])}]
    set off [expr {abs([::kinesinrun::course::delta $where $x])}]
    set now [expr {$eta <= 0.61 && $y == 0}]
    set words ""
    switch $kind {
        block - wall {
            if {$off >= ($kind eq "wall" ? 1.55 : 0.55)} { set words "path clear" } elseif {$now} { set words "jump now" } else { set words "jump or dodge" }
        }
        gap { set words [expr {$now ? "jump now" : "jump the gap"}] }
        breach {
            if {$mega} { set words "stay up" } elseif {$boots} { set words "boots will jump" } elseif {$eta <= 0.94} { set words "mega jump now" } else { set words "mega jump ahead" }
        }
        arch { set words [expr {$y > 0 ? "land now" : "stay low"}] }
        mine { set words [expr {$off >= 0.55 ? "path clear" : "sidestep"}] }
        sweep { set words [expr {$off >= 1.5 ? "path clear" : "step aside"}] }
        default {
            set words [dict get {gold cargo atp ATP shield shield magnet magnet spring spring boots "jump boots"} $kind]
            if {$high} { set words [expr {$now && !$turn ? "jump now" : "jump for cargo"}] }
        }
    }
    if {$boost > $eta && $kind in {block wall mine sweep}} { set words "smash it" }
    switch $kind {
        gap - breach - arch { set turn 0 }
        block - mine { set turn [Aside $lane $where 0.55] }
        wall { set turn [Aside $lane $where 1.55] }
        sweep { set turn [Aside $lane $where 1.5] }
    }
    if {$words eq "smash it"} { set turn 0 }
    dict create kind $kind words $words turn $turn eta $eta
}

package provide kinesinrun::rules 0.1.0
