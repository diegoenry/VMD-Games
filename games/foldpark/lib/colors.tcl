# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::colors — the track's colour modes, as the website's Colour menu
# (coasterScene.js, _computeSampleColors): secondary structure, rainbow
# from N to C, Kyte–Doolittle hydrophobicity, B-factor (or pLDDT). The
# value modes give a number in [0, 1] a sample, shown with VMD's colour
# scale (ids 33–1056), which is read, never changed; the lift is silver. A
# chromosome has its compartments (chromatinStyle.js) and the rainbow: the
# compartments in VMD's named colours nearest the website's.

package require Tcl 8.6-
package require foldpark::chain 0.1

namespace eval ::foldpark::colors {
    variable SS {HELIX magenta SHEET yellow LOOP cyan DNA purple LIFT silver}
    variable COMPARTMENT {A1 red A2 orange B1 cyan B2 blue B3 violet B4 mauve A red B blue}
    variable HEX {A1 #f43f5e A2 #f59e0b B1 #22d3ee B2 #3b82f6 B3 #8b5cf6 B4 #c084fc A #fb7185 B #60a5fa}
}

# The colour modes: a track's, or with none every one there is.
proc ::foldpark::colors::modes {{track ""}} {
    if {$track eq ""} { return {ss rainbow hydro bfactor compartment} }
    if {[dict get $track chain isChromosome]} { return {compartment rainbow} }
    return {ss rainbow hydro bfactor}
}

# The mode a track is drawn in when none is asked for.
proc ::foldpark::colors::default {track} { lindex [modes $track] 0 }

# One entry a sample of the track: the secondary structure's name in mode
# ss, the compartment's in mode compartment, else a value in [0, 1]; LIFT on
# the return lift.
proc ::foldpark::colors::values {track mode} {
    if {$mode ni [modes $track]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "colour \"$mode\": must be one of [join [modes $track] {, }]"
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
            compartment { lappend out [dict get [lindex $residues [dict get $m resIdx]] resName] }
            rainbow { lappend out [expr {[dict get $m resFloat] / max(1, $nRes - 1)}] }
            hydro { lappend out [lindex $hydro [dict get $m resIdx]] }
            bfactor {
                lappend out [expr {([dict get [lindex $residues [dict get $m resIdx]] bFactor] - $bMin) / $bSpan}]
            }
        }
    }
    return $out
}

# The VMD colour of a value: a named colour for a secondary structure, a
# compartment (gray when not known) and the lift, else the colour scale's id.
proc ::foldpark::colors::vmd {value mode} {
    variable SS
    if {$mode eq "ss" || $value eq "LIFT"} {
        if {[dict exists $SS $value]} { return [dict get $SS $value] }
        return cyan
    }
    if {$mode eq "compartment"} {
        variable COMPARTMENT
        set code [string toupper [string trim $value]]
        if {[dict exists $COMPARTMENT $code]} { return [dict get $COMPARTMENT $code] }
        if {[regexp {^[AB]\d+$} $code]} { return [dict get $COMPARTMENT [string index $code 0]] }
        return gray
    }
    expr {33 + int(min(1.0, max(0.0, $value)) * 1023)}
}

# The website's own colour of a compartment, #rrggbb (compartmentColor).
proc ::foldpark::colors::hex {type} {
    variable HEX
    set code [string toupper [string trim $type]]
    if {[dict exists $HEX $code]} { return [dict get $HEX $code] }
    if {[regexp {^[AB]\d+$} $code]} { return [dict get $HEX [string index $code 0]] }
    return #94a3b8
}

package provide foldpark::colors 0.1.0
