# odyssey::legs — the seven legs of the rescue: how long, what each asks for, what stands in
# the way (pure Tcl). Lengths and places are those of the game's first version.
#
# A thing of a layout is {kind s x y}: s along the way, x to the right, y up.

package require Tcl 8.6-

namespace eval ::odyssey::legs {
    namespace export leg plan route
    # title length quota wants (the kind that counts) act (what D does here)
    variable LEGS {
        {{Signal Drift}   92  2 log   Recover}
        {{The Bellows}    105 2 valve Brake}
        {{Two Currents}   92  1 air   Recover}
        {{Quiet Anchorage} 104 2 kit  Recover}
        {{Silent Running} 108 3 drone Decoy}
        {{Find Kite}      98  1 kite  Grapple}
        {{Last Breath}    120 1 exit  Recover}
    }
    variable PLANS {
        {cell 12 -3 1  log 24 2 1  cell 36 0 -2  log 48 -2 1  cell 61 -2 2  log 76 1 -2}
        {cell 11 3 1  valve 25 1 1  cell 40 2 0  valve 56 -1 1  cell 70 0 -2  valve 88 1 -1}
        {air 16 -2 1  cell 29 -1 2  air 42 2 -1  cell 55 2 -2  fork 75 0 0}
        {cell 10 -2 -1  kit 20 -2 1  drone 34 0 1  kit 47 2 -1  cell 60 2 0  kit 74 -1 -2  cell 89 1 -1}
        {drone 16 1 0  cell 27 -2 -1  drone 40 0 2  air 53 -2 -1  drone 68 -2 1  cell 78 2 0  drone 93 0 -1}
        {cell 12 1 2  drone 26 -1 0  air 40 -2 1  cell 54 0 -1  kite 72 2 1  cell 87 -2 -1}
        {air 14 -2 1  cell 27 1 1  valve 42 0 -1  air 57 2 0  cell 69 -1 -2  air 82 -1 1  cell 94 1 1  exit 113 0 0}
    }
}

proc ::odyssey::legs::leg {course} {
    variable LEGS
    # (asked for each picture: no lassign, which in VMD is a slow procedure; all "" for a
    # course there is not: the {} at the end is for that)
    foreach {title length quota wants act} [list {*}[lindex $LEGS $course] {}] break
    dict create course $course title $title length $length quota $quota wants $wants act $act
}

# The layout of a leg: turned by the seed, so that order and spacing stay. The fork always
# stays in the middle. (Each of the 360 has a clean line at each level: tools/clean.tcl.)
proc ::odyssey::legs::plan {course seed} {
    variable PLANS
    set a [expr {($seed % 360) * acos(-1) / 180.0}]
    set out {}
    foreach {kind s x y} [lindex $PLANS $course] {
        lappend out [list $kind $s [expr {$x * cos($a) - $y * sin($a)}] [expr {$x * sin($a) + $y * cos($a)}]]
    }
    return $out
}

# The legs flown, by the side taken at the fork.
proc ::odyssey::legs::route {side} { if {$side eq "rapids"} { return {0 1 2 4 5 6} }; return {0 1 2 3 5 6} }

package provide odyssey::legs 0.1.0
