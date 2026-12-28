# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::contacts — which positions of a chain come close in 3D, as the
# website's contactMapMath.js finds them: guide atoms within 8 Å, or beads of a
# chromosome within twice their median spacing, at least 4
# positions apart along the chain, binned into at most 192 × 192 cells, with
# a grid search. Coordinates are a flat list x y z … in Å.

package require Tcl 8.6-
package require vmdkit

namespace eval ::foldpark::contacts {
    variable MIN_SEQUENCE_GAP 4
    variable MAX_BINS 192
    variable CUTOFF 8
}

# How near is a contact, in the coordinates' own unit (contactCutoff): 8 Å, or
# twice the median distance between a chromosome's neighbouring beads.
proc ::foldpark::contacts::cutoff {xyz isChromosome} {
    variable CUTOFF
    if {!$isChromosome} { return $CUTOFF }
    set d {}
    foreach {x y z} $xyz {
        if {[info exists px]} { lappend d [expr {sqrt(($x - $px) ** 2 + ($y - $py) ** 2 + ($z - $pz) ** 2)}] }
        set px $x; set py $y; set pz $z
    }
    set d [lsort -real $d]
    set mid [expr {[llength $d] / 2}]
    if {[llength $d] % 2} { set median [lindex $d $mid] } else { set median [expr {([lindex $d [expr {$mid - 1}]] + [lindex $d $mid]) / 2}] }
    if {!($median > 0)} {
        return -code error -errorcode {FOLDPARK VALUE} "contacts: half the neighbouring beads or more are at one place: no distance to call a contact"
    }
    expr {2 * $median}
}

# The guide atoms' coordinates of residues (dicts with x y z), flat.
proc ::foldpark::contacts::coords {residues} {
    set xyz {}
    foreach r $residues { lappend xyz [dict get $r x] [dict get $r y] [dict get $r z] }
    return $xyz
}

# The positions within cutoff of position index, 4 or more apart along the
# chain (contactPartners).
proc ::foldpark::contacts::partners {xyz index {cutoff 8}} {
    variable MIN_SEQUENCE_GAP
    set n [expr {[llength $xyz] / 3}]
    set out {}
    if {$index < 0 || $index >= $n} { return $out }
    set limit [expr {$cutoff * $cutoff}]
    foreach {x y z} [lrange $xyz [expr {3 * $index}] [expr {3 * $index + 2}]] break
    set j 0
    foreach {a b c} $xyz {
        if {abs($index - $j) >= $MIN_SEQUENCE_GAP} {
            set dx [expr {$x - $a}]; set dy [expr {$y - $b}]; set dz [expr {$z - $c}]
            if {$dx * $dx + $dy * $dy + $dz * $dz <= $limit} { lappend out $j }
        }
        incr j
    }
    return $out
}

# The contact map (buildContactMap): {bins B cutoff C pairs P occupied
# {B·B of 0 and 1, row by row}}. -cutoff: how near is a contact (cutoff);
# -progress: a kit progress command.
proc ::foldpark::contacts::map {xyz args} {
    variable MIN_SEQUENCE_GAP
    variable MAX_BINS
    variable CUTOFF
    set o [vmdkit opts FOLDPARK "foldpark::contacts::map" [list -cutoff $CUTOFF -progress ""] $args]
    set progress [dict get $o -progress]
    set n [expr {[llength $xyz] / 3}]
    set cutoff [dict get $o -cutoff]
    set limit [expr {$cutoff * $cutoff}]
    set bins [expr {min($n, $MAX_BINS)}]
    set occupied [lrepeat [expr {$bins * $bins}] 0]
    set grid [dict create]
    set pairs 0
    set px {}; set py {}; set pz {}
    foreach {x y z} $xyz { lappend px $x; lappend py $y; lappend pz $z }
    for {set i 0} {$i < $n} {incr i} {
        set x [lindex $px $i]; set y [lindex $py $i]; set z [lindex $pz $i]
        set gx [expr {entier(floor($x / $cutoff))}]
        set gy [expr {entier(floor($y / $cutoff))}]
        set gz [expr {entier(floor($z / $cutoff))}]
        set row [expr {entier(floor(($i + 0.5) * $bins / $n))}]
        for {set a -1} {$a <= 1} {incr a} {
            for {set b -1} {$b <= 1} {incr b} {
                for {set c -1} {$c <= 1} {incr c} {
                    set key [expr {$gx + $a}],[expr {$gy + $b}],[expr {$gz + $c}]
                    if {![dict exists $grid $key]} continue
                    foreach j [dict get $grid $key] {
                        if {$i - $j < $MIN_SEQUENCE_GAP} continue
                        set dx [expr {$x - [lindex $px $j]}]
                        set dy [expr {$y - [lindex $py $j]}]
                        set dz [expr {$z - [lindex $pz $j]}]
                        if {$dx * $dx + $dy * $dy + $dz * $dz > $limit} continue
                        set col [expr {entier(floor(($j + 0.5) * $bins / $n))}]
                        lset occupied [expr {$row * $bins + $col}] 1
                        lset occupied [expr {$col * $bins + $row}] 1
                        incr pairs
                    }
                }
            }
        }
        dict lappend grid $gx,$gy,$gz $i
        if {$i % 500 == 0} { vmdkit tick $progress $i $n }
    }
    if {$n > 0} { vmdkit tick $progress $n $n }
    dict create bins $bins cutoff $cutoff pairs $pairs occupied $occupied
}

package provide foldpark::contacts 0.1.0
