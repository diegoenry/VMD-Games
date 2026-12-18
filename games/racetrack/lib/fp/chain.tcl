# FoldPark for VMD, a port of FoldPark (https://contessotolab.org/foldpark/,
# source https://github.com/contessoto/Foldpark): MIT License, Copyright (c)
# 2026 Foldpark contributors (LICENSE-FoldPark).
#
# racetrack::fp::chain — the chains of a VMD molecule, read by the website's
# parser rules (Foldpark/src/pdbParser.js): one guide atom a residue (α
# carbon; GFP's chromophore CRO by its CA2; C4′ of a nucleotide, else its
# P), alternate locations blank, A or 1, pieces of 8 residues or more,
# nucleic when more than half their residues are. A piece is a VMD chain,
# or a segment when chain does not tell the pieces apart.
#
# A structure is {center {x y z} chains {CHAIN …}}, a CHAIN {id A key
# {chain A} label "chain A" isNucleic 0|1 isChromosome 0 residues {R …}},
# an R {resName resSeq iCode x y z ss bFactor index}.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd

namespace eval ::racetrack::fp::chain {
    # pdbParser.js: NUCLEIC_RESNAMES, MODIFIED_AA_IN_CHAIN, KYTE_DOOLITTLE
    variable NUC {A C G U T DA DC DG DT DU DI ADE CYT GUA THY URA}
    variable MODIFIED {MSE SEP TPO PTR CSO HYP MLY KCX PCA CRO CME CSD}
    variable AA [concat {ALA ARG ASN ASP CYS GLN GLU GLY HIS ILE LEU LYS MET PHE PRO SER THR TRP TYR VAL} \
        {HSD HSE HSP HID HIE HIP CYX ASH GLH LYN} $MODIFIED]
    variable GUIDE [string cat {altloc "" A 1 and ((name CA and not resname CRO and (protein or resname } \
        $AA {)) or (resname CRO and name CA2) or (name "C4'" "C4\*" P and (nucleic or resname } $NUC {)))}]
    variable KD {
        ILE 4.5 VAL 4.2 LEU 3.8 PHE 2.8 CYS 2.5 MET 1.9 ALA 1.8
        GLY -0.4 THR -0.7 SER -0.8 TRP -0.9 TYR -1.3 PRO -1.6
        HIS -3.2 GLU -3.5 GLN -3.5 ASP -3.5 ASN -3.5 LYS -3.9 ARG -4.5
    }
    variable MIN_RESIDUES 8
    # a molecule whose every protein residue STRIDE reads as coil, from this
    # many on, is taken for STRIDE failing (VMD's gives every residue coil
    # above about 7,600 residues, measured); fewer are believed (an unfolded
    # or extended chain is coil throughout)
    variable STRIDE_COIL 2000
    # the farthest a chain's guide atom stands from the one before: α
    # carbons (3.8 Å in a chain), else nucleotides (C4′)
    variable STEP {CA 4.5 CA2 4.5}
    variable STEP_NUCLEIC 8.0
}

# --- pure ---------------------------------------------------------------------------------------

# Kyte–Doolittle hydrophobicity from 0 (ARG) to 1 (ILE); 0.5 for a residue
# the scale has not (getHydrophobicityNormalized).
proc ::racetrack::fp::chain::hydro {resName} {
    variable KD
    if {![dict exists $KD $resName]} { return 0.5 }
    expr {([dict get $KD $resName] + 4.5) / 9.0}
}

# A STRIDE code as the track's secondary structure.
proc ::racetrack::fp::chain::ss_from_stride {code isNucleic} {
    if {$isNucleic} { return DNA }
    switch -- $code {
        H - G - I { return HELIX }
        E - B { return SHEET }
        default { return LOOP }
    }
}

proc ::racetrack::fp::chain::Dist {a b} {
    expr {hypot(hypot([dict get $a x] - [dict get $b x], [dict get $a y] - [dict get $b y]), [dict get $a z] - [dict get $b z])}
}

# The dihedral of four residues' guide atoms, in degrees (dihedralDeg).
proc ::racetrack::fp::chain::Dihedral {p0 p1 p2 p3} {
    set P {}
    foreach p [list $p0 $p1 $p2 $p3] { lappend P [list [dict get $p x] [dict get $p y] [dict get $p z]] }
    lassign $P a b c d
    set b1 [lmap u $b v $a {expr {$u - $v}}]
    set b2 [lmap u $c v $b {expr {$u - $v}}]
    set b3 [lmap u $d v $c {expr {$u - $v}}]
    set n1 [Cross $b1 $b2]
    set n2 [Cross $b2 $b3]
    lassign $b2 x y z
    set l [expr {hypot(hypot($x, $y), $z)}]
    if {$l == 0} { set l 1e-9 }
    set m1 [Cross $n1 [list [expr {$x / $l}] [expr {$y / $l}] [expr {$z / $l}]]]
    expr {atan2([Dot $m1 $n2], [Dot $n1 $n2]) * (180 / acos(-1))}
}
proc ::racetrack::fp::chain::Cross {u v} {
    lassign $u ux uy uz
    lassign $v vx vy vz
    list [expr {$uy * $vz - $uz * $vy}] [expr {$uz * $vx - $ux * $vz}] [expr {$ux * $vy - $uy * $vx}]
}
proc ::racetrack::fp::chain::Dot {u v} {
    expr {[lindex $u 0] * [lindex $v 0] + [lindex $u 1] * [lindex $v 1] + [lindex $u 2] * [lindex $v 2]}
}

# Secondary structure from the guide atoms alone, P-SEA style
# (inferSecondaryStructureGeometric): residues are dicts with x y z.
proc ::racetrack::fp::chain::geometric_ss {residues isNucleic} {
    set n [llength $residues]
    if {$isNucleic} { return [lrepeat $n DNA] }
    set raw [lrepeat $n LOOP]
    for {set i 1} {$i < $n - 3} {incr i} {
        set ri [lindex $residues $i]
        set d2 [Dist $ri [lindex $residues [expr {$i + 2}]]]
        set d3 [Dist $ri [lindex $residues [expr {$i + 3}]]]
        if {$i + 4 < $n} { set d4 [Dist $ri [lindex $residues [expr {$i + 4}]]] } else { set d4 99 }
        set tau [Dihedral [lindex $residues [expr {$i - 1}]] $ri [lindex $residues [expr {$i + 1}]] [lindex $residues [expr {$i + 2}]]]
        if {$d3 >= 4.4 && $d3 <= 6.2 && $d4 >= 4.9 && $d4 <= 7.4 && $tau >= 20 && $tau <= 90} {
            foreach k {0 1 2} { lset raw [expr {$i + $k}] HELIX }
        } elseif {$d2 >= 6.1 && $d2 <= 7.8 && $d3 >= 8.2 && abs($tau) >= 115} {
            foreach k {0 1} { lset raw [expr {$i + $k}] SHEET }
        }
    }
    return $raw
}

# The structure of these chains: their centre is the mean of every chain's
# guide atoms (finalizeParsedStructure).
proc ::racetrack::fp::chain::structure {chains} {
    set sx 0.0; set sy 0.0; set sz 0.0; set n 0
    foreach c $chains {
        foreach r [dict get $c residues] {
            set sx [expr {$sx + [dict get $r x]}]
            set sy [expr {$sy + [dict get $r y]}]
            set sz [expr {$sz + [dict get $r z]}]
            incr n
        }
    }
    if {$n == 0} { set n 1 }
    dict create center [list [expr {$sx / $n}] [expr {$sy / $n}] [expr {$sz / $n}]] chains $chains
}

# --- VMD ----------------------------------------------------------------------------------------

# The guide atoms of molecule m at a frame, one a residue, grouped into
# pieces in atom order: a list of {key label id isNucleic rows}, a row
# {index residue name resname resid insertion x y z beta}. Pieces under 8
# residues are left out, and a ligand written in the chain (Bonded).
proc ::racetrack::fp::chain::Pieces {m frame} {
    variable GUIDE
    set rows [vmdkit vmd scope {
        [vmdkit vmd sel $m $GUIDE -frame $frame] get {index residue name resname resid insertion chain segname x y z beta fragment}
    }]
    Group $rows
}

proc ::racetrack::fp::chain::Group {rows} {
    variable MIN_RESIDUES
    # one guide atom a residue: the first, but a nucleotide's C4′ before its P
    set order {}
    set pick [dict create]
    foreach row $rows {
        set residue [lindex $row 1]
        if {![dict exists $pick $residue]} {
            lappend order $residue
            dict set pick $residue $row
        } elseif {[lindex $row 2] in {C4' C4*} && [lindex [dict get $pick $residue] 2] ni {C4' C4*}} {
            dict set pick $residue $row
        }
    }
    # a chain value that is blank, or shared by several segments, gives way to segments
    set segs [dict create]
    foreach residue $order {
        lassign [dict get $pick $residue] - - - - - - chain segname
        dict set segs $chain $segname 1
    }
    set pieces [dict create]
    foreach residue $order {
        set row [dict get $pick $residue]
        lassign $row index - name resname resid insertion chain segname x y z beta fragment
        if {[string trim $chain] eq "" || [dict size [dict get $segs $chain]] > 1} {
            set key [list segname $segname]
        } else {
            set key [list chain $chain]
        }
        dict lappend pieces $key [list $index $residue $name $resname $resid [string trim $insertion] $x $y $z $beta $fragment]
    }
    set out {}
    dict for {key prows} $pieces {
        set prows [Bonded $prows]
        if {[llength $prows] < $MIN_RESIDUES} continue
        set nucleic 0
        foreach row $prows { if {[lindex $row 2] in {C4' C4* P}} { incr nucleic } }
        lassign $key kind id
        if {$kind eq "chain"} { set label "chain $id" } else { set label "segment $id" }
        lappend out [dict create key $key label $label id $id isNucleic [expr {$nucleic > [llength $prows] * 0.5}] rows $prows]
    }
    return $out
}

# A piece's rows without a ligand the file writes in the chain (a free
# amino acid: HETATM GLU A 901, which the website never reads, as it reads
# ATOM records only): residues alone in their bonded fragment after the
# chain's last bonded residue (atom order), from the first that stands
# farther from the residue before it than a chain's step (STEP). Residues
# alone at the chain's gaps (between missing residues, without their C, α
# carbons alone) are kept, as is every residue of a trace without bonds
# (each alone) and of a piece mostly dropped. The fragment (a row's last
# item; none from a caller that gives none) left out of the rows returned.
proc ::racetrack::fp::chain::Bonded {prows} {
    variable MIN_RESIDUES
    variable STEP
    variable STEP_NUCLEIC
    set count [dict create]
    foreach row $prows { dict incr count [lindex $row 10] }
    set n [llength $prows]
    set last -1
    for {set i 0} {$i < $n} {incr i} {
        if {[dict get $count [lindex $prows $i 10]] >= 2} { set last $i }
    }
    set end $n
    if {$last >= 0} {
        for {set i [expr {$last + 1}]} {$i < $n} {incr i} {
            set row [lindex $prows $i]
            set step $STEP_NUCLEIC
            if {[dict exists $STEP [lindex $row 2]]} { set step [dict get $STEP [lindex $row 2]] }
            lassign [lrange $row 6 8] x y z
            lassign [lrange [lindex $prows [expr {$i - 1}]] 6 8] px py pz
            if {hypot(hypot($x - $px, $y - $py), $z - $pz) > $step} {
                set end $i
                break
            }
        }
    }
    set kept [lrange $prows 0 [expr {$end - 1}]]
    if {[llength $kept] < $MIN_RESIDUES || 2 * [llength $kept] < $n} { set kept $prows }
    lmap row $kept { lrange $row 0 9 }
}

# The pieces molecule m offers: a list of {key label count isNucleic}.
proc ::racetrack::fp::chain::pieces {m args} {
    set o [vmdkit opts RACETRACK "racetrack::fp::chain::pieces" {-frame now} $args]
    lmap p [Pieces $m [dict get $o -frame]] {
        dict create key [dict get $p key] label [dict get $p label] count [llength [dict get $p rows]] \
            isNucleic [dict get $p isNucleic]
    }
}

# Every piece of molecule m at a frame, as a structure: coordinates and
# beta at that frame; the secondary structure STRIDE gives at that frame,
# the user's own assignment put back at once; the website's geometric rule
# for a piece STRIDE cannot read (no residue with N, C and O: STRIDE is not
# run when no protein piece has one), when STRIDE fails, or when it reads
# every residue coil (AllCoil).
proc ::racetrack::fp::chain::structure_of {m args} {
    set o [vmdkit opts RACETRACK "racetrack::fp::chain::structure_of" {-frame now} $args]
    set frame [dict get $o -frame]
    set pieces [Pieces $m $frame]
    set backbone [Backbone $m]
    set stride 0
    foreach p $pieces {
        if {[dict get $p isNucleic]} continue
        foreach row [dict get $p rows] {
            if {[dict exists $backbone [lindex $row 1]]} { set stride 1; break }
        }
    }
    set codes [dict create]
    if {$stride} {
        set stride [expr {![catch {set codes [Stride $m $frame]}]}]
    }
    if {$stride && [AllCoil $pieces $codes $backbone]} { set stride 0 }
    set chains {}
    foreach p $pieces {
        set nucleic [dict get $p isNucleic]
        set residues [lmap row [dict get $p rows] {
            lassign $row index - - resname resid insertion x y z beta
            dict create resName $resname resSeq $resid iCode $insertion x $x y $y z $z ss LOOP bFactor $beta index $index
        }]
        set useStride 0
        if {$stride && !$nucleic} {
            foreach row [dict get $p rows] {
                if {[dict exists $backbone [lindex $row 1]]} { set useStride 1; break }
            }
        }
        if {$useStride} {
            set ss [lmap row [dict get $p rows] { ss_from_stride [dict get $codes [lindex $row 1]] 0 }]
        } else {
            set ss [geometric_ss $residues $nucleic]
        }
        set residues [lmap r $residues s $ss { dict set r ss $s }]
        lappend chains [dict create id [dict get $p id] key [dict get $p key] label [dict get $p label] \
            isNucleic $nucleic isChromosome 0 residues $residues]
    }
    set s [structure $chains]
    dict set s mol $m
    return $s
}

# Whether STRIDE read every protein residue it could read (with N, C and O)
# as coil, STRIDE_COIL of them or more: VMD's STRIDE gives that when it
# fails on a big molecule, and no molecule that big is coil throughout.
proc ::racetrack::fp::chain::AllCoil {pieces codes backbone} {
    variable STRIDE_COIL
    set n 0
    foreach p $pieces {
        if {[dict get $p isNucleic]} continue
        foreach row [dict get $p rows] {
            set residue [lindex $row 1]
            if {![dict exists $backbone $residue]} continue
            if {[dict exists $codes $residue] && [ss_from_stride [dict get $codes $residue] 0] ne "LOOP"} { return 0 }
            incr n
        }
    }
    expr {$n >= $STRIDE_COIL}
}

# STRIDE's codes at a frame, residue → code; the molecule's frame shown and
# every atom's structure put back as they were, also after an error. A
# failed STRIDE says nothing (mol ssrecalc keeps the old assignment and
# raises no error, measured, VMD 2.1a1): see Recalc. It is tried twice (a
# run was seen to lose its output file), then an error.
proc ::racetrack::fp::chain::Stride {m frame} {
    variable GUIDE
    set shown [molinfo $m get frame]
    switch -- $frame {
        now { set f $shown }
        last - -1 { set f [expr {[molinfo $m get numframes] - 1}] }
        default { set f $frame }
    }
    vmdkit vmd scope {
        set all [vmdkit vmd sel $m all]
        set kept [$all get structure]
        try {
            if {$f != $shown} { molinfo $m set frame $f }
            set guide [vmdkit vmd sel $m $GUIDE]
            set pairs ""
            for {set attempt 0} {$attempt < 2 && $pairs eq ""} {incr attempt} {
                set pairs [Recalc $m $all $guide]
            }
        } finally {
            if {$f != $shown} { molinfo $m set frame $shown }
            $all set structure $kept
        }
    }
    if {$pairs eq ""} {
        return -code error -errorcode {RACETRACK STATE} "STRIDE gave no secondary structure"
    }
    set codes [dict create]
    foreach pair $pairs { dict set codes {*}$pair }
    return $codes
}

# One STRIDE run: the guide atoms' {residue code} pairs, or "" when it
# failed. Every residue is set to C (coil) first, so that one STRIDE does
# not assign reads as a loop; when only C comes back, a run from H tells a
# coil from a failure (a failed run gives back H), and is the one read (the
# first may have failed).
proc ::racetrack::fp::chain::Recalc {m all guide} {
    $all set structure C
    mol ssrecalc $m
    set pairs [$guide get {residue structure}]
    if {[lsort -unique [lmap p $pairs {lindex $p 1}]] ne "C"} { return $pairs }
    $all set structure H
    mol ssrecalc $m
    set again [$guide get {residue structure}]
    if {[lsort -unique [lmap p $again {lindex $p 1}]] eq "H"} { return "" }
    return $again
}

# The residues with all three backbone atoms N, C and O: residue → 1.
proc ::racetrack::fp::chain::Backbone {m} {
    set pairs [vmdkit vmd scope { [vmdkit vmd sel $m "name N C O"] get {residue name} }]
    set seen [dict create]
    foreach pair $pairs { dict set seen {*}$pair 1 }
    set out [dict create]
    dict for {residue names} $seen {
        if {[dict size $names] == 3} { dict set out $residue 1 }
    }
    return $out
}

package provide racetrack::fp::chain 0.1.0
