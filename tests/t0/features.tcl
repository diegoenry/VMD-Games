# T0 · the stage's features (lib/features.tcl): flexibility from the
# B-factor, pLDDT or a trajectory, the flexible stretches and their sway, and
# the mutations typed by the player as gates.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
package require racetrack::stage
package require racetrack::features
testkit begin features
set F ::racetrack::features

# flex auto: the trajectory, else pLDDT for a predicted model's file, else B
testkit same "flex_auto: frames give the trajectory" [${F}::auto_source 5 x.pdb] trajectory
testkit same "flex_auto: AlphaFold DB's name" [${F}::auto_source 1 AF-P12345-F1-model_v4.pdb] plddt
testkit same "flex_auto: Boltz's name" [${F}::auto_source 1 fold_boltz_model_0.cif] plddt
testkit same "flex_auto: ColabFold's name" [${F}::auto_source 1 test_unrelaxed_rank_001_alphafold2_ptm_model_1_seed_000.pdb] plddt
testkit same "flex_auto: ESMFold, any case" [${F}::auto_source 1 ESMFold_out.pdb] plddt
testkit same "flex_auto: AlphaFold's ranked_" [${F}::auto_source 1 ranked_0.pdb] plddt
testkit same "flex_auto: a crystal structure" [${F}::auto_source 1 1UBQ.pdb] bfactor
testkit same "flex_auto: a name containing chai (the rule as written)" [${F}::auto_source 1 Chairs.pdb] plddt
testkit same "flex_auto: no file name" [${F}::auto_source 1 ""] bfactor

# normalised, then smoothed over 3
testkit same "flex_bfactor: (B − median) / (p90 − median), clipped" [${F}::normalise {10 10 10 10 30 50} bfactor] {0.0 0.0 0.0 0.0 0.5 1.0}
set f [${F}::flex {10 10 10 10 30 50} bfactor]
testkit near "flex_bfactor: smoothed over 3 (4th)" [lindex $f 3] [expr {0.5 / 3}] 1e-9
testkit near "flex_bfactor: smoothed over 3 (last, two values)" [lindex $f 5] 0.75 1e-9
testkit same "flex_equal: equal B-factors are not flexible" [${F}::flex {20 20 20 20} bfactor] {0.0 0.0 0.0 0.0}
testkit same "flex_equal: no stretches" [${F}::stretches [${F}::flex {20 20 20 20} bfactor]] {}
testkit same "flex_plddt: (80 − pLDDT) / 40, clipped" [${F}::normalise {90 80 60 40} plddt] {0.0 0.0 0.5 1.0}
testkit same "flex_trajectory: normalised as B" [${F}::normalise {1 1 1 1 3 5} trajectory] {0.0 0.0 0.0 0.0 0.5 1.0}
testkit same "flex_none: none" [${F}::flex {10 50 90} none] {0.0 0.0 0.0}
testkit err "flex: an unknown source" { ${F}::flex {1 2} wiggle } *wiggle* {RACETRACK VALUE*}
testkit same "flex_stretches: two or more residues at 0.4 or more" [${F}::stretches {0 .5 .5 0 .9 0 .4 .4 .4}] {{1 2} {6 8}}
testkit same "flex_stretches: one to the end" [${F}::stretches {0 .5 .5}] {{1 2}}
testkit near "grip: 1 − 0.6 f" [${F}::grip 0.5] 0.7 1e-12

# trajectories
testkit near "rmsf_known: 0 and 2 Å" [lindex [${F}::rmsf {{{0 0 0}} {{2 0 0}}}] 0] 1.0 1e-12
set d [${F}::displacements {{{0 0 0} {0 0 1}} {{0 0 2} {0 0 -9}}} {0 0 1}]
testkit near "displacements: along up from the mean, in m" [lindex $d 0 0] [expr {-1 * 1.65}] 1e-9
testkit near "displacements: clipped to ±2.5 m" [lindex $d 1 1] -2.5 1e-12

# sway: only the flexible stretches' samples
set u [rtest::residues 1UBQ.pdb A]
set st [::racetrack::stage::layout $u]
set f [lrepeat [llength $u] 0.0]
foreach r {9 10 11 12 13} { lset f $r 0.8 }
set sw [${F}::sway $st $f 0.5]
set outside {}
dict for {i h} $sw { if {[lindex [dict get $st res] $i] ni {9 10 11 12 13}} { lappend outside $i } }
testkit same "sway_only_stretches: no sample outside a stretch" $outside {}
testkit check "sway_only_stretches: the stretch's samples sway" {[dict size $sw] >= 4 * 12}
set amp 0.0
dict for {i h} $sw { set amp [expr {max($amp, abs($h))}] }
testkit check "sway_only_stretches: within 1.5 f" {$amp <= 1.5 * 0.8 + 1e-9 && $amp > 0.1}
testkit check "sway: it moves with time" {[${F}::sway $st $f 0.5] ne [${F}::sway $st $f 1.0]}
set nres [llength $u]
set disp [list [lrepeat $nres 0.0] [lrepeat $nres 1.0] [lrepeat $nres 2.0]]
set sw [${F}::sway $st $f [expr {1 / 8.0 + 0.01}] $disp]
testkit near "sway_trajectory: frame 1 at t = 1/8" [lindex [dict values $sw] 0] 1.0 1e-9
set sw [${F}::sway $st $f [expr {3 / 8.0 + 2 / 8.0 + 0.01}] $disp]
testkit near "sway_trajectory: the frames loop (frame 5 is 2)" [lindex [dict values $sw] 0] 2.0 1e-9

# mutations
set m [${F}::mutations "K48R, A28V" $u]
testkit same "mut_parse: two" [lmap x $m {dict get $x label}] {K48R A28V}
testkit same "mut_parse: their residues" [lmap x $m {dict get $x index}] {47 27}
testkit same "mut_parse: none" [${F}::mutations "  " $u] {}
testkit err "mut_refuse: not an amino acid" { ${F}::mutations X48R $u } "*X is not an amino acid*" {RACETRACK VALUE*}
testkit err "mut_refuse: the wild type differs" { ${F}::mutations A48R $u } "*48 is LYS (K), not A*" {RACETRACK VALUE*}
testkit err "mut_refuse: not in the chain" { ${F}::mutations K999R $u } "*999 is not in the chain*" {RACETRACK VALUE*}
testkit err "mut_refuse: twice" { ${F}::mutations "K48R K48A" $u } "*48 is given twice*" {RACETRACK VALUE*}
testkit err "mut_refuse: not a mutation" { ${F}::mutations "K48" $u } "*K48 is not a mutation like K48R*" {RACETRACK VALUE*}
testkit same "mut_lane: more hydrophobic, left" [dict get [lindex [${F}::mutations K48I $u] 0] lane] left
testkit same "mut_lane: more polar, right" [dict get [lindex [${F}::mutations I23K $u] 0] lane] right
testkit same "mut_lane: alike, centre" [dict get [lindex [${F}::mutations K48R $u] 0] lane] centre
testkit same "mut_lane: the lanes' offsets" [lmap x [${F}::mutations "K48I I23K K6R" $u] {dict get $x d}] {-2.2 2.2 0.0}
testkit same "mut_parse: lower case read" [dict get [lindex [${F}::mutations k48r $u] 0] label] K48R

# gates at their residues' places
set g [${F}::gates [${F}::mutations "K48R A28V" $u] $st]
testkit same "gates_at_residues: at the residue's centre" [lmap x $g {dict get $x s}] [list [lindex [dict get $st rs] 47] [lindex [dict get $st rs] 27]]
testkit same "gates_at_residues: on the road" [lmap x $g {lindex [dict get $st kind] [::racetrack::stage::Sample $st [dict get $x s]]}] {road road}
testkit same "gates: open" [lmap x $g {dict get $x state}] {open open}
# MD and modified names stand for their amino acid (HSD a histidine, MSE a methionine)
set md $u
set hi [lsearch -exact [lmap r $u {dict get $r num}] 68]
lset md $hi [dict replace [lindex $u $hi] name HSD]
set m1 [lindex [${F}::mutations H68A $md] 0]
set m0 [lindex [${F}::mutations H68A $u] 0]
testkit same "mutation_md_names: HSD is a histidine" [list [dict get $m1 label] [dict get $m1 lane]] [list H68A [dict get $m0 lane]]
set mi [lsearch -exact [lmap r $u {dict get $r num}] 1]
lset md $mi [dict replace [lindex $u $mi] name MSE]
testkit same "mutation_md_names: MSE is a methionine" [dict get [lindex [${F}::mutations M1K $md] 0] lane] [dict get [lindex [${F}::mutations M1K $u] 0] lane]
foreach {nm aa} {HSE H HSP H HID H HIE H HIP H CYX C ASH D GLH E LYN K} {
    lset md $hi [dict replace [lindex $u $hi] name $nm]
    testkit check "mutation_md_names: $nm" {![catch {${F}::mutations ${aa}68A $md}]}
}
testkit done -min 57
