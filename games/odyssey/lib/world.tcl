# odyssey::world — what is seen: the vessel, the red cell and the way from one to the other,
# with the ships and all that is in the way. What is shown follows from the state of the
# rules alone, so that a leg flown again, or shown again, is right by itself.

package require Tcl 8.6-
package require odyssey::legs 0.1
package require odyssey::rules 0.1
package require odyssey::stage 0.1
package require odyssey::vessel 0.1
package require odyssey::cell 0.1
package require odyssey::craft 0.1
package require odyssey::lab 0.1

namespace eval ::odyssey::world {
    variable SIGHT 43.0        ;# units ahead things are drawn: as far as the haze lets see
    variable TIMES 1500.0      ;# smaller, in the cell
    variable Calm 0
    variable FIRST 0.30        ;# how large the crowd is when it is first seen: the ship is inside it
    variable Taken {}          ;# things of this leg that are gone: by their number
    variable Veil 1.0          ;# how open the haze is: a leg begins with it nearly shut
    variable Todo {}
    variable Steps 0
}

proc ::odyssey::world::veil {open} { variable Veil; set Veil $open }
proc ::odyssey::world::calm {on} { variable Calm; set Calm $on }

# Both worlds to be built; work builds them.
proc ::odyssey::world::begin {} {
    variable Todo
    variable Steps
    set Todo [concat [::odyssey::craft::steps] [::odyssey::vessel::steps] [::odyssey::cell::steps] [::odyssey::lab::steps]]
    set Steps [llength $Todo]
}
# About ms milliseconds of building; 1 when all of it stands.
proc ::odyssey::world::work {ms} {
    variable Todo
    set end [expr {[clock microseconds] + 1000 * $ms}]
    while {[llength $Todo]} {
        set step [lindex $Todo 0]
        set Todo [lrange $Todo 1 end]
        {*}$step
        if {[clock microseconds] >= $end} break
    }
    expr {![llength $Todo]}
}
proc ::odyssey::world::built {} { variable Todo; variable Steps; expr {$Steps ? 1.0 - double([llength $Todo]) / $Steps : 0.0} }
proc ::odyssey::world::clear {} {
    variable Todo {}
    variable Steps 0
    foreach k {vessel/* rbc/* crowd/* dark/* oxy/* solid glow finch kite membrane lab/*} { ::odyssey::stage::drop $k }
    set ::odyssey::cell::Gone {}
}

# None of it seen (the lab has the picture), and the haze as in flight.
proc ::odyssey::world::away {} {
    variable Open 1.0
    ::odyssey::stage::haze 1.0
    ::odyssey::craft::clean
    variable Away {}
    dict for {key m} $::odyssey::stage::Mols {
        if {[string match lab/* $key] || [string match hud* $key] || ![molinfo $m get drawn]} continue
        lappend Away $key
        ::odyssey::stage::seen $key 0
    }
}
proc ::odyssey::world::again {} { variable Away; foreach key $Away { ::odyssey::stage::seen $key 1 }; set Away {} }

# Which world: 0 the vessel, 1 the cell, between them on the way. Leg 3 ends in the cell
# when the fork is passed with air aboard; leg 6 in the vessel, once through the exit.
proc ::odyssey::world::part {st} {
    set course [dict get $st course]
    set s [dict get $st s]
    set long [dict get $st length]
    if {$course == 2 && [dict get $st route] ne "" && [dict get $st made] >= 1} {
        return [expr {max(0.0, min(1.0, ($s - 75.0) / ($long - 75.0)))}]
    }
    if {$course == 6 && $s > 113 && [dict get $st made] >= 1} { return [expr {max(0.0, min(1.0, ($long - $s) / ($long - 113.0)))}] }
    expr {$course > 2 ? 1.0 : 0.0}
}

# How large the vessel and the cell are seen at a part, {vessel cell}, 0 for one not seen,
# and how open the haze is.
proc ::odyssey::world::Sizes {part} {
    variable TIMES
    variable Calm
    if {$part <= 0} { return {1.0 0 1.0} }
    if {$part >= 1} { return {0 1.0 1.0} }
    if {$Calm} {
        # no rushing: the haze closes, and opens on the other world
        set open [expr {max(0.04, abs(2 * $part - 1))}]
        if {$part < 0.5} { return [list 1.0 0 $open] }
        return [list 0 1.0 $open]
    }
    set e [expr {$part * $part * (3 - 2 * $part)}]
    if {$e < 0.5} {
        # (the vessel is lost in the haze, but not at once)
        set grow [expr {$TIMES ** $e}]
        return [list $grow 0 [expr {$grow ** 0.72}]]
    }
    variable FIRST
    set grow [expr {$FIRST ** (2 * (1 - $e))}]
    list 0 $grow [expr {$grow ** 0.8}]
}

# A leg begins: nothing is gone yet.
proc ::odyssey::world::fresh {} { variable Taken {}; ::odyssey::cell::forget; ::odyssey::craft::forget }
# A leg shown from the middle: what is behind Finch is gone.
proc ::odyssey::world::passed {st} {
    variable Taken
    fresh
    for {set i 0} {$i < [dict get $st next]} {incr i} { lappend Taken $i }
}
# Thing i taken, or led away, at a state.
proc ::odyssey::world::took {st i} {
    variable Taken
    lappend Taken $i
    switch [lindex [dict get $st events] $i 0] {
        kite {
            foreach {- d x y} [::odyssey::rules::thing $st $i] break
            ::odyssey::craft::lay [list $x $y [expr {-[dict get $st s] - $d}]]
        }
        air { if {[part $st] >= 0.5} { ::odyssey::cell::taken $st $i } }
        drone { ::odyssey::craft::leave $st $i }
    }
}
# dt seconds on for what is on its way out.
proc ::odyssey::world::pass {dt} { ::odyssey::cell::pass $dt; ::odyssey::craft::pass $dt }

# The picture of a state from a pose; t a clock for what turns. back: how far behind Finch
# there is something to see (the replay looks that way). part: another world than the
# state's own.
proc ::odyssey::world::show {st pose t {back 8.0} {part ""}} {
    variable SIGHT
    variable Taken
    if {$part eq ""} { set part [part $st] }
    variable Veil
    foreach {vessel cell open} [Sizes $part] break
    set open [expr {$open * $Veil}]
    ::odyssey::stage::look $pose
    if {![info exists ::odyssey::world::Open] || $::odyssey::world::Open != $open} { set ::odyssey::world::Open $open; ::odyssey::stage::haze $open }
    ::odyssey::vessel::show $st $vessel $back
    # (small, the crowd must reach as far behind as the eye is)
    ::odyssey::cell::show $st $cell [expr {max($back, 6.5 / max($cell, 0.1))}]
    ::odyssey::craft::clean
    set inside [expr {$part >= 0.5}]
    set used [::odyssey::cell::pass 0]
    ::odyssey::craft::leaving
    foreach {ex ey ez} [dict get $pose eye] break
    set reds 0
    set kite [dict get $st towing]
    ::odyssey::stage::seen membrane 0
    if {$vessel == 1 || $cell == 1} {
        set n [llength [dict get $st events]]
        for {set i 0} {$i < $n} {incr i} {
            if {$i in $Taken} continue
            foreach {kind d x y r} [::odyssey::rules::thing $st $i] break
            if {$d > $SIGHT} break
            # (what was passed goes by the camera; nothing is drawn round the eye)
            set z [expr {-[dict get $st s] - $d}]
            if {$d < -$back || ($kind ni {valve exit fork} && sqrt(($x - $ex) ** 2 + ($y - $ey) ** 2 + ($z - $ez) ** 2) < 2.0)} continue
            if {$kind eq "kite"} { ::odyssey::craft::kite $st $i $t; set kite 2; continue }
            if {$kind eq "cell"} {
                if {$inside} { lappend used [::odyssey::cell::obstacle $i $st] } elseif {$reds < 3} {
                    ::odyssey::stage::seen rbc/$reds 1
                    ::odyssey::vessel::obstacle $reds $i $st [list $x $y $z] 1.42
                    incr reds
                }
            }
            if {$kind eq "air" && $inside} {
                lappend used {*}[::odyssey::cell::oxygen $i $st]
                set g [::odyssey::stage::id glow]
                graphics $g color [::odyssey::stage::hue pale]
                foreach p [::odyssey::cell::oxygens $st $i] { graphics $g sphere $p radius 0.13 resolution 9 }
            }
            ::odyssey::craft::thing $st $i $inside
        }
    } elseif {$vessel > 1 && [dict get $st course] == 2} {
        # the chosen cell ahead comes nearer while it grows
        set e [expr {log($vessel) / log($::odyssey::world::TIMES) / 0.5}]
        set far [expr {13.0 * (1 - $e) ** 1.25 * $vessel + 0.4}]
        ::odyssey::stage::seen rbc/0 1
        ::odyssey::stage::put [::odyssey::stage::id rbc/0] [list [dict get $st x] [dict get $st y] [expr {-[dict get $st s] - $far}]] \
            [::odyssey::stage::times [::odyssey::stage::turn x [expr {50 * (1 - $e)}]] [::odyssey::stage::turn z [expr {25 * $t}]]] [expr {1.42 * $vessel}]
        set reds 1
    }
    for {set i $reds} {$i < 3} {incr i} { ::odyssey::stage::seen rbc/$i 0 }
    foreach key {dark/0 dark/1 dark/2 oxy/0a oxy/0b oxy/1a oxy/1b} { if {$key ni $used} { ::odyssey::stage::seen $key 0 } }
    if {$kite == 1} { ::odyssey::craft::kite $st -1 $t }
    if {!$kite} { ::odyssey::stage::seen kite 0 }
    ::odyssey::craft::finch $st $t
    foreach key {solid glow} { ::odyssey::stage::put [::odyssey::stage::id $key] {0 0 0} }
    return ""
}

package provide odyssey::world 0.1.0
