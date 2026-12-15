# T1 · a chain read from VMD (lib/source.tcl): its residues in order with
# their structure, the file it came from, its frames fitted, and the stage's
# placement; ligands left out; what cannot be raced refused; VMD left as
# found.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::sandbox
package require racetrack::source
package require racetrack::features
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin source
set R ::racetrack::source
set data [file join $::plugintest::root tests data]

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set got ""
sandbox check "source_kept: reading leaves VMD as found" { set got [${R}::residues_of $ubq ""] }
set res [dict get $got residues]
testkit same "source_1ubq: 76 residues" [llength $res] 76
testkit same "source_1ubq: in order" [lmap r [lrange $res 0 2] {dict get $r num}] {1 2 3}
testkit check "source_1ubq: helices and strands" {"HELIX" in [lmap r $res {dict get $r ss}] && "SHEET" in [lmap r $res {dict get $r ss}]}
testkit same "source_1ubq: one frame, its file" [list [dict get $got frames] [dict get $got file]] {1 1UBQ.pdb}
testkit same "source_1ubq: the residue's keys" [lsort [dict keys [lindex $res 0]]] {b index ins name num ss xyz}
testkit same "source_1ubq: placement" [llength [dict get $got placement]] 4
testkit check "source_1ubq: a label" {[string match "$ubq:*" [dict get $got label]]}

# 1UBQ with a free glutamate written in its chain, far away
set lig [file join $::plugintest::out 1UBQ_GLU.pdb]
set ch [open [file join $data 1UBQ.pdb]]; set text [read $ch]; close $ch
set lines [lsearch -all -inline -regexp [split $text \n] {^(ATOM|HETATM)}]
lappend lines "HETATM 9001  N   GLU A 101      60.000  60.000  60.000  1.00 20.00           N"
lappend lines "HETATM 9002  CA  GLU A 101      61.400  60.000  60.000  1.00 20.00           C"
lappend lines "HETATM 9003  C   GLU A 101      62.000  61.300  60.000  1.00 20.00           C"
lappend lines "HETATM 9004  O   GLU A 101      62.000  62.300  60.700  1.00 20.00           O"
lappend lines END
set ch [open $lig w]; puts $ch [join $lines \n]; close $ch
set g [mol new $lig waitfor all]
testkit same "source_ligand: a ligand in the chain is not raced" [llength [dict get [${R}::residues_of $g ""] residues]] 76
mol delete $g

# refusals
set aoi [mol new [file join $data 1AOI.pdb] waitfor all]
set dna ""
foreach p [::racetrack::fp::chain::pieces $aoi] { if {[dict get $p isNucleic]} { set dna [dict get $p label]; break } }
testkit check "source_refusals: 1AOI has a nucleic piece ($dna)" {$dna ne ""}
testkit err "source_refusals: a nucleic piece" { ${R}::residues_of $aoi $dna } "*proteins only*" {RACETRACK VALUE*}
testkit err "source_refusals: a piece not there" { ${R}::residues_of $aoi "chain Q" } "*not a piece*" {RACETRACK VALUE*}
testkit same "source_refusals: the first protein piece by default" [dict get [${R}::residues_of $aoi ""] isNucleic] 0
mol delete $aoi
set six [atomselect $ubq "resid 1 to 6"]
set small [mol fromsels [list $six]]
$six delete
testkit err "source_refusals: under 8 residues" { ${R}::residues_of $small "" } "*8 residues*" {RACETRACK VALUE*}
mol delete $small
set empty [mol new atoms 10]
testkit err "source_refusals: no coordinates" { ${R}::residues_of $empty "" } "*no coordinates*" {RACETRACK VALUE*}
mol delete $empty

# frames, fitted to the first
set traj [mol new [file join $data 1UBQ.pdb] waitfor all]
animate dup $traj
animate dup $traj
set ca10 [atomselect $traj "resid 10 and name CA" frame 2]
$ca10 moveby {2 0 0}
$ca10 delete
set got [${R}::residues_of $traj ""]
testkit same "source_frames: three frames" [dict get $got frames] 3
set fr [${R}::frames $traj [dict get $got residues]]
testkit same "source_frames: three frames of 76 positions" [list [llength $fr] [llength [lindex $fr 0]]] {3 76}
set rmsf [::racetrack::features::rmsf $fr]
testkit check "source_frames: the residue moved moves ([format %.2f [lindex $rmsf 9]] Å)" {[lindex $rmsf 9] > 0.5}
testkit check "source_frames: the others hardly ([format %.2f [lindex $rmsf 40]] Å)" {[lindex $rmsf 40] < 0.1}
mol delete $traj
mol delete $ubq
testkit done -min 18
