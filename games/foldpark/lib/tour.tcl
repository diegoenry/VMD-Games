# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# foldpark::tour — the guided stops of a ride, as the website's tourStops.js
# chooses them: the first position, a
# helix, a β-strand or a loop, two positions far apart along the chain that
# meet in 3D, and the whole fold; on a chromosome the first bead, a change of
# compartment and the track itself in place of the local shapes; texts word
# for word.
#
# A stop is {u label kind title text partnerU partnerLabel}, the partner
# fields "" but for the contact stop.

package require Tcl 8.6-
package require foldpark::contacts 0.1

namespace eval ::foldpark::tour {
    variable CONTACT_LIMIT 65536
}

# A residue's name for people: Ala 23, a nucleotide as written (DA 5), a
# bead's stretch of the chromosome (17.20–17.25 Mb) or its number (Bead 12).
proc ::foldpark::tour::residue_label {chain residue} {
    if {[dict get $chain isChromosome]} {
        set a [dict get $residue startBp]
        set b [dict get $residue endBp]
        if {$a eq "" || $b eq "" || $b - $a < 1000} { return "Bead [dict get $residue resSeq]" }
        set digits [expr {$b - $a >= 10000 ? 2 : 3}]
        return "[tofixed [expr {$a / 1e6}] $digits]–[tofixed [expr {$b / 1e6}] $digits] Mb"
    }
    set name [dict get $residue resName]
    if {![dict get $chain isNucleic]} {
        set name [string index $name 0][string tolower [string range $name 1 end]]
    }
    return "$name [dict get $residue resSeq][dict get $residue iCode]"
}

# An integer with thousands separators, as toLocaleString('en-US').
proc ::foldpark::tour::thousands {n} {
    set sign ""
    if {$n < 0} { set sign -; set n [expr {-$n}] }
    set s ""
    set digits [format %lld $n]
    while {[string length $digits] > 3} {
        set s ,[string range $digits end-2 end]$s
        set digits [string range $digits 0 end-3]
    }
    return $sign$digits$s
}

# x with f decimals as JavaScript's toFixed writes it: an exact tie is
# rounded away from zero (C's printf rounds it to even).
proc ::foldpark::tour::tofixed {x f} {
    set sign ""
    if {$x < 0} { set sign -; set x [expr {-$x}] }
    set s [format %.${f}f $x]
    set long [format %.[expr {$f + 80}]f $x]
    set tail [string range $long [expr {[string first . $long] + 1 + $f}] end]
    if {[regexp {^50*$} $tail]} {
        set n [expr {entier(floor($x * 10 ** $f)) + 1}]
        if {$f == 0} {
            set s $n
        } else {
            set digits [format %0[expr {$f + 1}]lld $n]
            set s [string range $digits 0 end-$f].[string range $digits end-[expr {$f - 1}] end]
        }
    }
    if {$sign ne "" && [regexp {^[0.]+$} $s]} { return -$s }
    return $sign$s
}

# The positions the ride reaches, each at the sample nearest its residue:
# a dict resIdx → that sample's meta, with residue (tourSites).
proc ::foldpark::tour::sites {track} {
    set residues [dict get $track residues]
    set sites [dict create]
    foreach m [dict get $track sampleMeta] {
        if {[dict get $m isLift] || [dict get $m u] >= 1} break
        set i [dict get $m resIdx]
        if {![dict exists $sites $i] ||
                abs([dict get $m resFloat] - $i) < abs([dict get $sites $i resFloat] - $i)} {
            dict set m residue [lindex $residues $i]
            dict set sites $i $m
        }
    }
    return $sites
}

proc ::foldpark::tour::Nearest {sites target} {
    set best ""
    dict for {i s} $sites {
        if {$best eq "" || abs([dict get $s u] - $target) < abs([dict get $best u] - $target)} { set best $s }
    }
    return $best
}

proc ::foldpark::tour::Dist {a b} {
    expr {hypot(hypot([dict get $a x] - [dict get $b x], [dict get $a y] - [dict get $b y]), [dict get $a z] - [dict get $b z])}
}

# Two positions far apart along the chain that meet in 3D, probed at 12
# places between 55 % and 77 % of the ride (contactStop); "" when none.
proc ::foldpark::tour::ContactStop {chain sites lastU} {
    variable CONTACT_LIMIT
    set residues [dict get $chain residues]
    if {[llength $residues] > $CONTACT_LIMIT} { return "" }
    set xyz [::foldpark::contacts::coords $residues]
    if {[catch {::foldpark::contacts::cutoff $xyz [dict get $chain isChromosome]} cutoff]} { return "" }
    set best ""
    set probes {}
    for {set k 0} {$k < 12} {incr k} {
        set site [Nearest $sites [expr {$lastU * (0.55 + $k * 0.02)}]]
        set i [dict get $site resIdx]
        if {[dict get $site u] < $lastU * 0.5 || [dict get $site u] > $lastU * 0.8 || $i in $probes} continue
        lappend probes $i
        foreach j [::foldpark::contacts::partners $xyz $i $cutoff] {
            set gap [expr {abs($j - $i)}]
            if {[dict exists $sites $j] && ($best eq "" || $gap > [lindex $best 2])} {
                set best [list $site [dict get $sites $j] $gap]
            }
        }
    }
    if {$best eq ""} { return "" }
    lassign $best site other gap
    set a [dict get $site residue]
    set b [dict get $other residue]
    set partnerLabel [residue_label $chain $b]
    set d [Dist $a $b]
    if {[dict get $chain isChromosome]} {
        set text "These beads are [thousands $gap] steps apart along the chromosome. In this model their gap is [tofixed [expr {2 * $d / $cutoff}] 1]× the median bead spacing."
    } else {
        set text "[residue_label $chain $a] and $partnerLabel are $gap steps apart along the chain. The two atoms used to trace them are [tofixed $d 1] Å apart in the source structure."
    }
    dict create u [dict get $site u] label [residue_label $chain $a] kind contact title "Neighbors in 3D" text $text \
        partnerU [dict get $other u] partnerLabel $partnerLabel
}

# A stop near fraction of the ride (the add of buildTourStops): before the
# final stop, of the secondary structure ss when one is given (change: where
# the compartment changes, its title then naming both), and 8 % of the ride or
# more from every stop chosen.
proc ::foldpark::tour::Add {stopsVar sites finalU lastU chain fraction kind title text {ss ""}} {
    upvar 1 $stopsVar stops
    set target [expr {$fraction * $lastU}]
    set best ""
    dict for {i s} $sites {
        set u [dict get $s u]
        if {!($u < $finalU - 0.08 * $lastU)} continue
        if {$ss eq "change"} {
            if {![Changes $chain $i]} continue
        } elseif {$ss ne "" && [dict get $s ss] ne $ss} continue
        set far 1
        foreach stop $stops {
            if {!(abs([dict get $stop u] - $u) >= 0.08 * $lastU)} { set far 0; break }
        }
        if {!$far} continue
        if {$best eq "" || abs($u - $target) < abs([dict get $best u] - $target)} { set best $s }
    }
    if {$best eq ""} return
    if {$ss eq "change"} {
        set i [dict get $best resIdx]
        set residues [dict get $chain residues]
        set title "From [dict get [lindex $residues [expr {$i - 1}]] resName] to [dict get [lindex $residues $i] resName]"
    }
    lappend stops [dict create u [dict get $best u] label [residue_label $chain [dict get $best residue]] kind $kind \
        title $title text $text partnerU "" partnerLabel ""]
}

# Whether bead i is in another compartment than the one before, both known.
proc ::foldpark::tour::Changes {chain i} {
    if {$i < 1} { return 0 }
    set residues [dict get $chain residues]
    set a [dict get [lindex $residues [expr {$i - 1}]] resName]
    set b [dict get [lindex $residues $i] resName]
    expr {$a ne $b && [regexp {^[AB]\d*$} $a] && [regexp {^[AB]\d*$} $b]}
}

# The guided stops of a track, in the order the ride meets them
# (buildTourStops).
proc ::foldpark::tour::stops {track} {
    set chain [dict get $track chain]
    set sites [sites $track]
    if {[dict size $sites] == 0} { return {} }
    set lastU [dict get [lindex [dict values $sites] end] u]
    if {$lastU == 0} { return {} }
    set stops {}
    set final [Nearest $sites [expr {0.94 * $lastU}]]
    set finalU [dict get $final u]
    set count [thousands [llength [dict get $chain residues]]]
    set contact [ContactStop $chain $sites $lastU]
    if {$contact ne ""} { lappend stops $contact }
    set A [list stops $sites $finalU $lastU $chain]
    if {[dict get $chain isChromosome]} {
        Add {*}$A 0 chromosome "DNA in space" \
            "A chromosome is DNA packaged with proteins. Here $count beads trace its path. Each bead represents a stretch of DNA."
        Add {*}$A 0.27 chromosome "" \
            "This bead marks a change in compartment. These labels group regions of DNA by the contacts they tend to make." change
        Add {*}$A 0.43 chromosome "Beads and rails" \
            "The beads mark positions in one 3D model. Smoothing rounds the turns of the track while keeping the DNA in order."
    } elseif {[dict get $chain isNucleic]} {
        Add {*}$A 0 dna "One strand" \
            "DNA and RNA are chains of building blocks called nucleotides. This strand has $count positions in the structure."
        Add {*}$A 0.28 dna "Trace the backbone" \
            "The track follows one atom per nucleotide along the strand. These guide atoms trace the path of its backbone."
    } else {
        Add {*}$A 0 structure "Follow the chain" \
            "A protein is a chain of amino acids. Each one in the chain is called a residue. Follow $count positions in this structure."
        Add {*}$A 0.23 helix "Inside a helix" \
            "The backbone coils like a spring. This local shape is called a helix, one kind of secondary structure." HELIX
        Add {*}$A 0.41 sheet "Along a β-strand" \
            "A β-strand is an extended stretch of the chain. Strands can line up side by side to form a β-sheet." SHEET
        if {[llength $stops] < 4} {
            Add {*}$A 0.42 loop "Around a bend" \
                "Here the chain runs through a loop, a stretch outside the assigned helices and β-strands. Trace how its direction changes." LOOP
        }
    }
    if {[dict get $track closeLoop]} {
        set text "Trace the whole path in the global view. Foldpark adds a return rail to take you back to the start."
    } else {
        set text "Where are the two ends of this chain? Rotate the structure in the global view to compare their positions."
    }
    lappend stops [dict create u $finalU label [residue_label $chain [dict get $final residue]] kind structure \
        title "The whole fold" text $text partnerU "" partnerLabel ""]
    set keyed [lmap s $stops { list [dict get $s u] $s }]
    lmap pair [lsort -real -index 0 $keyed] { lindex $pair 1 }
}

package provide foldpark::tour 0.1.0
