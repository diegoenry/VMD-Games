# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::colors — the track's colour modes, as the website's Colour menu
# (coasterScene.js, _computeSampleColors): secondary structure, rainbow
# from N to C, Kyte–Doolittle hydrophobicity, B-factor (or pLDDT). The
# value modes give a number in [0, 1] a sample, shown with VMD's colour
# scale (ids 33–1056), which is read, never changed; the lift is silver.

package require Tcl 8.6-
package require foldpark::chain 0.1

namespace eval ::foldpark::colors {
    variable SS {HELIX magenta SHEET yellow LOOP cyan DNA purple LIFT silver}
}

proc ::foldpark::colors::modes {} { return {ss rainbow hydro bfactor} }

# One entry a sample of the track: the secondary structure's name in mode
# ss, else a value in [0, 1]; LIFT on the return lift.
proc ::foldpark::colors::values {track mode} {
    if {$mode ni [modes]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "colour \"$mode\": must be one of [join [modes] {, }]"
    }
    set residues [dict get $track residues]
    set nRes [dict get $track nRes]
    set bMin Inf
    set bMax -Inf
    foreach r $residues {
        set b [dict get $r bFactor]
        if {$b < $bMin} { set bMin $b }
        if {$b > $bMax} { set bMax $b }
    }
    set bSpan [expr {max(1e-3, $bMax - $bMin)}]
    set hydro [lmap r $residues { ::foldpark::chain::hydro [dict get $r resName] }]
    set out {}
    foreach m [dict get $track sampleMeta] {
        if {[dict get $m isLift]} { lappend out LIFT; continue }
        switch -- $mode {
            ss { lappend out [dict get $m ss] }
            rainbow { lappend out [expr {[dict get $m resFloat] / max(1, $nRes - 1)}] }
            hydro { lappend out [lindex $hydro [dict get $m resIdx]] }
            bfactor {
                lappend out [expr {([dict get [lindex $residues [dict get $m resIdx]] bFactor] - $bMin) / $bSpan}]
            }
        }
    }
    return $out
}

# The VMD colour of a value: a named colour for a secondary structure and
# the lift, else the colour scale's id.
proc ::foldpark::colors::vmd {value mode} {
    variable SS
    if {$mode eq "ss" || $value eq "LIFT"} {
        if {[dict exists $SS $value]} { return [dict get $SS $value] }
        return cyan
    }
    expr {33 + int(min(1.0, max(0.0, $value)) * 1023)}
}

package provide foldpark::colors 0.1.0
