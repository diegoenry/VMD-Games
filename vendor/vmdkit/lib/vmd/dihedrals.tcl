# vmdkit::dihedrals — the dihedral angles of a molecule: their definitions
# (protein backbone φ ψ ω, side-chain χ1–χ5, nucleic α–ζ and χ, rotatable
# bonds) and finding them in a selection of a VMD molecule (decision 0010:
# what DihedralView, the second plugin, needed; its plan's G1). Lifted as it
# was from DihedralView's port (lib/dihedrals.tcl there), itself from the
# first DihedralView's defs.tcl and core.tcl (detect, _detect_residue_based,
# _detect_rotatable, add_custom, import_labels, resolve_quad), its numbers
# and order kept; two changes the port made (its decision 0001):
#   - neighbours are the residues bonded to it (C to N for the protein's
#     backbone, O3' to P for a nucleic acid's), not residue ± 1: VMD splits
#     a residue whose backbone has alternate locations into two residue
#     indices, so that residue ± 1 was another copy of the same residue;
#   - one conformer is measured: the atoms without an alternate location
#     and those of the first letter (VMDFlow's Backbone geometry), not every
#     copy of a residue.
# Neither changes an answer on a molecule without alternate locations.
# Selections are borrowed through vmdkit vmd sel and freed: the caller's
# host's (vmdkit vmd as, a job's, a node run's). docs/modules/dihedrals.md
# describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::vmd 1.9

namespace eval ::vmdkit::dihedrals {
    # Canonical residue names for the force fields' variants.
    variable resalias
    array set resalias {
        HSD HIS HSE HIS HSP HIS HID HIS HIE HIS HIP HIS HIS1 HIS HIS2 HIS
        HISA HIS HISB HIS HISH HIS HISD HIS HISE HIS HISP HIS
        CYX CYS CYM CYS CYS2 CYS
        ASH ASP ASPP ASP ASPH ASP
        GLH GLU GLUP GLU GLUH GLU
        LYN LYS LSN LYS LYP LYS LYSH LYS
        ARN ARG
        MSE MET
        NALA ALA CALA ALA
        ADE A A5 A A3 A DA A RA A RA5 A RA3 A DA5 A DA3 A
        GUA G G5 G G3 G DG G RG G RG5 G RG3 G DG5 G DG3 G
        CYT C C5 C C3 C DC C RC C RC5 C RC3 C DC5 C DC3 C
        URA U U5 U U3 U RU U RU5 U RU3 U
        THY T T5 T T3 T DT T DT5 T DT3 T
    }
    # Each definition: four atoms {offset names}, offset the residue before
    # (-1), this one (0) or the one after (1), names the atom names taken,
    # the first one there (CHARMM, PDB and AMBER names; O3' or O3*).
    # Protein backbone: omega(i) is the peptide bond before residue i, with
    # phi(i).
    variable backbone {
        phi   {{-1 C}  {0 N}  {0 CA} {0 C}}
        psi   {{0 N}   {0 CA} {0 C}  {1 N}}
        omega {{-1 CA} {-1 C} {0 N}  {0 CA}}
    }
    # Nucleic-acid backbone and glycosidic torsions.
    variable nucleic {
        alpha   {{-1 {O3' O3*}} {0 P} {0 {O5' O5*}} {0 {C5' C5*}}}
        beta    {{0 P} {0 {O5' O5*}} {0 {C5' C5*}} {0 {C4' C4*}}}
        gamma   {{0 {O5' O5*}} {0 {C5' C5*}} {0 {C4' C4*}} {0 {C3' C3*}}}
        delta   {{0 {C5' C5*}} {0 {C4' C4*}} {0 {C3' C3*}} {0 {O3' O3*}}}
        epsilon {{0 {C4' C4*}} {0 {C3' C3*}} {0 {O3' O3*}} {1 P}}
        zeta    {{0 {C3' C3*}} {0 {O3' O3*}} {1 P} {1 {O5' O5*}}}
    }
    variable nucleic_chi
    array set nucleic_chi {
        A {{0 {O4' O4*}} {0 {C1' C1*}} {0 N9} {0 C4}}
        G {{0 {O4' O4*}} {0 {C1' C1*}} {0 N9} {0 C4}}
        C {{0 {O4' O4*}} {0 {C1' C1*}} {0 N1} {0 C2}}
        U {{0 {O4' O4*}} {0 {C1' C1*}} {0 N1} {0 C2}}
        T {{0 {O4' O4*}} {0 {C1' C1*}} {0 N1} {0 C2}}
    }
    # Side-chain chi angles, as atom-name quadruples (all of the residue).
    variable chi
    array set chi {
        ARG {{N CA CB CG} {CA CB CG CD} {CB CG CD NE} {CG CD NE CZ} {CD NE CZ NH1}}
        ASN {{N CA CB CG} {CA CB CG OD1}}
        ASP {{N CA CB CG} {CA CB CG OD1}}
        CYS {{N CA CB SG}}
        GLN {{N CA CB CG} {CA CB CG CD} {CB CG CD OE1}}
        GLU {{N CA CB CG} {CA CB CG CD} {CB CG CD OE1}}
        HIS {{N CA CB CG} {CA CB CG ND1}}
        ILE {{N CA CB CG1} {CA CB CG1 {CD1 CD}}}
        LEU {{N CA CB CG} {CA CB CG CD1}}
        LYS {{N CA CB CG} {CA CB CG CD} {CB CG CD CE} {CG CD CE NZ}}
        MET {{N CA CB CG} {CA CB CG SD} {CB CG SD CE}}
        PHE {{N CA CB CG} {CA CB CG CD1}}
        PRO {{N CA CB CG} {CA CB CG CD}}
        SER {{N CA CB {OG OG1}}}
        THR {{N CA CB OG1}}
        TRP {{N CA CB CG} {CA CB CG CD1}}
        TYR {{N CA CB CG} {CA CB CG CD1}}
        VAL {{N CA CB CG1}}
    }
    # Torsions whose end groups are symmetric: a 180-degree flip is no
    # change of conformation (period 2).
    variable symmetric
    array set symmetric {
        PHE,chi2 2 TYR,chi2 2 ASP,chi2 2 GLU,chi3 2 ARG,chi5 2
    }
    # The types found by `find`, in the order a residue's are found.
    variable types {phi psi omega chi1 chi2 chi3 chi4 chi5
                    alpha beta gamma delta epsilon zeta chi rotatable}
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::dihedrals::_fail {kind call message} {
    ::vmdkit::fail [list DIHEDRALS $kind] $call $message
}

# The types of dihedral `find` knows.
proc ::vmdkit::dihedrals::types {} {
    variable types
    lrange $types 0 end
}

# A residue name as the definitions know it (HSD → HIS, DA → A …).
proc ::vmdkit::dihedrals::canonical {resname} {
    variable resalias
    set r [string toupper $resname]
    if {[info exists resalias($r)]} { return $resalias($r) }
    return $r
}

proc ::vmdkit::dihedrals::is_backbone {type} { expr {$type in {phi psi omega}} }
proc ::vmdkit::dihedrals::is_sidechain {type} { regexp {^chi[0-9]$} $type }
proc ::vmdkit::dihedrals::is_nucleic {type} { expr {$type in {alpha beta gamma delta epsilon zeta chi}} }

# A type's name in Greek letters ("chi1" → "χ1"); VMD's 3D text has no
# Greek: the ascii names are kept for it.
proc ::vmdkit::dihedrals::greek {type} {
    set map {phi φ psi ψ omega ω chi χ alpha α beta β gamma γ
             delta δ epsilon ε zeta ζ}
    if {[regexp {^chi(\d)$} $type -> n]} { return "χ$n" }
    if {[dict exists $map $type]} { return [dict get $map $type] }
    return $type
}

# The period of a type in a residue: 2 when its end group is symmetric (a
# flip of 180 degrees is no change), else 1.
proc ::vmdkit::dihedrals::period {resname type} {
    variable symmetric
    set c [canonical $resname]
    if {[info exists symmetric($c,$type)]} { return $symmetric($c,$type) }
    return 1
}

# The dihedrals of the types asked for in a selection of molecule m, in the
# first DihedralView's order: the residue-based types by residue (each
# residue's backbone, then nucleic, then its χ), then the rotatable bonds.
# -heavy 1: a rotatable bond is one whose turn moves heavy atoms. -covered:
# central bonds {b c} already measured elsewhere (a table the dihedrals go
# into), which rotatable bonds leave out, as they leave out the typed
# dihedrals' found here. Each dihedral is a dict: type indices names period
# label ascii resname resid chain segname insertion residue reslabel.
proc ::vmdkit::dihedrals::find {m text want args} {
    set call "vmdkit dihedrals find"
    set o [::vmdkit::opts DIHEDRALS $call {-heavy 1 -covered {}} $args]
    set heavy [dict get $o -heavy]
    if {![string is boolean -strict $heavy]} { _fail USAGE $call "-heavy is 1 or 0, not \"$heavy\"" }
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    if {[catch {llength $want}]} { _fail VALUE $call "the types are a list, not \"$want\"" }
    return [_find $call $m $text $want $heavy [dict get $o -covered] [types]]
}
proc ::vmdkit::dihedrals::_find {call m text want heavy covered known} {
    foreach t $want {
        if {$t ni $known} { _fail VALUE $call "unknown dihedral type \"$t\" (valid: [join $known {, }])" }
    }
    if {[string trim $text] eq ""} { _fail VALUE $call "the atom selection is empty" }
    ::vmdkit::vmd::scope {
        if {[catch {::vmdkit::vmd::sel $m $text} S]} { _fail VALUE $call "invalid atom selection \"$text\": [_bare $S]" }
        if {[$S num] == 0} { _fail VALUE $call "selection \"$text\" matches no atoms in molecule $m" }
        set conf [_conformer $m $S]
        set out {}
        set wantres [expr {[llength [lsearch -all -inline -regexp $want \
            {^(phi|psi|omega|chi[1-5]|alpha|beta|gamma|delta|epsilon|zeta|chi)$}]] > 0}]
        if {$wantres} {
            # Water never carries these dihedrals; leaving it out keeps
            # finding them fast on solvated systems selected with "all".
            set R [::vmdkit::vmd::sel $m "same residue as (($text) and not water)"]
            set selres [lsort -integer -unique [$R get residue]]
            if {[llength $selres]} { set out [_residue_based $m $selres $want $conf] }
        }
        if {"rotatable" in $want} {
            foreach d $out {
                lassign [dict get $d indices] - b c
                lappend covered [list $b $c]
            }
            lappend out {*}[_rotatable $m $text $heavy $covered $conf]
        }
    }
    return $out
}

# A message of the kit without the kit's call before it.
proc ::vmdkit::dihedrals::_bare {msg} { regsub {^vmdkit [a-z]+ [a-z_]+: } $msg "" }

# One conformer: "" when the selection's atoms have no alternate location,
# else a selection text that keeps the atoms without one and those of the
# first letter.
proc ::vmdkit::dihedrals::_conformer {m S} {
    set alts [lsort -unique [lmap a [$S get altloc] { if {$a eq ""} continue; set a }]]
    if {![llength $alts]} { return "" }
    return "and (altloc \"\" [lindex $alts 0])"
}

# A selection text naming these residues by ranges.
proc ::vmdkit::dihedrals::_residue_text {rs} {
    set t [::vmdkit::vmd::index_text $rs]
    regsub {^index} $t residue
}

proc ::vmdkit::dihedrals::_residue_based {m selres want conf} {
    variable backbone; variable nucleic; variable chi; variable nucleic_chi; variable symmetric
    # The residues bonded to them: the backbone's links before and after
    # (C to N, O3' to P) reach into them, selected or not.
    # (the link atoms picked here: VMD's selections read ' as a quote and
    # "O3*" as a pattern)
    set E [::vmdkit::vmd::sel $m "([_residue_text $selres]) $conf"]
    set nbr {}
    foreach n [$E get name] b [$E getbonds] {
        if {$n in {N C P O3' O3*}} { lappend nbr {*}$b }
    }
    set nbr [lsort -unique -integer $nbr]
    set all $selres
    if {[llength $nbr]} {
        set Nb [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $nbr]]
        set all [lsort -unique -integer [concat $selres [$Nb get residue]]]
    }
    set s [::vmdkit::vmd::sel $m "([_residue_text $all]) $conf"]
    set props [$s get {index name residue resname resid chain segname insertion}]
    set bonds [$s getbonds]
    array set at {}
    array set rinfo {}
    array set bonded {}
    foreach p $props b $bonds {
        lassign $p idx name res resname resid chain seg ins
        set at($res,$name) $idx
        set bonded($idx) $b
        if {![info exists rinfo($res)]} {
            set rinfo($res) [list $resname $resid $chain $seg [string trim $ins]]
        }
    }
    # the residue bonded after r and before it: the protein's C to N, a
    # nucleic acid's O3' to P
    array set ofN {}; array set ofP {}
    foreach r $all {
        if {[info exists at($r,N)]} { set ofN($at($r,N)) $r }
        if {[info exists at($r,P)]} { set ofP($at($r,P)) $r }
    }
    array set pnext {}; array set pprev {}; array set nnext {}; array set nprev {}
    foreach r $all {
        if {[info exists at($r,C)]} {
            foreach j $bonded($at($r,C)) {
                if {[info exists ofN($j)] && $ofN($j) != $r} { set pnext($r) $ofN($j); set pprev($ofN($j)) $r }
            }
        }
        foreach o3 {O3' O3*} {
            if {![info exists at($r,$o3)]} continue
            foreach j $bonded($at($r,$o3)) {
                if {[info exists ofP($j)] && $ofP($j) != $r} { set nnext($r) $ofP($j); set nprev($ofP($j)) $r }
            }
            break
        }
    }
    # Chain or segment in the labels only when the residues span several.
    set chains {}
    foreach r $selres {
        if {[info exists rinfo($r)]} { lappend chains [lindex $rinfo($r) 2]:[lindex $rinfo($r) 3] }
    }
    set multichain [expr {[llength [lsort -unique $chains]] > 1}]

    set out {}
    foreach r $selres {
        # (a residue of another conformer only)
        if {![info exists rinfo($r)]} continue
        lassign $rinfo($r) resname resid chain seg ins
        set canon [canonical $resname]
        # insertion codes (antibody numbering 82A, 82B …) keep labels apart
        set reslabel "$resname$resid$ins"
        if {$multichain} { set reslabel "[_tag $chain $seg]:$reslabel" }
        set base [dict create resname $resname resid $resid chain $chain segname $seg insertion $ins \
            residue $r reslabel $reslabel]
        set cands {}
        foreach {t def} $backbone {
            if {$t in $want} { lappend cands $t $def protein }
        }
        foreach {t def} $nucleic {
            if {$t in $want} { lappend cands $t $def nucleic }
        }
        if {"chi" in $want && [info exists nucleic_chi($canon)]} {
            lappend cands chi $nucleic_chi($canon) nucleic
        }
        if {[info exists chi($canon)]} {
            set k 0
            foreach q $chi($canon) {
                incr k
                if {"chi$k" ni $want} continue
                set def {}
                foreach n $q { lappend def [list 0 $n] }
                lappend cands chi$k $def protein
            }
        }
        foreach {t def link} $cands {
            set idxs {}
            set names {}
            foreach spec $def {
                lassign $spec off alts
                set rr [_neighbour $r $off $link pprev pnext nprev nnext]
                if {$rr eq ""} break
                set found -1
                foreach nm $alts {
                    if {[info exists at($rr,$nm)]} {
                        set found $at($rr,$nm)
                        lappend names $nm
                        break
                    }
                }
                if {$found < 0} break
                lappend idxs $found
            }
            if {[llength $idxs] != 4} continue
            # Each atom bonded to the next: no chain breaks, termini or
            # mislabelled atoms.
            set ok 1
            foreach {i j} [list {*}[lrange $idxs 0 1] {*}[lrange $idxs 1 2] {*}[lrange $idxs 2 3]] {
                if {![info exists bonded($i)] || $j ni $bonded($i)} { set ok 0; break }
            }
            if {!$ok} continue
            set per 1
            if {[info exists symmetric($canon,$t)]} { set per $symmetric($canon,$t) }
            set d $base
            dict set d type $t
            dict set d indices $idxs
            dict set d names $names
            dict set d period $per
            dict set d label "$reslabel [greek $t]"
            dict set d ascii "$reslabel $t"
            lappend out $d
        }
    }
    return $out
}

# The residue at an offset of r along a link (protein or nucleic): r, the
# one bonded before it, the one bonded after it, or "" when there is none.
proc ::vmdkit::dihedrals::_neighbour {r off link pp pn np nn} {
    if {$off == 0} { return $r }
    if {$link eq "protein"} { upvar 1 $pp prev $pn next } else { upvar 1 $np prev $nn next }
    if {$off < 0} {
        if {[info exists prev($r)]} { return $prev($r) }
        return ""
    }
    if {[info exists next($r)]} { return $next($r) }
    return ""
}

# The chain's name in a label, else the segment's (a chain "" or X says
# nothing).
proc ::vmdkit::dihedrals::_tag {chain seg} {
    if {$chain ne "" && $chain ne "X"} { return $chain }
    return $seg
}

# Rotatable single bonds (not in a ring of up to eight atoms, an atom
# bonded beyond each end) of a selection: ligands, lipids, sugars, polymers.
proc ::vmdkit::dihedrals::_rotatable {m text heavy covered conf} {
    set s [::vmdkit::vmd::sel $m "($text) $conf"]
    set core [$s get index]
    set nb [$s getbonds]
    # Chain or segment in the labels when the selection spans several.
    set multichain [expr {[llength [lsort -unique [$s get chain]]] > 1 || [llength [lsort -unique [$s get segname]]] > 1}]
    array set insel {}
    foreach i $core b $nb { set insel($i) $b }

    # Only bonds with another neighbour at each end can be rotatable, and
    # not those of a three-atom ring (water with its H-H bond): the other
    # atoms (water, ions) are left out here, before the shells below.
    set cand {}
    foreach i $core {
        set bi $insel($i)
        if {[llength $bi] < 2} continue
        foreach j $bi {
            if {$j <= $i || ![info exists insel($j)]} continue
            set bj $insel($j)
            set nj [llength $bj]
            if {$nj < 2} continue
            if {$nj == 2 && [llength $bi] == 2 &&
                [lindex $bi [expr {[lindex $bi 0] == $j}]] == [lindex $bj [expr {[lindex $bj 0] == $i}]]} continue
            lappend cand $i $j
        }
    }
    set core [lsort -integer -unique $cand]
    if {![llength $core]} { return {} }

    # Four bond shells around those atoms: every atom of a ring of up to
    # eight atoms through a candidate bond, also when the selection cuts
    # through the ring, so that the ring search sees the whole ring.
    set shell $core
    foreach i $core { lappend shell {*}$insel($i) }
    set shell [lsort -integer -unique $shell]
    for {set k 0} {$k < 3} {incr k} {
        set s [::vmdkit::vmd::sel $m "([::vmdkit::vmd::index_text $shell]) $conf"]
        set more $shell
        foreach b [$s getbonds] { lappend more {*}$b }
        set more [lsort -integer -unique $more]
        if {[llength $more] == [llength $shell]} break
        set shell $more
    }
    set s [::vmdkit::vmd::sel $m "([::vmdkit::vmd::index_text $shell]) $conf"]
    set props [$s get {index name mass residue resname resid chain segname insertion}]
    set bonds [$s getbonds]
    array set bonded {}
    array set info {}
    foreach p $props b $bonds {
        set i [lindex $p 0]
        set bonded($i) $b
        set info($i) $p
    }
    # Central bonds measured already are not measured again.
    array set cov {}
    foreach bc $covered {
        lassign $bc b c
        set cov($b,$c) 1; set cov($c,$b) 1
    }
    set out {}
    foreach i $core {
        if {![info exists bonded($i)]} continue
        foreach j $bonded($i) {
            if {$j <= $i || ![info exists insel($j)]} continue
            if {[info exists cov($i,$j)]} continue
            if {$heavy && (![_heavy $info($i)] || ![_heavy $info($j)])} continue
            set ni {}; set nj {}
            foreach k $bonded($i) {
                if {$k == $j || ![info exists info($k)]} continue
                if {$heavy && ![_heavy $info($k)]} continue
                lappend ni $k
            }
            foreach k $bonded($j) {
                if {$k == $i || ![info exists info($k)]} continue
                if {$heavy && ![_heavy $info($k)]} continue
                lappend nj $k
            }
            if {[llength $ni] == 0 || [llength $nj] == 0} continue
            if {[_in_ring $i $j bonded 8]} continue
            # Reference atoms: the heaviest neighbour (the lowest index on ties).
            set a [_pick_ref $ni info]
            set d [_pick_ref $nj info]
            lassign $info($i) - nb_ mb res resname resid chain seg ins
            set nc_ [lindex $info($j) 1]
            set ins [string trim $ins]
            set reslabel "$resname$resid$ins"
            if {$multichain} { set reslabel "[_tag $chain $seg]:$reslabel" }
            lappend out [dict create resname $resname resid $resid chain $chain \
                segname $seg insertion $ins residue $res reslabel $reslabel \
                type rotatable indices [list $a $i $j $d] \
                names [list [lindex $info($a) 1] $nb_ $nc_ [lindex $info($d) 1]] \
                period 1 label "$reslabel $nb_-$nc_" ascii "$reslabel $nb_-$nc_"]
            set cov($i,$j) 1; set cov($j,$i) 1
        }
    }
    return $out
}

# Heavy: a mass above 1.5, or no mass and a name not starting with H.
proc ::vmdkit::dihedrals::_heavy {p} {
    lassign $p idx name mass
    if {$mass > 1.5} { return 1 }
    if {$mass > 0} { return 0 }
    return [expr {![string match {H*} $name]}]
}

proc ::vmdkit::dihedrals::_pick_ref {cands infovar} {
    upvar 1 $infovar info
    set best [lindex $cands 0]
    foreach k $cands {
        set mk [lindex $info($k) 2]; set mb [lindex $info($best) 2]
        if {$mk > $mb || ($mk == $mb && $k < $best)} { set best $k }
    }
    return $best
}

# Is bond i-j in a ring of at most maxsize atoms? (a search from i that
# does not take i-j)
proc ::vmdkit::dihedrals::_in_ring {i j bondvar maxsize} {
    upvar 1 $bondvar bonded
    set frontier [list $i]
    array set dist [list $i 0]
    while {[llength $frontier]} {
        set next {}
        foreach u $frontier {
            if {$dist($u) >= $maxsize - 1} continue
            if {![info exists bonded($u)]} continue
            foreach v $bonded($u) {
                if {$u == $i && $v == $j} continue
                if {$v == $j} { return 1 }
                if {[info exists dist($v)]} continue
                set dist($v) [expr {$dist($u) + 1}]
                lappend next $v
            }
        }
        set frontier $next
    }
    return 0
}

# A dihedral of four atoms given by their indices (a dict as find gives,
# type custom). -label: its name, by default "<resname><resid> A-B-C-D".
proc ::vmdkit::dihedrals::quad {m idxs args} {
    set call "vmdkit dihedrals quad"
    set o [::vmdkit::opts DIHEDRALS $call {-label ""} $args]
    if {![::vmdkit::vmd::exists $m]} { _fail VALUE $call "molecule \"$m\" does not exist" }
    if {[catch {llength $idxs} n] || $n != 4} {
        if {[catch {llength $idxs} n]} { set n "not a list" }
        _fail VALUE $call "a dihedral needs exactly four atoms, got $n"
    }
    foreach i $idxs {
        if {![string is integer -strict $i] || $i < 0} { _fail VALUE $call "atom index \"$i\" is not a non-negative integer" }
    }
    if {[llength [lsort -unique -integer $idxs]] != 4} { _fail VALUE $call "the four atoms must be different: $idxs" }
    ::vmdkit::vmd::scope {
        set s [::vmdkit::vmd::sel $m [::vmdkit::vmd::index_text $idxs]]
        set found [$s num]
        if {$found != 4} { _fail VALUE $call "atom indices $idxs: only $found of the 4 exist in molecule $m" }
        foreach p [$s get {index name residue resname resid chain segname insertion}] { set pp([lindex $p 0]) $p }
    }
    set names {}
    foreach i $idxs { lappend names [lindex $pp($i) 1] }
    lassign $pp([lindex $idxs 1]) - - res resname resid chain seg ins
    set label [dict get $o -label]
    if {$label eq ""} { set label "$resname$resid [join $names -]" }
    dict create resname $resname resid $resid chain $chain segname $seg insertion [string trim $ins] \
        residue $res reslabel "$resname$resid" type custom indices $idxs \
        names $names period 1 label $label ascii $label
}

# The four atoms VMD's dihedral labels (Mouse > Label > Dihedral) name on
# molecule m: a list of index quadruples.
proc ::vmdkit::dihedrals::from_labels {m} {
    set out {}
    foreach lab [vmd_label list Dihedrals] {
        set idxs {}
        foreach a [lrange $lab 0 3] {
            lassign $a lm li
            if {$lm != $m} { set idxs {}; break }
            lappend idxs $li
        }
        if {[llength $idxs] == 4} { lappend out $idxs }
    }
    return $out
}

# Four atoms from what a person typed: four indices, or a selection of
# exactly four atoms, ordered along their bonds when they form a chain.
proc ::vmdkit::dihedrals::resolve {m txt} {
    set call "vmdkit dihedrals resolve"
    if {[llength $txt] == 4 && [string is integer -strict [lindex $txt 0]] &&
        [string is integer -strict [lindex $txt 1]] && [string is integer -strict [lindex $txt 2]] &&
        [string is integer -strict [lindex $txt 3]]} {
        return $txt
    }
    ::vmdkit::vmd::scope {
        if {[catch {::vmdkit::vmd::sel $m $txt} s]} { _fail VALUE $call "invalid selection: [_bare $s]" }
        set n [$s num]
        set idx [$s get index]
        set bonds [$s getbonds]
    }
    if {$n != 4} { _fail VALUE $call "the selection \"$txt\" has $n atoms; a dihedral needs exactly 4" }
    foreach i $idx b $bonds {
        set nb($i) {}
        foreach j $b { if {$j in $idx} { lappend nb($i) $j } }
    }
    set ends {}
    foreach i $idx { if {[llength $nb($i)] == 1} { lappend ends $i } }
    if {[llength $ends] != 2} { return $idx }
    set path [list [lindex $ends 0]]
    set prev -1
    while {[llength $path] < 4} {
        set cur [lindex $path end]
        set nxt ""
        foreach j $nb($cur) { if {$j != $prev} { set nxt $j } }
        if {$nxt eq ""} { return $idx }
        set prev $cur
        lappend path $nxt
    }
    return $path
}

package provide vmdkit::dihedrals 1.9.0
