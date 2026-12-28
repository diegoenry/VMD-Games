# druginvaders::stages - the nine stages of a run: who comes, in which rows, by which way
# (pure Tcl). A place is {x y} in the field of 1280 x 720, y down.

package require Tcl 8.6-
package require druginvaders::targets 0.1

namespace eval ::druginvaders::stages {
    # gap: seconds between two attacks, at the start of the wave
    variable STAGES {
        {what wave kinds {abl hivpr a2a}        rows 2 cols 5 gap 1.25}
        {what wave kinds {abl hivpr a2a er}     rows 2 cols 7 gap 1.05}
        {what boss kinds {hivpr a2a er} boss abl gap 2.2}
        {what wave kinds {na dhfr hivpr er}     rows 2 cols 8 gap 0.95}
        {what wave kinds {pde5 na dhfr a2a}     rows 3 cols 6 gap 0.90}
        {what boss kinds {pde5 dhfr a2a} boss na gap 2.0}
        {what wave kinds {egfr ache pde5 dhfr}  rows 3 cols 7 gap 0.80}
        {what wave kinds {egfr ache hivpr er}   rows 3 cols 8 gap 0.68}
        {what boss kinds {ache hivpr er} boss egfr gap 1.8}
    }
    # the ways in: three points of a curve whose last is the thing's own place
    variable WAYS {
        {{-80 160} {420 560} {980 480}}
        {{1360 160} {860 560} {300 480}}
        {{360 -90} {80 420} {520 420}}
        {{920 -90} {1200 420} {760 420}}
        {{-80 520} {500 620} {200 120}}
        {{1360 520} {780 620} {1080 120}}
    }
    # where a boss's helpers stay
    variable SIDES {{150 250} {1130 250} {270 340} {1010 340}}
}

proc ::druginvaders::stages::count {} { variable STAGES; llength $STAGES }
proc ::druginvaders::stages::numbered {i} { variable STAGES; lindex $STAGES $i }
proc ::druginvaders::stages::boss? {i} { expr {[dict get [numbered $i] what] eq "boss"} }

# The kinds not met before stage i.
proc ::druginvaders::stages::fresh {i} {
    variable STAGES
    set met {}
    for {set j 0} {$j < $i} {incr j} { lappend met {*}[dict get [numbered $j] kinds] }
    lmap k [dict get [numbered $i] kinds] { if {$k in $met} continue; set k }
}

# The first drugs known at stage i, in the order they came.
proc ::druginvaders::stages::known {i} {
    set out {}
    for {set j 0} {$j <= $i} {incr j} {
        foreach k [fresh $j] { lappend out [::druginvaders::targets::of $k drug] }
    }
    return $out
}

# The place of slot n in a formation of rows and cols, swayed by dx.
proc ::druginvaders::stages::spot {n rows cols dx} {
    list [expr {640.0 + ($n % $cols - ($cols - 1) / 2.0) * 112 + $dx}] [expr {100.0 + ($n / $cols) * 82}]
}

# A point of the curve through way w that ends at {x y}; u from 0 to 1.
proc ::druginvaders::stages::curve {w u x y} {
    variable WAYS
    foreach {a b c} [lindex $WAYS $w] break
    set v [expr {1.0 - $u}]
    set out {}
    foreach p $a q $b r $c s [list $x $y] {
        lappend out [expr {$v*$v*$v*$p + 3*$v*$v*$u*$q + 3*$v*$u*$u*$r + $u*$u*$u*$s}]
    }
    return $out
}
proc ::druginvaders::stages::ways {} { variable WAYS; llength $WAYS }

package provide druginvaders::stages 0.1.0
