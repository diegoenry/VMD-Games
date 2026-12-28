# odyssey::lab — the molecules of the game to look at: hemoglobin without oxygen and with it,
# and myoglobin, turned by the arrows; D plays the turn between hemoglobin's two forms.
# Molecules: lab/0 (2HHB), lab/1a lab/1b (2DN1 by its halves), lab/2 (1MBN).

package require Tcl 8.6-
package require odyssey::stage 0.1
package require odyssey::cell 0.1

namespace eval ::odyssey::lab {
    variable TITLES {"HEMOGLOBIN WITHOUT OXYGEN" "HEMOGLOBIN WITH OXYGEN" "MYOGLOBIN"}
    variable TEXTS {
        {"PDB 2HHB. Four chains, each with a heme (red) that can hold one O2." "D: how it turns when oxygen comes and goes"}
        {"PDB 2DN1. An O2 (white) sits on the iron of each of the four hemes." "D: how it turns when oxygen comes and goes"}
        {"PDB 1MBN. One chain and one heme: it stores oxygen in muscle." "Hemoglobin is built from four chains much like this one"}
    }
    variable HERE $::odyssey::cell::HERE
    variable FAR 6.0           ;# units from the eye
    variable S
    array set S {which 0 about 20 over 15 near 1.0 part 0.0 goal 0 idle 0.0}
}

# What there is to build, a command each.
proc ::odyssey::lab::steps {} { lmap i {0 1a 1b 2} { list ::odyssey::lab::Load $i } }
proc ::odyssey::lab::Load {i} {
    variable HERE
    lassign [dict get {0 {2HHB "A B C D"} 1a {2DN1 "A B"} 1b {2DN1 "C D"} 2 {1MBN ""}} $i] file chains
    set where ""
    if {$chains ne ""} { set where "and chain $chains" }
    set one "and chain A C"
    set two "and chain B D"
    if {$i eq "2"} { set one ""; set two "and none" }
    set reps {}
    foreach {pair hue} [list $one gold $two cyan] { lappend reps [list "protein $where $pair" {NewCartoon 0.30 12 4.1} $hue $::odyssey::stage::SURFACE] }
    lappend reps [list "resname HEM $where" {Licorice 0.45 12 12} blood $::odyssey::stage::GLOW] [list "resname HEM and name FE $where" {VDW 0.6 16} heme $::odyssey::stage::GLOW] \
        [list "resname OXY $where" {VDW 0.7 16} pale $::odyssey::stage::GLOW]
    set m [::odyssey::stage::loaded lab/$i "Odyssey lab [expr {1 + [string index $i 0]}]" [file join $HERE $file.pdb] $reps]
    if {$i eq "2"} {
        set all [atomselect $m protein]
        set ::odyssey::cell::Middle(myo) [measure center $all]
        $all delete
    }
}

proc ::odyssey::lab::enter {} { variable S; array set S {about 20 over 15 near 1.0 part 0.0 goal 0 idle 0.0} }
proc ::odyssey::lab::leave {} { foreach i {0 1a 1b 2} { ::odyssey::stage::seen lab/$i 0 } }

# left right up down turn it, faster slower bring it nearer or farther, 1 2 3 choose, act
# plays the turn.
proc ::odyssey::lab::press {key} {
    variable S
    set S(idle) 0.0
    switch $key {
        left { set S(about) [expr {$S(about) - 9}] }
        right { set S(about) [expr {$S(about) + 9}] }
        up { set S(over) [expr {max(-85, $S(over) - 9)}] }
        down { set S(over) [expr {min(85, $S(over) + 9)}] }
        faster { set S(near) [expr {min(3.0, $S(near) * 1.18)}] }
        slower { set S(near) [expr {max(0.6, $S(near) / 1.18)}] }
        1 - 2 - 3 { set S(which) [expr {$key - 1}]; set S(part) [expr {$S(which) == 0}]; set S(goal) $S(part) }
        act {
            if {$S(which) == 2} return
            # (the turn is shown on the form with oxygen, from where the one looked at is)
            if {$S(which) == 0} { set S(which) 1; set S(part) 1.0; set S(goal) 1 }
            set S(goal) [expr {!$S(goal)}]
        }
    }
}

proc ::odyssey::lab::step {dt} {
    variable S
    set S(idle) [expr {$S(idle) + $dt}]
    # (left alone it turns by itself)
    if {$S(idle) > 1.5 && !$::odyssey::world::Calm} { set S(about) [expr {$S(about) + 14 * $dt}] }
    set by [expr {$dt / 1.4}]
    set S(part) [expr {$S(goal) > $S(part) ? min($S(goal), $S(part) + $by) : max($S(goal), $S(part) - $by)}]
}

# What the screen says of it: title, two lines, how far the turn is (degrees, "" for none).
proc ::odyssey::lab::status {} {
    variable S
    variable TITLES
    variable TEXTS
    set title [lindex $TITLES $S(which)]
    set text [lindex $TEXTS $S(which)]
    set a [lindex $text 0]
    set b [lindex $text 1]
    if {$S(which) == 1 && $S(part) > 0} {
        set title [lindex {"OXYGEN LEAVING" "OXYGEN COMING" "HEMOGLOBIN WITHOUT OXYGEN"} [expr {$S(part) == 1 ? 2 : !$S(goal)}]]
        set a "One half against the other: [format %.1f [::odyssey::cell::turned_part $S(part)]] degrees"
    }
    list $title $a $b
}

proc ::odyssey::lab::show {} {
    variable S
    variable FAR
    ::odyssey::stage::look {eye {0 0 0} right {1 0 0} up {0 1 0} back {0 0 1}}
    set turn [::odyssey::stage::times [::odyssey::stage::turn x $S(over)] [::odyssey::stage::turn y $S(about)]]
    set k [expr {$::odyssey::cell::SCALE * 1.65 * $S(near)}]
    set at [list 0 [expr {0.09 * $FAR}] -$FAR]
    foreach i {0 1a 1b 2} { ::odyssey::stage::seen lab/$i [expr {[string index $i 0] == $S(which)}] }
    switch $S(which) {
        0 { ::odyssey::stage::put [::odyssey::stage::id lab/0] $at $turn $k [::odyssey::cell::middle dark] }
        2 { ::odyssey::stage::put [::odyssey::stage::id lab/2] $at $turn [expr {1.5 * $k}] $::odyssey::cell::Middle(myo) }
        1 {
            set mid [::odyssey::cell::middle oxy]
            # (the oxygens are there while it is less than half turned)
            foreach i {1a 1b} { mol showrep [::odyssey::stage::id lab/$i] 4 [expr {$S(part) < 0.5}] }
            ::odyssey::stage::put [::odyssey::stage::id lab/1a] $at $turn $k $mid
            set first ""
            if {$S(part) > 0} { set first [::odyssey::cell::screw [::odyssey::cell::eased $S(part)]] }
            ::odyssey::stage::put [::odyssey::stage::id lab/1b] $at $turn $k $mid $first
        }
    }
}

package provide odyssey::lab 0.1.0
