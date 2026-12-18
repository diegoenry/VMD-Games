# T0 · the tests' residues, read from a PDB file without VMD
# (tests/residues.tcl), the form every stage test starts from.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
testkit begin residues

set u [rtest::residues 1UBQ.pdb A]
testkit same "1UBQ: 76 residues" [llength $u] 76
testkit same "1UBQ: the first is MET 1" [list [dict get [lindex $u 0] name] [dict get [lindex $u 0] num]] {MET 1}
testkit same "1UBQ: numbered 1..76" [lmap r $u {dict get $r num}] [lmap i [lrepeat 76 0] {incr k}]
testkit same "1UBQ: residues 23–34 a helix (HELIX record)" [lsort -unique [lmap r [lrange $u 22 33] {dict get $r ss}]] HELIX
testkit same "1UBQ: residue 2 in a strand (SHEET record)" [dict get [lindex $u 1] ss] SHEET
testkit check "1UBQ: each residue has its coordinates and B-factor" {[llength [dict get [lindex $u 0] xyz]] == 3 && [string is double -strict [dict get [lindex $u 0] b]]}
set ca [rtest::residues 1UBQ_CA.pdb]
testkit same "1UBQ_CA: 76 residues" [llength $ca] 76
testkit same "1UBQ_CA: structure from the geometry, each HELIX, SHEET or LOOP" [lsearch -all -inline -not -regexp [lmap r $ca {dict get $r ss}] {^(HELIX|SHEET|LOOP)$}] {}
set a [rtest::residues 1AOI.pdb A]
testkit check "1AOI chain A: proteins only" {[llength $a] > 50 && [llength [lsearch -all -not -regexp [lmap r $a {dict get $r name}] {^[A-Z]{3}$}]] == 0}
testkit done -min 9
