# racetrack::source — the chain to race, read from a molecule in VMD.
#
# The copied FoldPark chain reader gives each piece's residues in order,
# with STRIDE's secondary structure (the user's own put back), ligands
# written in a chain left out. Here they become RaceTrack's residues
# {name num ins xyz ss b index}, with the molecule's file, its frames and
# the stage's placement.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require racetrack::fp::chain 0.1
package require racetrack::stage 0.1

namespace eval ::racetrack::source {
    variable MIN_RESIDUES 8
}

proc ::racetrack::source::Refuse {msg} {
    return -code error -level 2 -errorcode {RACETRACK VALUE} $msg
}

# Molecule m checked as a source: loaded, with coordinates, not RaceTrack's
# or FoldPark's own. call names the command in messages.
proc ::racetrack::source::check {m call} {
    if {$m ni [molinfo list]} { Refuse "$call: no molecule $m" }
    foreach host {RaceTrack FoldPark} {
        if {$m in [dict values [vmdkit vmd owned_all -host $host]]} {
            Refuse "$call: molecule $m is $host's own, not a structure to race"
        }
    }
    if {[molinfo $m get numframes] == 0} {
        Refuse "$call: [lindex [molinfo $m get name] 0]: no coordinates yet: load a coordinate file or trajectory into it first"
    }
    return $m
}

# The chain to race of molecule m: piece, a label as `racetrack pieces`
# gives it, or "" for the first protein piece. A dict {residues file frames
# placement label piece isNucleic mol}.
proc ::racetrack::source::residues_of {m piece {call "racetrack build"}} {
    variable MIN_RESIDUES
    check $m $call
    set s [::racetrack::fp::chain::structure_of $m]
    set chains [dict get $s chains]
    set name [lindex [molinfo $m get name] 0]
    if {$piece eq ""} {
        set c ""
        foreach x $chains { if {![dict get $x isNucleic]} { set c $x; break } }
        if {$c eq ""} { Refuse "$call: $name has no protein chain of $MIN_RESIDUES residues or more: RaceTrack races proteins only" }
    } else {
        set at [lsearch -exact [lmap x $chains {dict get $x label}] $piece]
        if {$at < 0} {
            Refuse "$call: -piece \"$piece\": not a piece of $name: one of [join [lmap x $chains {dict get $x label}] {, }]"
        }
        set c [lindex $chains $at]
        if {[dict get $c isNucleic]} { Refuse "$call: $piece is a nucleic acid: RaceTrack races proteins only" }
    }
    set residues [lmap r [dict get $c residues] {
        dict create name [dict get $r resName] num [dict get $r resSeq] ins [dict get $r iCode] \
            xyz [list [dict get $r x] [dict get $r y] [dict get $r z]] ss [dict get $r ss] \
            b [dict get $r bFactor] index [dict get $r index]
    }]
    if {[llength $residues] < $MIN_RESIDUES} {
        Refuse "$call: [dict get $c label] of $name has [llength $residues] residues: a stage needs $MIN_RESIDUES residues or more"
    }
    set file ""
    set files [molinfo $m get filename]
    if {[llength [lindex $files 0]]} { set file [file tail [lindex $files 0 0]] }
    dict create residues $residues file $file frames [molinfo $m get numframes] \
        placement [::racetrack::stage::placement [lmap r $residues {dict get $r xyz}]] \
        label "$m:[dict get $c label]" piece [dict get $c label] isNucleic 0 mol $m
}

# The residues' guide atoms at every frame of molecule m, each frame fitted
# to the first on those atoms: a list of frames, each a list of {x y z}.
proc ::racetrack::source::frames {m residues} {
    set text [vmdkit vmd index_text [lmap r $residues {dict get $r index}]]
    set n [molinfo $m get numframes]
    set out {}
    vmdkit vmd scope {
        set ref [vmdkit vmd sel $m $text -frame 0]
        for {set f 0} {$f < $n} {incr f} {
            set sel [vmdkit vmd sel $m $text -frame $f]
            set M [measure fit $sel $ref]
            lappend out [lmap p [$sel get {x y z}] { coordtrans $M $p }]
        }
    }
    return $out
}

package provide racetrack::source 0.1.0
