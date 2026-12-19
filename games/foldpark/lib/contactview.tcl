# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::contactview — the contact map's window, as the website's
# contactMap.js: the chain's geometric contacts (lib/contacts.tcl) as one
# photo of B × B bins, the current position as a gold circle on the
# diagonal and its partners as pink squares, a line saying how many
# contacts it has. The map is computed as a job of FoldPark's (the window
# says "Computing contacts…" meanwhile); a click on a row seeks to that
# row's residue. Shown while the FoldPark window's Contact map is ticked.
# Never `update` (VMDKit's trap T-TK4).

package require Tcl 8.6-
package require Tk
package require vmdkit
foreach ::foldpark::_p {theme window job} {
    package require vmdkit::$::foldpark::_p 1.0
}
unset ::foldpark::_p
package require foldpark::contacts 0.1
package require foldpark::chromosome 0.1
package require foldpark::tour 0.1
package require foldpark::player 0.1

namespace eval ::foldpark::contactview {
    variable w .foldpark_contacts
    # canvas photo xyz model index job gen token, and the labels' values v,*
    variable S
    array set S {}
    variable SIZE 384
    # the website's marks (contactMap.js)
    variable PARTNER #fb71aa
    variable HERE #ffda72
    variable HERE_RIM #2f2717
}

# The window shown (made the first time). Returns its path.
proc ::foldpark::contactview::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

# The window gone (its job stopped). 1 when it was there.
proc ::foldpark::contactview::hide {} {
    variable w
    if {![winfo exists $w]} { return 0 }
    destroy $w
    return 1
}

proc ::foldpark::contactview::Make {} {
    variable w
    variable S
    variable SIZE
    array unset S
    vmdkit theme init Fp
    vmdkit window make $w -title "FoldPark · Contact map" -prefix Fp -layout {main} \
        -minmain [list [expr {$SIZE + 24}] [expr {$SIZE + 110}]] -ondestroy ::foldpark::contactview::Destroyed
    set f [vmdkit window part $w main]
    set colors [vmdkit theme colors Fp]
    foreach k {head rule line scale} { set S(v,$k) "" }
    ttk::label $f.head -textvariable ::foldpark::contactview::S(v,head) -font FpUIBold
    ttk::label $f.rule -textvariable ::foldpark::contactview::S(v,rule)
    set S(canvas) [canvas $f.map -width $SIZE -height $SIZE -highlightthickness 1 \
        -highlightbackground [dict get $colors border] -background [dict get $colors surface]]
    set S(photo) [image create photo -width $SIZE -height $SIZE]
    $S(canvas) create image 0 0 -anchor nw -image $S(photo) -tags map
    ttk::label $f.line -textvariable ::foldpark::contactview::S(v,line) -font FpUIBold
    ttk::label $f.scale -textvariable ::foldpark::contactview::S(v,scale)
    grid $f.head -sticky w -padx 8 -pady {8 0}
    grid $f.rule -sticky w -padx 8
    grid $f.map -padx 8 -pady 4
    grid $f.line -sticky w -padx 8
    grid $f.scale -sticky w -padx 8 -pady {0 8}
    bind $S(canvas) <ButtonPress-1> {::foldpark::contactview::Click %y}
    set S(index) -2
    set S(gen) 0
    set S(job) ""
    set S(model) ""
    set S(token) [::foldpark::player::on ::foldpark::contactview::Heard]
    vmdkit window fit $w
    Refresh
}

# Gone: the job stopped, the listener off, the photo freed, the FoldPark
# window's check unticked.
proc ::foldpark::contactview::Destroyed {top} {
    variable S
    if {[info exists S(token)]} { catch {::foldpark::player::off $S(token)} }
    if {[info exists S(job)] && $S(job) ne ""} { catch {vmdkit job cancel $S(job)} }
    if {[info exists S(photo)]} { catch {image delete $S(photo)} }
    array unset S
    if {[info exists ::foldpark::gui::S(v,contactmap)]} { set ::foldpark::gui::S(v,contactmap) 0 }
}

# The map of the track loaded, computed again (a new track, or none).
proc ::foldpark::contactview::Refresh {} {
    variable S
    if {$S(job) ne ""} { catch {vmdkit job cancel $S(job)} }
    set S(job) ""
    set S(model) ""
    # (-2: no position marked yet; -1: the scenic return)
    set S(index) -2
    incr S(gen)
    $S(photo) blank
    $S(canvas) delete marks
    set S(v,scale) ""
    set track [::foldpark::player::track]
    if {$track eq ""} {
        set S(v,head) "Geometric contacts"
        set S(v,rule) ""
        set S(v,line) "Waiting for a structure…"
        return
    }
    set chain [dict get $track chain]
    set guide Cα
    if {[dict get $chain isNucleic]} { set guide C4′ }
    set S(v,head) "Geometric contacts"
    set beads [dict get $chain isChromosome]
    set S(v,rule) "$guide ≤ 8 Å · each filled cell holds a contact between guide atoms"
    set S(v,line) "Computing contacts…"
    set S(xyz) [::foldpark::contacts::coords [dict get $track residues]]
    if {[catch {::foldpark::contacts::cutoff $S(xyz) $beads} S(cutoff)]} {
        set S(v,line) $S(cutoff)
        return
    }
    if {$beads} {
        set S(v,head) "Model contacts"
        set S(v,rule) "Beads ≤ 2× the median bead step · each filled cell holds a contact"
    }
    set S(job) [vmdkit job start [list ::foldpark::contacts::map $S(xyz) -cutoff $S(cutoff) -progress {vmdkit job tick}] \
        -host FoldPark -label "FoldPark contacts" -done [list ::foldpark::contactview::Computed $S(gen)]]
}

proc ::foldpark::contactview::Computed {gen status} {
    variable S
    variable w
    if {![winfo exists $w] || $gen != $S(gen)} return
    set S(job) ""
    switch -- [dict get $status state] {
        done {
            set S(model) [dict get $status result]
            Paint
            Position [::foldpark::player::status]
        }
        stopped { set S(v,line) "Contacts not computed." }
        default { set S(v,line) "Could not compute this map. Reopen it to retry." }
    }
}

# The map as one photo: each bin a square, filled bins in the look's ink.
proc ::foldpark::contactview::Paint {} {
    variable S
    variable SIZE
    set colors [vmdkit theme colors Fp]
    set ink [dict get $colors ink]
    set bg [dict get $colors surface]
    set B [dict get $S(model) bins]
    set occupied [dict get $S(model) occupied]
    set cols {}
    for {set x 0} {$x < $SIZE} {incr x} { lappend cols [expr {$x * $B / $SIZE}] }
    set rows {}
    set last -1
    set row {}
    for {set y 0} {$y < $SIZE} {incr y} {
        set i [expr {$y * $B / $SIZE}]
        if {$i != $last} {
            set base [expr {$i * $B}]
            set row [lmap j $cols {
                if {[lindex $occupied [expr {$base + $j}]]} { set ink } else { set bg }
            }]
            set last $i
        }
        lappend rows $row
    }
    $S(photo) put $rows -to 0 0
    set track [::foldpark::player::track]
    set n [dict get $track nRes]
    set lo [expr {$n / $B}]
    set hi [expr {($n + $B - 1) / $B}]
    set grouping $hi
    if {$lo != $hi} { set grouping "$lo–$hi" }
    set chain [dict get $track chain]
    set unit residue
    if {[dict get $chain isNucleic]} { set unit nucleotide }
    if {[dict get $chain isChromosome]} { set unit bead }
    if {$hi != 1} { append unit s }
    set label [dict get $chain label]
    set label [string toupper [string index $label 0]][string range $label 1 end]
    set S(v,scale) "$label · $grouping $unit/bin · [dict get $S(model) pairs] contacts"
}

# What the ride says: the cart moved, a track loaded or forgotten.
proc ::foldpark::contactview::Heard {event status} {
    variable w
    if {![winfo exists $w]} return
    switch -- $event {
        tick - seek { Position $status }
        load - stop { Refresh }
    }
}

# The current position: its residue's index, or -1 on the scenic return.
proc ::foldpark::contactview::Position {status} {
    variable S
    set track [::foldpark::player::track]
    if {$track eq "" || $S(model) eq ""} return
    set meta [dict get [::foldpark::track::sample $track [dict get $status u]] meta]
    set index [dict get $meta resIdx]
    if {[dict get $meta isLift]} { set index -1 }
    if {$index == $S(index)} return
    set S(index) $index
    Marks
}

# The gold circle and the pink squares, and the line under the map.
proc ::foldpark::contactview::Marks {} {
    variable S
    variable SIZE
    variable PARTNER
    variable HERE
    variable HERE_RIM
    set c $S(canvas)
    $c delete marks
    set index $S(index)
    if {$index < 0} {
        set S(v,line) "Scenic return · outside the structure"
        return
    }
    set track [::foldpark::player::track]
    set n [dict get $track nRes]
    set partners [::foldpark::contacts::partners $S(xyz) $index $S(cutoff)]
    set unit [expr {double($SIZE) / $n}]
    set here [expr {($index + 0.5) * $unit}]
    set dot [expr {max(6.0, min(10.0, $unit)) / 2}]
    foreach other $partners {
        set there [expr {($other + 0.5) * $unit}]
        foreach {x y} [list $here $there $there $here] {
            $c create rectangle [expr {$x - $dot}] [expr {$y - $dot}] [expr {$x + $dot}] [expr {$y + $dot}] \
                -fill $PARTNER -width 0 -tags {marks partner}
        }
    }
    $c create oval [expr {$here - 6.5}] [expr {$here - 6.5}] [expr {$here + 6.5}] [expr {$here + 6.5}] \
        -fill $HERE -outline $HERE_RIM -width 2 -tags {marks here}
    set r [lindex [dict get $track residues] $index]
    set count [llength $partners]
    set noun contacts
    if {$count == 1} { set noun contact }
    if {[dict get $track chain isChromosome]} {
        set name [::foldpark::chromosome::interval $r]
    } else {
        set name "[dict get $r resName] [dict get $r resSeq][dict get $r iCode]"
    }
    set S(v,line) "$name · $count $noun"
}

# A click on a row: the cart at that row's residue.
proc ::foldpark::contactview::Click {y} {
    variable S
    variable SIZE
    set track [::foldpark::player::track]
    if {$track eq ""} return
    set n [dict get $track nRes]
    set k [expr {int(floor($y * $n / double($SIZE)))}]
    set k [expr {min($n - 1, max(0, $k))}]
    set sites [::foldpark::tour::sites $track]
    if {![dict exists $sites $k]} {
        # (the residue no sample is nearest to: the nearest one that has one)
        set best ""
        foreach i [dict keys $sites] {
            if {$best eq "" || abs($i - $k) < abs($best - $k)} { set best $i }
        }
        if {$best eq ""} return
        set k $best
    }
    if {[catch {::foldpark::cmd_seek [dict get $sites $k u]} err]} { set S(v,line) $err }
}

package provide foldpark::contactview 0.1.0
