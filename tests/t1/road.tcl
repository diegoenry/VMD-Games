# T1 · the stage drawn in VMD (lib/road.tcl) through racetrack build: one
# road molecule of RaceTrack's own, the user's top molecule and views kept,
# reused when built again; ramps at gaps; gates for the mutations, bad ones
# refused before anything is made; the flexible stretches redrawn alone;
# the car drawn once and seated; racetrack clear leaving VMD as found.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::sandbox
package require racetrack
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin road
set data [file join $::plugintest::root tests data]
proc owned {} { vmdkit vmd owned_all -host RaceTrack }
proc ids {m} { graphics $m list }

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set other [mol new [file join $data 1MBN.pdb] waitfor all]
mol top $ubq
set views [vmdkit vmd views [list $ubq $other]]
set road ""
sandbox check "road_build_one_molecule: only the road molecule is new" {
    set road [racetrack build -mol $ubq]
} -changes {molecules traces}
# (RaceTrack hears VMD's molecules once a stage is built: deleting the source ends it)
# (1UBQ's B-factors give it flexible stretches: they are drawn in two
# molecules of their own, at rest and swaying)
testkit same "road_build_one_molecule: RaceTrack's own" [dict keys [owned]] {racetrack/road racetrack/flex racetrack/sway}
testkit same "road_build_one_molecule: the road's" [dict get [owned] racetrack/road] $road
testkit same "road_build_one_molecule: named for the chain" [lindex [molinfo $road get name] 0] "RaceTrack road $ubq:chain A"
testkit same "road_build_one_molecule: the top molecule kept" [molinfo top] $ubq
testkit same "road_build_one_molecule: the views kept" [vmdkit vmd views [list $ubq $other]] $views
testkit same "road_build_one_molecule: the road in the source's view" [dict get [vmdkit vmd views [list $road]] $road] [dict get $views $ubq]
testkit check "road_build_one_molecule: drawn" {[llength [ids $road]] > 1000}
set keys [lsort -unique [lmap d [vmdkit vmd drawn -host RaceTrack] { if {[string match flex* [lindex $d 0]]} continue; lindex $d 0 }]]
testkit same "road_build: its parts (and a flex<k> a flexible stretch)" $keys {ends ground kerbs lanes markers ramps surface}
testkit same "road_rebuild_reuses: the same molecule" [racetrack build -mol $ubq] $road

# a gap: 1UBQ without residues 10–12
set gapped [mol fromsels [list [set s [atomselect $ubq "not resid 10 to 12"]]]]
$s delete
racetrack build -mol $gapped
set ramps [lsearch -inline -index 0 [vmdkit vmd drawn -host RaceTrack] ramps]
testkit check "road_gap_ramp: a ramp drawn" {[lindex $ramps 2] > 10}
testkit same "road_gap_ramp: one gap" [llength [dict get [racetrack::stage_built] stage gaps]] 1
mol delete $gapped

# mutations
racetrack build -mol $ubq -mutations "K48R I23K"
set keys [lsort -unique [lmap d [vmdkit vmd drawn -host RaceTrack] {lindex $d 0}]]
testkit check "road_gates: a gate a mutation" {"gate0" in $keys && "gate1" in $keys}
testkit same "road_gates: their lanes" [lmap g [dict get [racetrack::stage_built] gates] {dict get $g d}] {0.0 2.2}
racetrack clear
testkit err "road_gates: a bad mutation refused" { racetrack build -mol $ubq -mutations A48R } "*48 is LYS (K), not A*" {RACETRACK VALUE*}
testkit same "road_gates: nothing made when refused" [owned] {}

# flexibility: B-factors raised on residues 8–14
set flexy [mol new [file join $data 1UBQ.pdb] waitfor all]
set s [atomselect $flexy "resid 8 to 14"]
$s set beta 90
$s delete
racetrack build -mol $flexy
testkit same "road_flex: the B-factor read" [dict get [racetrack::stage_built] flex] bfactor
testkit check "road_flex: a flexible stretch" {[llength [dict get [racetrack::stage_built] stretches]] >= 1}
set r [::racetrack::road::road_mol]
set rest [dict get [owned] racetrack/flex]
set live [dict get [owned] racetrack/sway]
set nflex [llength [ids $rest]]
testkit same "road_redraw_flex_only: at the build, every stretch at rest" [llength [ids $live]] 0
set before [ids $r]
set st [racetrack::stage_built]
set sw [::racetrack::features::sway [dict get $st stage] [dict get $st f] 0.7]
::racetrack::road::redraw_flex $sw
testkit same "road_redraw_flex_only: the road untouched" [ids $r] $before
testkit same "road_redraw_flex_only: with no place, every stretch swaying" [list [llength [ids $rest]] [llength [ids $live]]] [list 1 $nflex]
testkit check "road_redraw_flex_only: some" {$nflex > 10}
# near the car only: the others at rest, every stretch drawn once
set ranges [dict get $::racetrack::road::Drawn ranges]
set first [lindex [dict get $ranges 0] 0]
set ks [::racetrack::road::near $first]
testkit check "road_near: the stretch under the car" {0 in $ks}
testkit check "road_near: not one 2 km ahead" {[llength [::racetrack::road::near [expr {$first + 2000}]]] == 0 || [::racetrack::road::near [expr {$first + 2000}]] ne $ks}
::racetrack::road::redraw_flex $sw $first
set n1 [list [llength [ids $rest]] [llength [ids $live]]]
testkit same "road_near: every stretch drawn once, at rest or swaying" [expr {[lindex $n1 0] - 1 + [lindex $n1 1]}] $nflex
set before [ids $rest]
::racetrack::road::redraw_flex $sw [expr {$first + 0.5}]
testkit same "road_near: the same stretches near, the ones at rest not redrawn" [ids $rest] $before
# the swaying stretch drawn from its kept edges: every corner where the
# full computation puts it
set D $::racetrack::road::Drawn
set sw [::racetrack::features::sway [dict get $st stage] [dict get $st f] 0.7]
set idx [dict get $D flex 0]
set fast [::racetrack::road::FlexItems [dict get $D bases 0] [dict get $D placement] $sw]
set full [::racetrack::road::SurfaceItems [dict get $D stage] [dict get $D placement] $idx [dict get $D mode] [dict get $D f] [dict get $D residues] $sw]
proc numbers {items} { set out {}; foreach it $items { foreach w [concat {*}[lrange $it 1 end]] { if {[string is double -strict $w]} { lappend out $w } } }; return $out }
set worst 0.0
foreach a [numbers $fast] b [numbers $full] { set worst [expr {max($worst, abs($a - $b))}] }
testkit same "road_flex_kept_edges: as many" [list [llength $fast] [llength [numbers $fast]]] [list [llength $full] [llength [numbers $full]]]
testkit check "road_flex_kept_edges: the same corners (within 0.002 Å)" {$worst <= 0.002}
testkit same "road_flex: -flex none" [dict get [racetrack::stage_built] flex] bfactor
racetrack build -mol $flexy -flex none -color flex
testkit same "road_flex: none, no stretch" [dict get [racetrack::stage_built] stretches] {}
mol delete $flexy

# the car
mol top $ubq
racetrack build -mol $ubq
set views [vmdkit vmd views [list $ubq $other]]
set car [::racetrack::road::car comet]
testkit check "road_car: its molecule, RaceTrack's" {[vmdkit vmd owned racetrack/car -host RaceTrack] eq $car}
set n [llength [ids $car]]
testkit check "road_car: drawn" {$n > 100}
testkit same "road_car: the same car is not redrawn" [list [::racetrack::road::car comet] [llength [ids $car]]] [list $car $n]
set pl [dict get [racetrack::stage_built] placement]
::racetrack::road::seat [dict create position [::racetrack::stage::to_world $pl {30 0 0}] right [lindex $pl 2] up [lindex $pl 3] forward [lindex $pl 1]] [expr {1 / 1.65}]
testkit same "road_car: seated and shown" [molinfo $car get drawn] 1
testkit same "road_car: the other views kept" [vmdkit vmd views [list $ubq $other]] $views
testkit same "road_car: the top kept" [molinfo top] $ubq

# clear
racetrack clear
testkit same "road_clear: nothing of RaceTrack's left" [owned] {}
sandbox check "road_clear: build then clear leaves VMD as found" {
    racetrack build -mol $ubq -mutations K48R
    ::racetrack::road::car pulse
    racetrack clear
}
testkit same "road_pieces" [lmap p [racetrack pieces $ubq] {dict get $p label}] {{chain A}}
testkit err "road_pieces: not of its own" { racetrack build -mol $ubq; racetrack pieces [::racetrack::road::road_mol] } "*RaceTrack's own*" {RACETRACK VALUE*}
racetrack clear
mol delete $ubq
mol delete $other
testkit done -min 30
