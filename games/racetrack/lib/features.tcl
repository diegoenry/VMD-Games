# racetrack::features — what the protein puts on the road (pure Tcl).
#
# Flexibility f (0..1) for each residue, from the B-factor, pLDDT, or the
# motion of a trajectory; the flexible stretches (two or more residues at
# f ≥ 0.4) sway, and grip less (racetrack::circuit). The mutations the player
# types (K48R) change the chain that is raced: which residues are pickups.

package require Tcl 8.6-
package require foldpark::vec 0.1
package require foldpark::chain 0.1

namespace eval ::racetrack::features {
    variable SCALE 1.65
    variable FLEX_MIN 0.4      ;# f from which a residue is flexible
    variable SWAY 1.5          ;# m of sway at f = 1
    variable SWAY_PERIOD 2.0   ;# s
    variable SWAY_PHASE 0.5    ;# rad a residue
    variable FPS 8.0           ;# a trajectory's frames a second
    variable DISP_MAX 2.5      ;# m
    variable PREDICTED {alphafold colabfold esmfold boltz chai _unrelaxed_ _relaxed_ ranked_}
    # residue names standing for an amino acid (CHARMM, AMBER, modified)
    variable PARENT {HSD HIS HSE HIS HSP HIS HSC HIS HID HIS HIE HIS HIP HIS HIS1 HIS HIS2 HIS
        CYX CYS CYM CYS CYS2 CYS ASH ASP ASPP ASP GLH GLU GLUP GLU LYN LYS LSN LYS MSE MET}
    variable ONE {
        ALA A ARG R ASN N ASP D CYS C GLN Q GLU E GLY G HIS H ILE I
        LEU L LYS K MET M PHE F PRO P SER S THR T TRP W TYR Y VAL V
    }
    variable EASE 6.0          ;# m: the sway grows over, at a stretch's ends
}

# --- flexibility --------------------------------------------------------------------------------

# Which flexibility `auto` takes: a trajectory when there is more than one
# frame, else pLDDT when the file is named like a predicted model, else
# the B-factor.
proc ::racetrack::features::auto_source {frames filename} {
    variable PREDICTED
    if {$frames > 1} { return trajectory }
    set tail [string tolower [file tail $filename]]
    if {[string match af-* $tail]} { return plddt }
    foreach w $PREDICTED {
        if {[string first $w $tail] >= 0} { return plddt }
    }
    return bfactor
}

proc ::racetrack::features::Rank {values p} {
    set v [lsort -real $values]
    lindex $v [expr {max(0, int(ceil($p * [llength $v])) - 1)}]
}

# Each residue's flexibility before smoothing: B-factors and RMSF as
# (v − median) / (90th percentile − median), pLDDT as (80 − v) / 40, each
# clipped to 0..1.
proc ::racetrack::features::normalise {values source} {
    switch -- $source {
        bfactor - trajectory {
            if {[llength $values] == 0} { return {} }
            set med [Rank $values 0.5]; set top [Rank $values 0.9]
            if {$top <= $med} { return [lrepeat [llength $values] 0.0] }
            return [lmap v $values { expr {max(0.0, min(1.0, ($v - $med) / double($top - $med)))} }]
        }
        plddt { return [lmap v $values { expr {max(0.0, min(1.0, (80.0 - $v) / 40.0))} }] }
        none { return [lrepeat [llength $values] 0.0] }
        default {
            return -code error -errorcode {RACETRACK VALUE} \
                "flexibility from \"$source\": use bfactor, plddt, trajectory or none"
        }
    }
}

# Each residue's flexibility: normalised, then the mean over it and its
# neighbours.
proc ::racetrack::features::flex {values source} {
    set raw [normalise $values $source]
    set n [llength $raw]
    set out {}
    for {set r 0} {$r < $n} {incr r} {
        set q [lrange $raw [expr {max(0, $r - 1)}] [expr {min($n - 1, $r + 1)}]]
        lappend out [expr {[tcl::mathop::+ {*}$q] / double([llength $q])}]
    }
    if {$source eq "none"} { return $raw }
    return $out
}

# The flexible stretches: runs of two or more residues at f ≥ 0.4, {first last}.
proc ::racetrack::features::stretches {f} {
    variable FLEX_MIN
    set out {}
    set first -1
    set i 0
    foreach v [concat $f -1] {
        if {$v >= $FLEX_MIN} {
            if {$first < 0} { set first $i }
        } else {
            if {$first >= 0 && $i - $first >= 2} { lappend out [list $first [expr {$i - 1}]] }
            set first -1
        }
        incr i
    }
    return $out
}

# --- trajectories -------------------------------------------------------------------------------

# Each residue's RMSF (Å) over frames of α-carbon positions, already fitted.
proc ::racetrack::features::Means {frames} {
    set n [llength $frames]
    set mean [lrepeat [llength [lindex $frames 0]] {0.0 0.0 0.0}]
    foreach fr $frames {
        set i 0
        foreach p $fr { lset mean $i [::foldpark::vec::addscaled [lindex $mean $i] $p [expr {1.0 / $n}]]; incr i }
    }
    return $mean
}
proc ::racetrack::features::rmsf {frames} {
    set mean [Means $frames]
    set n [llength $frames]
    set out {}
    set i 0
    foreach m $mean {
        set sum 0.0
        foreach fr $frames { set sum [expr {$sum + [::foldpark::vec::dist2 [lindex $fr $i] $m]}] }
        lappend out [expr {sqrt($sum / $n)}]
        incr i
    }
    return $out
}

# Each frame's displacement of each residue along up from its mean, in m
# of the road (±2.5 at most).
proc ::racetrack::features::displacements {frames up} {
    variable SCALE
    variable DISP_MAX
    set mean [Means $frames]
    lmap fr $frames {
        lmap p $fr m $mean {
            expr {max(-$DISP_MAX, min($DISP_MAX, [::foldpark::vec::dot [::foldpark::vec::sub $p $m] $up] * $SCALE))}
        }
    }
}

# --- sway ---------------------------------------------------------------------------------------

# Where a circuit's road sways: {runs samples}. runs are stretches of metres
# {first last}, one after the other; samples a dict run → {metre residue place
# share}…, place the residue's index with the metre's place along it, share
# rising from 0 to 1 over EASE m at either end, so that the road stays whole.
# Loops, jumps and the start straight never sway.
proc ::racetrack::features::sway_runs {c stretches} {
    variable EASE
    set inside [dict create]
    foreach st $stretches {
        lassign $st a b
        for {set r $a} {$r <= $b} {incr r} { dict set inside $r 1 }
    }
    set runs {}
    set at [dict create]
    set B [concat [dict get $c B] [dict get $c n]]
    set j 0
    foreach s [dict get $c segs] {
        set m0 [lindex $B $j]; set m1 [lindex $B [incr j]]
        lassign $s t - - first last
        if {$t ni {H E L} || $last < $first || $first < 0} { continue }
        for {set i $m0} {$i < $m1} {incr i} {
            set r [lindex [dict get $c res] $i]
            if {[lindex [dict get $c level] $i] || ![dict exists $inside $r]} { continue }
            if {[llength $runs] && [lindex $runs end 1] == $i - 1} {
                lset runs end 1 $i
            } else {
                lappend runs [list $i $i]
            }
            dict set at $i [list $i $r [expr {$first + ($last - $first + 1) * ($i + 0.5 - $m0) / double($m1 - $m0) - 0.5}]]
        }
    }
    set samples [dict create]
    set k 0
    foreach run $runs {
        lassign $run a b
        for {set i $a} {$i <= $b} {incr i} {
            dict lappend samples $k [concat [dict get $at $i] [list [expr {min(1.0, min($i - $a, $b - $i) / $EASE)}]]]
        }
        incr k
    }
    dict create runs $runs samples $samples
}

# What the sway at time t (s) is of: a trajectory's frame then, else t itself.
# Two times with the same answer have the same sway.
proc ::racetrack::features::sway_phase {t disp} {
    variable FPS
    if {[llength $disp]} { return [expr {int(floor($t * $FPS)) % [llength $disp]}] }
    return $t
}

# The sway at time t (s): a dict metre → height offset (m), at samples (a
# run's of sway_runs), of road whose residues' flexibility is f. Without a
# trajectory, a travelling wave; with one (disp: each frame's displacements),
# the frames in turn.
proc ::racetrack::features::sway {f t disp samples} {
    variable SWAY
    variable SWAY_PERIOD
    variable SWAY_PHASE
    set PI [expr {acos(-1)}]
    set out [dict create]
    if {[llength $disp]} {
        set fr [lindex $disp [sway_phase $t $disp]]
        set last [expr {[llength $fr] - 1}]
        foreach q $samples {
            foreach {i r x w} $q break
            if {$w eq ""} { set w 1.0 }
            set x [expr {max(0.0, min(double($last), $x))}]
            set a [expr {int(floor($x))}]; set b [expr {min($last, $a + 1)}]
            dict set out $i [expr {$w * ([lindex $fr $a] + ($x - $a) * ([lindex $fr $b] - [lindex $fr $a]))}]
        }
        return $out
    }
    foreach q $samples {
        foreach {i r x w} $q break
        if {$w eq ""} { set w 1.0 }
        dict set out $i [expr {$w * $SWAY * [lindex $f $r] * sin(2 * $PI * $t / $SWAY_PERIOD - $SWAY_PHASE * $x)}]
    }
    return $out
}

# --- mutations ----------------------------------------------------------------------------------

proc ::racetrack::features::Refuse {msg} {
    return -code error -level 2 -errorcode {RACETRACK VALUE} $msg
}

# The amino acid a residue name stands for: MD force fields' protonation
# states (HSD, HIE, ASH, …) and modified residues (MSE) by their parent.
proc ::racetrack::features::Parent {name} {
    variable PARENT
    if {[dict exists $PARENT $name]} { return [dict get $PARENT $name] }
    return $name
}

# The mutations typed (K48R, separated by spaces or commas), in the chain's
# residues: a list of {label wt num mut index}.
proc ::racetrack::features::mutations {text residues} {
    variable ONE
    set three [dict create]
    dict for {k v} $ONE { dict set three $v $k }
    set out {}
    set seen [dict create]
    foreach tok [regexp -all -inline {[^\s,]+} $text] {
        set tok [string toupper $tok]
        if {![regexp {^([A-Z])(-?[0-9]+)([A-Z])$} $tok -> wt num mut]} {
            Refuse "$tok is not a mutation like K48R (the residue's letter, its number, the new letter)"
        }
        foreach x [list $wt $mut] {
            if {![dict exists $three $x]} { Refuse "$tok: $x is not an amino acid (one of ACDEFGHIKLMNPQRSTVWY)" }
        }
        scan $num %d num
        if {[dict exists $seen $num]} { Refuse "$tok: residue $num is given twice: one mutation a residue" }
        dict set seen $num 1
        set index -1
        set i 0
        foreach r $residues {
            if {[dict get $r num] == $num} { set index $i; break }
            incr i
        }
        if {$index < 0} { Refuse "$tok: residue $num is not in the chain raced" }
        set name [Parent [dict get [lindex $residues $index] name]]
        set have "?"
        if {[dict exists $ONE $name]} { set have [dict get $ONE $name] }
        if {$have ne $wt} { Refuse "$tok: residue $num is $name ($have), not $wt" }
        lappend out [dict create label $tok wt $wt num $num mut $mut index $index]
    }
    return $out
}

# The residues as the mutations make them.
proc ::racetrack::features::mutate {residues mutations} {
    variable ONE
    set three [dict create]
    dict for {k v} $ONE { dict set three $v $k }
    foreach m $mutations { lset residues [dict get $m index] [dict replace [lindex $residues [dict get $m index]] name [dict get $three [dict get $m mut]]] }
    return $residues
}

package provide racetrack::features 0.2.0
