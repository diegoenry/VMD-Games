# T0 · chains: the website's geometric secondary structure and
# hydrophobicity, STRIDE's codes read, and the pieces a molecule offers
# (by chain, by segment when chain does not tell them apart, 8 residues or
# more), over VMDKit's fake VMD commands.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::chain
testkit begin chain
set C ::foldpark::chain

# --- pure ---------------------------------------------------------------------------------------
set g [::fptest::json geometric_ss.json]
foreach name {1UBQ_CA 1MBN_noSS} {
    set in [dict get $g $name]
    set residues [lmap p [dict get $in residues] { lassign $p x y z; dict create x $x y $y z $z }]
    testkit same chain_geometric_ss_$name [${C}::geometric_ss $residues [dict get $in isNucleic]] [dict get $in ss]
}
testkit same chain_geometric_ss_nucleic [${C}::geometric_ss [lrepeat 9 {x 0 y 0 z 0}] 1] [lrepeat 9 DNA]
testkit near chain_hydro_ile [${C}::hydro ILE] 1.0 1e-12
testkit near chain_hydro_arg [${C}::hydro ARG] 0.0 1e-12
testkit near chain_hydro_unknown [${C}::hydro CRO] 0.5 1e-12
testkit same chain_stride_codes [lmap c {H G I E B T C ""} {${C}::ss_from_stride $c 0}] \
    {HELIX HELIX HELIX SHEET SHEET LOOP LOOP LOOP}
testkit same chain_stride_nucleic [${C}::ss_from_stride H 1] DNA
set s [${C}::structure [list {id A residues {{x 0 y 0 z 0} {x 2 y 0 z 0}}} {id B residues {{x 4 y 3 z 0}}}]]
testkit same chain_structure_center [dict get $s center] {2.0 1.0 0.0}

# --- pieces: over VMDKit's fake commands in tclsh, molecules read from PDB text in VMD --------
set invmd [llength [info commands ::atomselect]]
if {!$invmd} {
    package require vmdkit::stubs
    vmdkit stubs install
    atomselect macro protein {resname ALA GLY}
    atomselect macro nucleic {resname DA DT}
}

# n residues of the given chain and segname, each N CA C, from resid 1
proc fake_residues {n chain segname {resname ALA}} {
    set atoms {}
    for {set r 1} {$r <= $n} {incr r} {
        foreach a {N CA C} {
            lappend atoms [list name $a resname $resname resid $r chain $chain segname $segname]
        }
    }
    return $atoms
}
# A molecule of these atoms, 1.5 Å apart along x (bonded in a line: one
# fragment, as VMD finds them).
proc fake_molecule {atoms} {
    if {!$::invmd} {
        set coords {}
        set i 0
        foreach a $atoms { lappend coords [list [expr {$i * 1.5}] 0 0]; incr i }
        set atoms [lmap a $atoms { dict set a fragment 0 }]
        return [vmdkit stubs new_molecule [list name test atoms $atoms frames [list $coords]]]
    }
    set file [file join $::plugintest::out chain_fake_[incr ::fakes].pdb]
    set ch [open $file w]
    set i 0
    foreach a $atoms {
        set altloc ""
        if {[dict exists $a altloc]} { set altloc [dict get $a altloc] }
        puts $ch [format "ATOM  %5d  %-3s%1s%3s %1s%4d    %8.3f%8.3f%8.3f%6.2f%6.2f      %-4s" [expr {$i + 1}] \
            [dict get $a name] $altloc [dict get $a resname] [dict get $a chain] [dict get $a resid] \
            [expr {$i * 1.5}] 0 0 1 0 [dict get $a segname]]
        incr i
    }
    puts $ch END
    close $ch
    mol new $file waitfor all
}

set m [fake_molecule [concat [fake_residues 10 "" PROA] [fake_residues 9 "" PROB]]]
testkit same chain_pieces_by_segname [lmap p [${C}::pieces $m] {dict get $p key}] {{segname PROA} {segname PROB}}
testkit same chain_pieces_segment_label [lmap p [${C}::pieces $m] {dict get $p label}] {{segment PROA} {segment PROB}}
testkit same chain_pieces_count [lmap p [${C}::pieces $m] {dict get $p count}] {10 9}

set m [fake_molecule [concat [fake_residues 10 A PROA] [fake_residues 9 B PROB]]]
testkit same chain_pieces_by_chain [lmap p [${C}::pieces $m] {dict get $p key}] {{chain A} {chain B}}

set m [fake_molecule [concat [fake_residues 10 A PROA] [fake_residues 9 A PROB]]]
testkit same chain_pieces_shared_chain [lmap p [${C}::pieces $m] {dict get $p key}] {{segname PROA} {segname PROB}}

set m [fake_molecule [concat [fake_residues 10 A PROA] [fake_residues 7 B PROB]]]
testkit same chain_pieces_short_dropped [lmap p [${C}::pieces $m] {dict get $p key}] {{chain A}}

# a nucleic piece: one P and one C4' a residue, the C4' its guide
set atoms {}
for {set r 1} {$r <= 8} {incr r} {
    lappend atoms [list name P resname DA resid $r chain N segname DNA]
    lappend atoms [list name C4' resname DA resid $r chain N segname DNA]
}
set m [fake_molecule $atoms]
set p [lindex [${C}::pieces $m] 0]
testkit same chain_pieces_nucleic [list [dict get $p key] [dict get $p isNucleic]] {{chain N} 1}

# altloc B and calcium named CA are not guide atoms
set m [fake_molecule [concat [fake_residues 8 A P] {{name CA resname CA resid 99 chain A segname P}} \
    {{name CA resname ALA resid 1 chain A segname P altloc B}}]]
testkit same chain_pieces_not_calcium [lmap p [${C}::pieces $m] {dict get $p count}] {8}

if {$invmd} {
    testkit same chain_no_selection_left [atomselect list] ""
    foreach m [molinfo list] { mol delete $m }
} else {
    testkit same chain_no_selection_left [vmdkit stubs selections] ""
    vmdkit stubs remove
}
testkit done -min 18
