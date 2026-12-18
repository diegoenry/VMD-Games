# T1 · the foldpark command in VMD 2.1a1: a ride built, ridden and left
# with VMD as it was but for the track's molecule; a molecule with nothing
# to ride refused in the words the spec gives; a piece chosen by its label.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require vmdkit::sandbox
package require foldpark
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin command
set ::foldpark::player::Timer 0
set data [file join $::plugintest::repo tests data]

set m [mol new [file join $data 1UBQ.pdb] waitfor all]
set t ""
sandbox check build_1ubq_end_to_end {
    set t [foldpark build -mol $m]
    foldpark ride
    for {set k 0} {$k < 30} {incr k} { ::foldpark::player::tick 0.05 }
    set riding [dict get [foldpark status] state]
    foldpark overview
    # (the cars' molecules made: VMD's news of them told at idle)
    after 150 {set ::waited 1}; vwait ::waited
} -changes {molecules traces}
# (the track still built, FoldPark hears VMD's molecules: deleting one ends the ride)
testkit same build_1ubq_riding $riding riding
testkit same build_1ubq_track_molecule [lindex [molinfo $t get name] 0] "FoldPark track 1UBQ.pdb:chain A"
testkit same build_1ubq_pieces [lmap p [foldpark pieces $m] {dict get $p label}] {{chain A}}
set map [foldpark contacts]
testkit same build_1ubq_contacts_bins [dict get $map bins] 76
foldpark color hydro
testkit same build_1ubq_status_built [dict get [foldpark status] state] built
foldpark tour start
testkit same build_1ubq_tour [dict get [foldpark status] tour active] 1
foldpark tour end
foldpark clear
testkit same build_1ubq_cleared [vmdkit vmd owned_all -host FoldPark] ""

set w [vmdkit sandbox new_molecule {name waters
    atoms {{name OH2 element O resname TIP3 resid 1} {name OH2 element O resname TIP3 resid 2} {name OH2 element O resname TIP3 resid 3}}
    frames {{{0 0 0} {3 0 0} {0 3 0}}}}]
set msg ""
sandbox check build_refuses_no_chain_vmd_as_found {
    catch {foldpark build -mol $w} msg opts
}
testkit same build_refuses_no_chain $msg \
    "waters: no protein or nucleic-acid chain with at least 8 residues. Chromosome rides are planned for a later version."
testkit same build_refuses_no_chain_code [lrange [dict get $opts -errorcode] 0 1] {FOLDPARK VALUE}
mol delete $w

set a [mol new [file join $data 1AOI.pdb] waitfor all]
set t [foldpark build -mol $a -piece "chain I"]
set track [::foldpark::player::track]
set ss [lsort -unique [lmap s [dict get $track sampleMeta] { if {[dict get $s isLift]} continue; dict get $s ss }]]
testkit same build_piece_by_label $ss DNA
testkit err build_piece_unknown {foldpark build -mol $a -piece "chain Z"} {*chain Z*} {FOLDPARK VALUE*}
foldpark clear
mol delete $a

# cruise: on, asked, off; anything else refused
testkit same command_cruise_on [foldpark cruise on] on
testkit same command_cruise_query [foldpark cruise] on
testkit same command_cruise_status [dict get [foldpark status] cruise] 1
testkit err command_cruise_refused {foldpark cruise maybe} *maybe* {FOLDPARK USAGE*}
testkit same command_cruise_off [foldpark cruise off] off

# scenery: off at first; chosen, asked; an unknown one refused; clear sets it off
testkit same command_scenery_default [foldpark scenery] off
testkit same command_scenery_day [foldpark scenery day] day
testkit same command_scenery_query [foldpark scenery] day
testkit err command_scenery_refused {foldpark scenery mars} *mars* {FOLDPARK VALUE*}
foldpark clear
testkit same command_scenery_cleared [foldpark scenery] off

# the central rail: built by default, left out with -spine 0
proc cylinders_of {t} { llength [lsearch -all -index 0 [lmap id [graphics $t list] { graphics $t info $id }] cylinder] }
set without [cylinders_of [foldpark build -mol $m -spine 0]]
set with [cylinders_of [foldpark build -mol $m]]
testkit check command_build_spine_default {$with > $without}
# FoldPark's own molecules (its rails' stand-in residues look like protein)
# are not a structure to ride
set rails [::foldpark::scene::rails_mol]
testkit err command_build_own_refused {foldpark build -mol $rails} "*FoldPark's own*" {FOLDPARK VALUE*}
testkit err command_pieces_own_refused {foldpark pieces $rails} "*FoldPark's own*" {FOLDPARK VALUE*}
# the build reports progress before it reads the chain (STRIDE takes
# seconds on a big molecule: the window's job shows that it has begun)
set ::order {}
proc ::fptest_progress {done total} { lappend ::order tick }
proc ::fptest_read {args} { lappend ::order read }
trace add execution ::foldpark::chain::structure_of enter ::fptest_read
::foldpark::Build [vmdkit spec values $::foldpark::BUILD [list -mol $m]] ::fptest_progress
trace remove execution ::foldpark::chain::structure_of enter ::fptest_read
testkit same command_build_ticks_before_reading [lrange $::order 0 1] {tick read}

# pillars: off at first; on, asked, in the status; anything else refused; off
testkit same command_pillars_default [foldpark pillars] off
testkit same command_pillars_on [foldpark pillars on] on
testkit same command_pillars_query [foldpark pillars] on
testkit same command_pillars_status [dict get [foldpark status] pillars] 1
testkit err command_pillars_refused {foldpark pillars maybe} *maybe* {FOLDPARK USAGE*}
testkit same command_pillars_off [foldpark pillars off] off
# the status says the scenery chosen and the sky shown
foldpark scenery night
testkit same command_status_scenery [lmap k {scenery sky} { dict get [foldpark status] $k }] {night flat}
foldpark scenery off
foldpark clear

# cart: comet at first; chosen, asked, in the status; an unknown one refused
testkit same command_cart_default [foldpark cart] comet
testkit same command_cart_orbit [foldpark cart orbit] orbit
testkit same command_cart_query [foldpark cart] orbit
testkit same command_cart_status [dict get [foldpark status] cart] orbit
testkit err command_cart_refused {foldpark cart bike} *bike* {FOLDPARK VALUE*}
# riding an open track: the second car waits at the start, then follows;
# another car mid-ride is drawn at once; a rebuild keeps the car; clear
# takes both car molecules and keeps the choice
foldpark build -mol $m -closed 0
foldpark camera chase
foldpark ride
::foldpark::player::tick 0.03
set lead [vmdkit vmd owned foldpark/cart -host FoldPark]
set second [vmdkit vmd owned foldpark/cart2 -host FoldPark]
testkit same command_cart_second_waits [list [molinfo $lead get drawn] [molinfo $second get drawn]] {1 0}
foldpark seek 0.5
testkit same command_cart_second_follows [molinfo $second get drawn] 1
set g [graphics $lead list]
foldpark cart nova
testkit check command_cart_changed_midride {[graphics $lead list] ne $g && [molinfo $lead get drawn]}
foldpark build -mol $m
testkit same command_cart_kept_across_builds [foldpark cart] nova
foldpark overview
foldpark clear
testkit same command_cart_clear_removes [vmdkit vmd owned_all -host FoldPark] ""
testkit same command_cart_kept_after_clear [foldpark cart] nova
foldpark cart comet
foldpark camera cockpit

# the input refused in FoldPark's words: a molecule with no coordinates (a
# PSF before its trajectory); a name with spaces found, an unknown one
# named by FoldPark's call; numbers that are not finite; a tour's stop and
# partner that are not a number and a yes or no
set empty [mol new atoms 4]
testkit err command_no_coordinates_pieces {foldpark pieces $empty} "foldpark pieces: *no coordinates*" {FOLDPARK VALUE*}
testkit err command_no_coordinates_build {foldpark build -mol $empty} "foldpark build: *no coordinates*" {FOLDPARK VALUE*}
mol delete $empty
set was [lindex [molinfo $m get name] 0]
mol rename $m "my protein"
testkit same command_name_with_spaces [lmap p [foldpark pieces "my protein"] {dict get $p label}] {{chain A}}
mol rename $m $was
testkit err command_name_unknown {foldpark pieces "no such"} {foldpark pieces: *no such*} {FOLDPARK VALUE*}
foldpark build -mol $m
foldpark tour start
foldpark tour end
set u0 [dict get [foldpark status] u]
foreach {name script} {
    seek_nan {foldpark seek NaN} seek_inf {foldpark seek Inf} seek_huge {foldpark seek 1e400}
    speed_nan {foldpark speed NaN}
} {
    testkit err command_${name}_refused $script * {FOLDPARK VALUE*}
}
testkit near command_seek_refused_kept [dict get [foldpark status] u] $u0 1e-9
testkit err command_tour_start_word {foldpark tour start abc} *abc* {FOLDPARK USAGE*}
testkit err command_tour_start_partner_word {foldpark tour start 1 abc} *abc* {FOLDPARK USAGE*}
foldpark clear
mol delete $m
testkit done -min 56
