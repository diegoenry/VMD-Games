# T1 · chromosomes in VMD: an NDB file opened as a molecule, its pieces, a
# bead molecule as the CNDB reader makes it, the frame shown, what is refused,
# and everything drawn at the model's size, in its compartments' colours.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require vmdkit::sandbox
package require foldpark
interp alias {} sandbox {} ::vmdkit::sandbox
testkit begin chromosome_vmd
set ::foldpark::player::Timer 0
set C ::foldpark::chromosome
set S ::foldpark::scene
set data [file join $::plugintest::repo tests data]
set scratch [file join $::plugintest::repo tests out chromosome_files]
file mkdir $scratch
proc put {file text} {
    set f [open [file join $::scratch $file] wb]
    puts -nonewline $f $text
    close $f
    return [file join $::scratch $file]
}
proc atoms {m sel fields} { set s [atomselect $m $sel]; set v [$s get $fields]; $s delete; return $v }

# --- opened ---------------------------------------------------------------------------
set other [mol new [file join $data 1UBQ.pdb] waitfor all]
set view [molinfo $other get {center_matrix rotate_matrix scale_matrix global_matrix}]
set m [foldpark open [file join $data synthetic_walk.ndb]]
testkit same open_name [lindex [molinfo $m get name] 0] synthetic_walk.ndb
testkit same open_top [molinfo top] $m
testkit same open_other_view [molinfo $other get {center_matrix rotate_matrix scale_matrix global_matrix}] $view
testkit same open_count [molinfo $m get {numatoms numframes}] {310 1}
set polymers [dict get [${C}::parse [::fptest::ndb synthetic_walk.ndb]] polymers]
set beads [lsearch -all -inline -not -exact [lindex $polymers 1] {}]
set want [lmap b [list [lindex $beads 0] [lindex $beads end]] {
    list [dict get $b type] [dict get $b type] CHR [dict get $b resSeq] chr1 [dict get $b startBp] [dict get $b endBp]
}]
testkit same open_atoms [lmap a [atoms $m "index 0 309" {name type resname resid segname beta occupancy}] {
    lassign $a n t r i s b o
    list $n $t $r $i $s [expr {entier($b)}] [expr {entier($o)}]
}] $want
testkit near open_places [::fptest::maxdiff [atoms $m all {x y z}] \
    [lmap b $beads { lmap k {x y z} { expr {10 * [dict get $b $k]} } }]] 0 1e-3
testkit same pieces_walk [lmap p [foldpark pieces $m] {list [dict get $p label] [dict get $p count] [dict get $p isChromosome]}] \
    {{{chr1 (1–200)} 200 1} {{chr1 (211–320)} 110 1}}
testkit same pieces_protein [lmap p [foldpark pieces $other] {dict get $p isChromosome}] 0

# the beads: in the rails' colours, small beside the track's gauge
set wrong {}
set shown 0
for {set i 0} {$i < [molinfo $m get numreps]} {incr i} {
    lassign [molinfo $m get [list "rep $i" "color $i" "selection $i"]] style colour sel
    incr shown [llength [atoms $m $sel index]]
    foreach type [lsort -unique [atoms $m $sel type]] {
        if {$colour ne "ColorID [colorinfo index [::foldpark::colors::vmd $type compartment]]"} { lappend wrong $type $colour }
    }
}
testkit same beads_in_the_rails_colours $wrong {}
testkit same beads_all_shown $shown 310
testkit check beads_small {[lindex [molinfo $m get "{rep 0}"] 0 0] eq "VDW" &&
    [lindex [molinfo $m get "{rep 0}"] 0 1] * [lindex [atoms $m "index 0" radius] 0] < 0.15 * [${C}::Median [${C}::Spacings $beads]] * 10}

# --- refused, with nothing left behind ------------------------------------------------
set n [llength [molinfo list]]
testkit err open_pdb_renamed {foldpark open [put renamed.ndb "ATOM      1  CA  ALA A   1       0.0     0.0     0.0\n"]} "renamed.ndb: no CHROM*" {FOLDPARK VALUE*}
testkit err open_empty {foldpark open [put empty.ndb ""]} "empty.ndb: no CHROM*" {FOLDPARK VALUE*}
testkit err open_three_beads {foldpark open [put three.ndb "CHROM 1 A1 X 1 0 0 0\nCHROM 2 A1 X 2 1 0 0\nCHROM 3 A1 X 3 2 0 0\n"]} "three.ndb: no four*" {FOLDPARK VALUE*}
testkit err open_missing {foldpark open [file join $scratch none.ndb]} "*none.ndb*" {FOLDPARK VALUE*}
testkit err open_cndb {foldpark open [put model.cndb "\x89HDF\r\n\x1a\n"]} "model.cndb: *HDF5*" {FOLDPARK VALUE*}
testkit same refused_no_molecule [llength [molinfo list]] $n

# --- exact base pairs, and a chain broken by TER --------------------------------------
set text ""
for {set k 1} {$k <= 10} {incr k} {
    append text "CHROM $k A1 22 $k $k [expr {$k % 2}] 0 [expr {248900001 + 50000 * ($k - 1)}] [expr {248900000 + 50000 * $k}]\n"
    if {$k == 5} { append text "TER\n" }
}
set e [foldpark open [put exact.ndb $text]]
set s [${C}::structure_of $e]
testkit same exact_bp [dict get [lindex [dict get [lindex [dict get $s chains] 0] residues] 0] startBp] 248900001
testkit same ter_breaks [lmap p [foldpark pieces $e] {dict get $p label}] {{chr22 (1–5)} {chr22 (6–10)}}
mol delete $e

# --- as the CNDB reader makes it; two frames --------------------------------------------
set atoms {}
set f1 {}
set f2 {}
for {set k 1} {$k <= 10} {incr k} {
    lappend atoms [list name BEAD type "" resname CHR resid $k chain A segname replica]
    lappend f1 [list [expr {10.0 * $k}] [expr {5.0 * ($k % 3)}] 0.0]
    lappend f2 [list [expr {20.0 * $k}] 0.0 [expr {30.0 * ($k % 2)}]]
}
set r [sandbox new_molecule [list name reader atoms $atoms frames [list $f1 $f2]]]
testkit same reader_pieces [lmap p [foldpark pieces $r] {list [dict get $p label] [dict get $p count]}] {{chromosome 10}}
molinfo $r set frame 1
set t [foldpark build -mol $r]
set track [::foldpark::player::track]
testkit same reader_compartments [lsort -unique [lmap b [dict get $track residues] {dict get $b resName}]] NA
testkit near frame_shown [::fptest::maxdiff [lmap b [dict get $track residues] {list [dict get $b x] [dict get $b y] [dict get $b z]}] $f2] 0 1e-4
testkit same reader_colour [dict get [foldpark status] color] compartment
testkit same reader_label [dict get [foldpark status] label] "Bead 1"
foldpark clear
mol delete $r

# --- built: the options not given suit what is ridden -----------------------------------
foldpark build -mol $m
testkit same smoothing_chromosome [dict get [::foldpark::player::track] smoothing] 0.9
foldpark build -mol $other
testkit same protein_after [list [dict get [foldpark status] color] [dict get [::foldpark::player::track] smoothing]] {ss 0.62}
set t [foldpark build -mol $m -piece "chr1 (211–320)"]
testkit same after_protein [list [dict get [foldpark status] color] [dict get [::foldpark::player::track] nRes]] {compartment 110}
testkit err wrong_colour {foldpark build -mol $m -color hydro} "foldpark build: *compartment, rainbow" {FOLDPARK VALUE*}
testkit err wrong_recolour {foldpark color ss} "*compartment, rainbow" {FOLDPARK VALUE*}
testkit same wrong_colour_keeps [list [lindex [molinfo $t get name] 0] [dict get [::foldpark::player::track] nRes]] \
    [list "FoldPark track synthetic_walk.ndb:chr1 (211–320)" 110]
set map [foldpark contacts]
testkit near contacts_cutoff [expr {[dict get $map cutoff] * [dict get [::foldpark::player::track] scale]}] 7.6 0.4
testkit err compartment_protein {foldpark build -mol $other -color compartment} "*ss, rainbow, hydro, bfactor" {FOLDPARK VALUE*}

# --- drawn at its size ----------------------------------------------------------------
# what is drawn of the ride on m now, each length in the model's own Å
proc sizes {m} {
    foldpark scenery day
    foldpark pillars on
    set t [foldpark build -mol $m]
    set r [${::S}::rails_mol]
    lassign [atoms $r "name CA and resid 1 and user2 0 1" {x y z}] a b
    set out [dict create stands [molinfo $r get numatoms] gauge [vecdist $a $b]]
    dict set out tube [lindex [molinfo $r get "{rep 0}"] 0 1]
    set ties {}
    foreach id [graphics $t list] {
        set g [graphics $t info $id]
        if {[lindex $g 0] eq "cylinder"} { lappend ties [lindex $g [expr {[lsearch $g radius] + 1}]] }
    }
    dict set out tie [lindex $ties 0]
    dict set out pillar [lindex $ties end]
    foldpark camera chase
    foldpark ride
    ::foldpark::player::tick 0.03
    dict set out zoom [lindex [molinfo $m get scale_matrix] 0 0 0]
    dict set out car [lindex [molinfo [vmdkit vmd owned foldpark/cart -host FoldPark] get scale_matrix] 0 0 0]
    dict set out clip [display get farclip]
    dict set out fog [display get cuedensity]
    foldpark overview
    foldpark scenery off
    foldpark pillars off
    return $out
}
set one [sizes $m]
set all [atomselect $m all]
$all set {x y z} [lmap p [$all get {x y z}] { vecscale 25 $p }]
set big [sizes $m]
testkit same size_stands [dict get $big stands] [dict get $one stands]
foreach k {gauge tube tie pillar} {
    testkit near size_$k [expr {double([dict get $big $k]) / [dict get $one $k]}] 25 0.1
}
testkit near size_zoom [expr {[dict get $one zoom] / [dict get $big zoom]}] 25 0.01
foreach k {car clip fog} { testkit near size_$k [expr {double([dict get $big $k]) / [dict get $one $k]}] 1 0.001 }
testkit near size_gauge_itself [dict get $one gauge] [expr {1.04 * [::foldpark::track::unit [::foldpark::player::track]] / 25}] 0.01
$all set {x y z} [lmap p [$all get {x y z}] { vecscale 0.04 $p }]
$all delete

# --- the compartments' colours --------------------------------------------------------
proc reps {r} {
    set out {}
    for {set i 0} {$i < [molinfo $r get numreps]} {incr i} {
        lappend out [list [molinfo $r get "{color $i}"] [molinfo $r get "{selection $i}"]]
    }
    return $out
}
set names [lmap c [colorinfo colors] {list $c [colorinfo rgb $c]}]
foldpark build -mol $m
set track [::foldpark::player::track]
set r [${S}::rails_mol]
set present [lsort -unique [lmap v [::foldpark::colors::values $track compartment] {::foldpark::colors::vmd $v compartment}]]
set used [lsort -unique [lmap p [reps $r] { colorinfo index [lindex $p 0 0 1] }]]
testkit same colours_used [lsort -integer $used] [lsort -integer [lmap c $present {colorinfo index $c}]]
testkit same colours_kept [lmap c [colorinfo colors] {list $c [colorinfo rgb $c]}] $names
# the left rail's stretches: the next begins where the last ended
set stretch ""
set gaps {}
foreach row [atoms $r "name CA and user2 0" {user x y z}] {
    set p [lrange $row 1 3]
    if {$stretch ne "" && [lindex $row 0] != $stretch} { lappend gaps [vecdist $p $last] }
    set stretch [lindex $row 0]
    set last $p
}
testkit check colours_no_gap {[llength $gaps] >= 3 && [lindex [lsort -real $gaps] end] < 0.05 * [::foldpark::track::unit $track]}
# a short chromosome's tubes are round, a long one's have six sides (VMD's time for a frame)
set sides [lindex [molinfo $r get "{rep 0}"] 0 2]
set long $::foldpark::scene::ROUND_LIMIT
set ::foldpark::scene::ROUND_LIMIT 100
foldpark color compartment
testkit same tube_sides [list $sides [lindex [molinfo $r get "{rep 0}"] 0 2]] {12 6}
set ::foldpark::scene::ROUND_LIMIT $long
foldpark color compartment
set mols [molinfo list]
foldpark color rainbow
testkit same recolour_rainbow [lindex [reps $r] 0 0] Beta
foldpark color compartment
testkit same recolour_back [list [molinfo list] [lsort -unique [lmap p [reps $r] { colorinfo index [lindex $p 0 0 1] }]]] [list $mols $used]

# --- ridden, toured, and left -----------------------------------------------------------
foldpark tour start
testkit same tour [dict get [foldpark status] tour active] 1
foldpark tour end
# opened during a ride: after it, in the view it has when opened with none,
# and its track with it; the ridden one back in its own
foldpark clear
proc view {mol} { molinfo $mol get {center_matrix rotate_matrix scale_matrix global_matrix} }
proc viewdiff {a b} { ::fptest::maxdiff [list [concat {*}[concat {*}[concat {*}$a]]]] [list [concat {*}[concat {*}[concat {*}$b]]]] }
set walk [file join $data synthetic_walk.ndb]
set x [foldpark open $walk]
set calm [view $x]
mol delete $x
set mine [view $other]
foldpark build -mol $other
foldpark ride
::foldpark::player::tick 0.03
set x [foldpark open $walk]
::foldpark::player::tick 0.03
set t [foldpark build -mol $x]
testkit near opened_riding_view [viewdiff [view $x] $calm] 0 1e-4
testkit near opened_riding_track_view [viewdiff [view $t] $calm] 0 1e-4
testkit near opened_riding_other_view [viewdiff [view $other] $mine] 0 1e-4
# the seat's frames are worked out with progress, before anything drawn changes
set ::order {}
proc ::fptest_seat {call args} { lappend ::order [lindex $args end] }
proc ::fptest_draw {args} { lappend ::order draw }
proc ::fptest_tick {done total} { lappend ::order tick }
trace add execution ::foldpark::ride::seat_frames {enter leave} ::fptest_seat
trace add execution ::foldpark::scene::draw_track enter ::fptest_draw
::foldpark::Build [vmdkit spec values $::foldpark::BUILD [list -mol $x]] ::fptest_tick
trace remove execution ::foldpark::ride::seat_frames {enter leave} ::fptest_seat
trace remove execution ::foldpark::scene::draw_track enter ::fptest_draw
set from [lsearch $::order enter]
testkit same seat_before_drawing [list [llength [lsearch -all $::order enter]] [expr {"tick" in [lrange $::order $from [lsearch $::order leave]]}] \
    [expr {[lsearch $::order leave] < [lsearch $::order draw]}]] {1 1 1}
foldpark clear
mol delete $x
testkit same clear_keeps_the_model [expr {$m in [molinfo list]}] 1
testkit same clear_owned [vmdkit vmd owned_all -host FoldPark] ""
mol delete $m
mol delete $other
# compartments with odd names: every bead drawn
set odd [foldpark open [put odd.ndb [join [lmap {k t} {1 $ 2 $ 3 \\x 4 \\x 5 {"a"} 6 {"a"} 7 A$1 8 A$1} {
    format "CHROM %d %s X %d %d 0 0" $k $t $k $k }] \n]]]
set shown 0
for {set i 0} {$i < [molinfo $odd get numreps]} {incr i} { incr shown [llength [atoms $odd [molinfo $odd get "{selection $i}"] index]] }
testkit same odd_names_all_shown $shown 8
mol delete $odd

# VMD failing after the molecule is made: no molecule left behind
set n [molinfo list]
rename ::foldpark::colors::vmd ::fptest_vmd
proc ::foldpark::colors::vmd {args} { error "made to fail" }
testkit err open_fails_late {foldpark open [file join $data synthetic_walk.ndb]} "made to fail" *
rename ::foldpark::colors::vmd {}
rename ::fptest_vmd ::foldpark::colors::vmd
testkit same open_fails_late_nothing_left [molinfo list] $n

testkit done -min 56
