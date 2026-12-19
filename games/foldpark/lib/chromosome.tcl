# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::chromosome — 3D chromosome models: the Nucleome Data Bank's text
# format (.ndb) read by the website's rules (Foldpark/src/chromosome.js), and
# the runs of consecutive beads it rides.
#
# A BEAD is {resSeq type x y z startBp endBp}, with index when it is an atom
# of VMD's, the base pairs "" when not known; {} is a break of the chain. The
# structure is as foldpark::chain makes it (isChromosome 1), its coordinates
# as given, with scale: what brings the median spacing of the beads to 3.8,
# the website's, when the track is built.

package require Tcl 8.6-
package require foldpark::tour 0.1

namespace eval ::foldpark::chromosome {
    variable MIN_BEADS 4
    variable SPACING 3.8
    # NUMERIC_COMPARTMENTS: CNDB's numbers for them
    variable NUMERIC {A1 A2 B1 B2 B3 B4 NA}
}

# A bead's compartment, as its type says it.
proc ::foldpark::chromosome::compartment {type} {
    variable NUMERIC
    set label [string trim [string map [list \0 ""] $type]]
    if {[regexp {^[0-6]$} $label]} { return [lindex $NUMERIC $label] }
    if {$label eq ""} { return NA }
    return $label
}

# A finite number, or "".
proc ::foldpark::chromosome::Number {text} {
    set text [string trim $text]
    if {![string is double -strict $text] || [regexp -nocase {nan|inf} $text]} { return "" }
    expr {double($text)}
}

# A whole number of 0 or more, or "" (base pairs may be written 5e4 or 1.0).
proc ::foldpark::chromosome::Whole {text} {
    set x [Number $text]
    if {$x eq "" || $x < 0 || $x > 9007199254740991 || $x != floor($x)} { return "" }
    expr {entier($x)}
}

# A bead, {} when its place is not three finite numbers (makeBead).
proc ::foldpark::chromosome::Bead {seq type x y z start end} {
    foreach v {x y z} {
        set $v [Number [set $v]]
        if {[set $v] eq ""} { return {} }
    }
    set start [Whole $start]
    set end [Whole $end]
    if {$start eq "" || $end eq "" || $end < $start} { set start ""; set end "" }
    dict create resSeq $seq type $type x $x y $y z $z startBp $start endBp $end
}

# The first model of an NDB file's text (parseNDBText): {title T polymers
# {name {BEAD …} …}}. file names it in an error.
proc ::foldpark::chromosome::parse {text {file chromosome.ndb}} {
    set polymers [dict create]
    set titles {}
    set last ""
    set at 0
    foreach line [split $text \n] {
        incr at
        set line [string trimright $line \r]
        switch -- [string trim [string range $line 0 5]] {
            ENDMDL - MODEL { if {[dict size $polymers]} break }
            TITLE { lappend titles [string trim [string range $line 10 end]] }
            TER { if {$last ne ""} { dict lappend polymers $last {} } }
            CHROM {
                # OpenMiChroM writes fixed columns, the chain split ("A   1")
                if {[string index $line 24] eq "A" && [regexp {^\s*\d+$} [string range $line 25 28]] &&
                        [string index $line 29] eq " "} {
                    set type [string range $line 16 17]
                    set id A[string trim [string range $line 25 28]]
                    set rest [lmap {a b} {30 37 38 45 46 53 54 61 62 71 72 81} { string trim [string range $line $a $b] }]
                } else {
                    set f [regexp -all -inline {\S+} $line]
                    set type [lindex $f 2]
                    set id [lindex $f 3]
                    set rest [lrange $f 4 9]
                }
                lassign $rest seq x y z start end
                if {$id eq "" || $z eq "" || ![regexp {^[+-]?\d{1,15}$} $seq]} {
                    return -code error -errorcode {FOLDPARK VALUE} \
                        "$file: line $at: not a CHROM record as the NDB format writes it: $line"
                }
                # (scan: 010 is ten, not Tcl 8's octal)
                scan $seq %lld seq
                dict lappend polymers $id [Bead $seq $type $x $y $z $start $end]
                set last $id
            }
        }
    }
    if {![dict size $polymers]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "$file: no CHROM records: not a chromosome model in the Nucleome Data Bank's text format (.ndb)"
    }
    dict create title [join $titles " "] polymers $polymers
}

# The runs of 4 or more consecutive beads: {id beads} each, the id the
# chain's, with its first and last bead when the chain is in pieces.
proc ::foldpark::chromosome::Runs {polymers} {
    variable MIN_BEADS
    set out {}
    set ids [dict create]
    foreach {name beads} $polymers {
        if {[llength $beads] && [lindex $beads end] eq ""} { set beads [lrange $beads 0 end-1] }
        set runs {}
        set run {}
        set prev ""
        foreach b $beads {
            if {$b eq "" || ([llength $run] && [dict get $b resSeq] != $prev + 1)} {
                lappend runs $run
                set run {}
            }
            if {$b ne ""} { lappend run $b; set prev [dict get $b resSeq] }
        }
        lappend runs $run
        foreach run $runs {
            if {[llength $run] < $MIN_BEADS} continue
            set label $name
            if {[llength $run] != [llength $beads]} {
                append label " ([dict get [lindex $run 0] resSeq]–[dict get [lindex $run end] resSeq])"
            }
            set id $label
            for {set k 2} {[dict exists $ids $id]} {incr k} { set id "$label #$k" }
            if {![llength [Spacings $run]]} continue
            dict set ids $id 1
            lappend out [list $id $run]
        }
    }
    return $out
}

# The distances above 0 between neighbours of a run.
proc ::foldpark::chromosome::Spacings {run} {
    set out {}
    set prev ""
    foreach b $run {
        set p [list [dict get $b x] [dict get $b y] [dict get $b z]]
        if {$prev ne ""} {
            lassign $prev ax ay az
            lassign $p bx by bz
            set d [expr {sqrt(($ax - $bx) ** 2 + ($ay - $by) ** 2 + ($az - $bz) ** 2)}]
            if {$d > 0} { lappend out $d }
        }
        set prev $p
    }
    return $out
}

proc ::foldpark::chromosome::Median {values} {
    set v [lsort -real $values]
    set mid [expr {[llength $v] / 2}]
    if {[llength $v] % 2} { return [lindex $v $mid] }
    expr {([lindex $v [expr {$mid - 1}]] + [lindex $v $mid]) / 2}
}

# The structure of polymers {name {BEAD …} …}: {center scale chains}, as the
# track builder takes it (finishStructure, the coordinates left as they are).
proc ::foldpark::chromosome::structure {polymers} {
    variable SPACING
    set runs [Runs $polymers]
    if {![llength $runs]} {
        return -code error -errorcode {FOLDPARK VALUE} \
            "no four consecutive beads at places of their own: there is no track to ride"
    }
    set sx 0.0; set sy 0.0; set sz 0.0; set n 0
    set distances {}
    set chains {}
    foreach pair $runs {
        lassign $pair id run
        lappend distances {*}[Spacings $run]
        set residues {}
        foreach b $run {
            set sx [expr {$sx + [dict get $b x]}]
            set sy [expr {$sy + [dict get $b y]}]
            set sz [expr {$sz + [dict get $b z]}]
            incr n
            set index -1
            if {[dict exists $b index]} { set index [dict get $b index] }
            lappend residues [dict create resName [compartment [dict get $b type]] resSeq [dict get $b resSeq] iCode "" \
                x [dict get $b x] y [dict get $b y] z [dict get $b z] ss CHROMATIN bFactor 0.0 index $index \
                startBp [dict get $b startBp] endBp [dict get $b endBp]]
        }
        lappend chains [dict create id $id key [list chromosome $id] label $id isNucleic 0 isChromosome 1 residues $residues]
    }
    dict create center [list [expr {$sx / $n}] [expr {$sy / $n}] [expr {$sz / $n}]] \
        scale [expr {$SPACING / [Median $distances]}] chains $chains
}

# Where a bead is on its chromosome, for people (genomicInterval).
proc ::foldpark::chromosome::interval {bead} {
    if {[dict get $bead startBp] eq "" || [dict get $bead endBp] eq ""} { return "Bead [dict get $bead resSeq]" }
    return "[::foldpark::tour::thousands [dict get $bead startBp]]–[::foldpark::tour::thousands [dict get $bead endBp]] bp"
}

package provide foldpark::chromosome 0.1.0
