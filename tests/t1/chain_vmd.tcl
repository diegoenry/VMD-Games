# T1 · chains read from VMD 2.1a1 by the website's rules: the residues of
# every piece as the website's parser reads the same files (parsed.json),
# GFP's chromophore kept, calcium not taken for an α carbon, a CA-only model
# given the geometric secondary structure, and a read at another frame that
# leaves the user's secondary structure and representations as they were.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require vmdkit::sandbox
package require foldpark::chain
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin chain_vmd
set C ::foldpark::chain
set data [file join $::plugintest::root tests data]
set parsed [::fptest::json parsed.json]

proc residues_of {structure} {
    set out {}
    foreach c [dict get $structure chains] {
        lappend out [list [dict get $c id] [lmap r [dict get $c residues] {
            list [dict get $r resName] [dict get $r resSeq] [dict get $r iCode]
        }]]
    }
    return $out
}
proc coords_of {structure} {
    set out {}
    foreach c [dict get $structure chains] {
        foreach r [dict get $c residues] { lappend out [list [dict get $r x] [dict get $r y] [dict get $r z]] }
    }
    return $out
}

foreach pdb {1MBN 1UBQ 1EMA 1AOI 1CLL 1UBQ_CA} {
    set m [mol new [file join $data $pdb.pdb] waitfor all]
    set read ""
    sandbox check "chain_${pdb}_read_leaves_vmd" { set read [${C}::structure_of $m] }
    set want [dict get $parsed $pdb]
    testkit same chain_${pdb}_residues [residues_of $read] [residues_of $want]
    testkit near chain_${pdb}_coords [::fptest::maxdiff [coords_of $read] [coords_of $want]] 0 1e-3
    testkit same chain_${pdb}_nucleic [lmap c [dict get $read chains] {dict get $c isNucleic}] \
        [lmap c [dict get $want chains] {dict get $c isNucleic}]
    testkit near chain_${pdb}_center [::fptest::maxdiff [list [dict get $read center]] [list [dict get $want center]]] 0 1e-3
    set reads($pdb) $read
    mol delete $m
}

set cro {}
foreach r [dict get [lindex [dict get $reads(1EMA) chains] 0] residues] {
    if {[dict get $r resName] eq "CRO"} { lappend cro $r }
}
testkit same chain_1ema_cro [lmap r $cro {dict get $r resSeq}] {66}
set m [mol new [file join $data 1EMA.pdb] waitfor all]
set ca2 [atomselect $m "resname CRO and name CA2"]
set ca2xyz [lindex [$ca2 get {x y z}] 0]
$ca2 delete
mol delete $m
testkit near chain_1ema_cro_ca2 [::fptest::maxdiff [list [lmap k {x y z} {dict get [lindex $cro 0] $k}]] [list $ca2xyz]] 0 1e-6

set names {}
foreach c [dict get $reads(1CLL) chains] { foreach r [dict get $c residues] { lappend names [dict get $r resName] } }
testkit check chain_1cll_calcium {"CA" ni $names}
testkit same chain_1cll_count [llength $names] 144

set g [::fptest::json geometric_ss.json]
testkit same chain_1ubq_ca_geometric [lmap r [dict get [lindex [dict get $reads(1UBQ_CA) chains] 0] residues] {dict get $r ss}] \
    [dict get $g 1UBQ_CA ss]
set ss1ubq [lmap r [dict get [lindex [dict get $reads(1UBQ) chains] 0] residues] {dict get $r ss}]
testkit check chain_1ubq_stride_helix {[llength [lsearch -all $ss1ubq HELIX]] >= 10}
testkit check chain_1ubq_stride_sheet {[llength [lsearch -all $ss1ubq SHEET]] >= 10}
testkit check chain_1aoi_dna {[lsort -unique [lmap r [dict get [lindex [dict get $reads(1AOI) chains] 0] residues] {dict get $r ss}]] eq "DNA"}
testkit same chain_1aoi_pieces [lmap p [${C}::pieces [set m [mol new [file join $data 1AOI.pdb] waitfor all]]] {dict get $p label}] \
    {{chain I} {chain J} {chain A} {chain B} {chain C} {chain D} {chain E} {chain F} {chain G} {chain H}}
mol delete $m

# another frame, moved 5 Å in x: read there, the user's structure and look kept
set m [mol new [file join $data 1UBQ.pdb] waitfor all]
mol modstyle 0 $m NewCartoon
animate dup $m
set all [atomselect $m all frame 1]
$all moveby {5 0 0}
$all delete
animate goto 0
set all [atomselect $m all]
# the user's own assignment: everything coil
$all set structure C
set structureBefore [$all get structure]
set lookBefore [vmdkit vmd look $m]
set frameBefore [molinfo $m get frame]
set read ""
sandbox check chain_frame_read_leaves_vmd { set read [${C}::structure_of $m -frame 1] }
set first [${C}::structure_of $m -frame 0]
set dx [lmap a [coords_of $read] b [coords_of $first] {expr {[lindex $a 0] - [lindex $b 0]}}]
testkit near chain_frame_and_ss_untouched_x [::fptest::maxdiff $dx [lrepeat [llength $dx] 5.0]] 0 1e-3
testkit same chain_frame_and_ss_untouched_structure [$all get structure] $structureBefore
testkit same chain_frame_and_ss_untouched_look [vmdkit vmd look $m] $lookBefore
testkit same chain_frame_and_ss_untouched_frame [molinfo $m get frame] $frameBefore
testkit check chain_frame_stride_used {"HELIX" in [lmap r [dict get [lindex [dict get $read chains] 0] residues] {dict get $r ss}]}
$all delete
mol delete $m

# STRIDE failing says nothing (mol ssrecalc keeps the old assignment, no
# error): the geometric rule is used, the user's assignment kept
set m [mol new [file join $data 1UBQ.pdb] waitfor all]
set all [atomselect $m all]
$all set structure C
set had [info exists ::env(STRIDE_BIN)]
if {$had} { set was $::env(STRIDE_BIN) }
set ::env(STRIDE_BIN) /nonexistent/stride
set read [${C}::structure_of $m]
if {$had} { set ::env(STRIDE_BIN) $was } else { unset ::env(STRIDE_BIN) }
set residues [dict get [lindex [dict get $read chains] 0] residues]
testkit same chain_stride_fails_geometric [lmap r $residues {dict get $r ss}] [${C}::geometric_ss $residues 0]
testkit same chain_stride_fails_structure_kept [lsort -unique [$all get structure]] C
$all delete
mol delete $m
testkit done -min 42
