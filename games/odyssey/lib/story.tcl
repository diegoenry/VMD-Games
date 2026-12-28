# odyssey::story — every word of the game (pure Tcl): Kite's call, what comes next and what
# to do about it, the cards between the legs, the scene in which Kite is found, the facts
# told at the end (docs/facts.md: where they come from).

package require Tcl 8.6-
package require odyssey::rules 0.1

namespace eval ::odyssey::story {
    variable LEVELS {Cadet Pilot Ace}
    variable CALL {
        "KITE TO ANY SHIP: WE ARE ADRIFT IN THE STREAM."
        "THE ENGINE IS OUT, AND THE AIR WILL NOT LAST."
        "FOLLOW OUR LOGGERS. PLEASE HURRY."
    }
    # what counts in a leg, by the kind it wants
    variable GOALS {log "LOGGERS" valve "OPENINGS" air "AIR TANK" kit "REPAIR KITS" drone "DRONES PASSED" kite "KITE ON THE CABLE" exit "TOW KITE OUT"}
    # after each leg flown well, by its course
    variable AFTER {
        "The loggers hold Kite's track. It leads downstream."
        "Past the Bellows. Kite's beacon is faint, but it is there."
        "You are 1500 times smaller. Each cluster of beads is one hemoglobin."
        "Repaired. Kite's beacon is close now."
        "The patrol has lost you. Kite's beacon is close now."
        "Kite is on the cable. Its crew has little air left: find the way out."
        "Both crews are home."
    }
    # when Kite is found: {from this second, who, what}
    variable FOUND {
        {0.0 FINCH "KITE, THIS IS FINCH. CABLE AWAY."}
        {1.7 KITE "WE SEE YOUR LIGHTS! TAKE US HOME."}
    }
    variable FACTS {
        {"Without oxygen, one half of a hemoglobin stands turned by 14 degrees against the other. The lab (key I) plays that turn."
            "measured on PDB 2HHB and 2DN1"}
        {"When oxygen leaves hemoglobin, the iron that held it moves out of the plane of its heme, from about 0.1 to 0.4 angstroms."
            "J Mol Biol 1984, PMID 6726807"}
        {"A red cell is so full of hemoglobin, about 350 grams a litre, that its molecules stand 6.7 nanometres apart: hardly more than their own width."
            "BioNumbers 107470, and arithmetic"}
        {"About nine in ten cells of a human body belong to the blood and its making. Most are red cells, like the one you flew through."
            "PLoS Biol 2016, PMID 27541692"}
        {"A red cell lives for about 106 days on average, as measured in nine people."
            "Am J Hematol 2015, PMID 25293624"}
        {"A red cell is about 7.7 micrometres wide. More than a thousand hemoglobins stand side by side from one edge to the other."
            "BioNumbers 108239, and arithmetic"}
    }
}

proc ::odyssey::story::level {n} { variable LEVELS; lindex $LEVELS $n }
proc ::odyssey::story::call {} { variable CALL; return $CALL }
proc ::odyssey::story::onward {course} { variable AFTER; lindex $AFTER $course }
proc ::odyssey::story::facts {} { variable FACTS; llength $FACTS }
# Fact n (they go round): {fact source}
proc ::odyssey::story::fact {n} { variable FACTS; lindex $FACTS [expr {$n % [llength $FACTS]}] }

# What Kite and Finch say, secs into the scene: {who what}
proc ::odyssey::story::found {secs} {
    variable FOUND
    foreach line $FOUND { if {$secs >= [lindex $line 0]} { set now [lrange $line 1 2] } }
    return $now
}

# What counts in a leg and how far it is: "LOGGERS 1 / 2"
proc ::odyssey::story::goal {st} {
    variable GOALS
    set text [dict get $GOALS [dict get $st wants]]
    if {[dict get $st quota] < 2} {
        if {[dict get $st made]} { return "$text: DONE" }
        return $text
    }
    return "$text [dict get $st made] / [dict get $st quota]"
}

# Why a leg was lost.
proc ::odyssey::story::why {last course} {
    switch [dict get $last why] {
        air { return "The air ran out." }
        shields { return "The last shield is gone." }
        exit { return "The exit was missed." }
    }
    switch $course {
        2 { return "No air aboard: a tank was needed for the way in." }
        5 { return "Kite was not reached." }
        6 { return "The exit was missed." }
    }
    set words [dict get {0 loggers 1 openings 3 "repair kits" 4 drones} $course]
    return "[dict get $last made] $words of [dict get $last quota] that were needed."
}

# The next thing of the way, "" for none: name, hint (what to do), hue, dx dy (where it is
# from Finch, "" when there is nothing to steer for), d.
proc ::odyssey::story::next_up {st inside} {
    set thing [::odyssey::rules::thing $st [dict get $st next]]
    if {![llength $thing]} { return "" }
    foreach {kind d x y r err} $thing break
    if {$d > 34} { return "" }
    set dx [expr {$x - [dict get $st x]}]
    set dy [expr {$y - [dict get $st y]}]
    set on [expr {$err < $r}]
    switch $kind {
        cell {
            set name [lindex {"RED CELL" "HEMOGLOBIN WITHOUT OXYGEN"} $inside]
            set hue hazard
            set hint [lindex {"clear of it" "steer clear"} [expr {$err < $r + 0.25}]]
            foreach v {dx dy} { set $v "" }
        }
        drone {
            set name "PATROL DRONE"
            set hue violet
            set hint "steer clear, or D for a decoy"
            if {$d > 10} { set hint "D sends a decoy when it is near" }
            if {[dict get $st cool] > 0} { set hint "steer clear" }
            foreach v {dx dy} { set $v "" }
        }
        fork {
            set name "THE FORK"
            set hue cyan
            set hint "left: the quiet way     right: past the patrol"
            foreach v {dx dy} { set $v "" }
        }
        valve - exit {
            set name [dict get {valve OPENING exit "THE WAY OUT"} $kind]
            set hue [dict get {valve gold exit cyan} $kind]
            set hint [lindex {"steer into the ring" "straight through"} $on]
            if {$kind eq "valve" && $on && $r < 1.3} { set hint "narrow now: D brakes" }
        }
        default {
            set name [dict get {log LOGGER kit "REPAIR KIT" air "AIR TANK" kite KITE} $kind]
            if {$kind eq "air" && $inside} { set name "HEMOGLOBIN WITH OXYGEN" }
            set hue [dict get {log cyan kit cyan air air kite gold} $kind]
            set hint "steer to it"
            if {$on} { set hint "on course" }
            if {$on && $d <= 10} { set hint [dict get {log "D: RECOVER" kit "D: RECOVER" air "D: TAKE THE AIR" kite "D: THROW THE CABLE"} $kind] }
        }
    }
    dict create kind $kind name $name hint $hint hue $hue dx $dx dy $dy d $d
}

# What a D that did nothing is answered with.
proc ::odyssey::story::nope {why} {
    dict get {steer "nothing to take here: steer" aim "not in the ring" closer "too far yet" recharging "the decoy is not ready" focus "no Focus left"} $why
}

package provide odyssey::story 0.1.0
