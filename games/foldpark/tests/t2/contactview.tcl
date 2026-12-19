# T2 · the contact map window (tclsh with Tk, VMDKit's stubs standing in for
# VMD; and VMD 2.1a1 with a window, on 1UBQ): not there until asked for;
# "Computing contacts…" while the map's job runs; the map drawn as one
# photo; the line under it counting the current position's partners, or
# saying the lift is outside the structure; a click on a row seeking to that
# row's residue; closing it unticks the FoldPark window's check. Never
# update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-contactview-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
package require foldpark
testkit begin contactview
set cw .foldpark_contacts
proc settle {{ms 120}} { ::plugintest::settle $ms }
proc line {} { set ::foldpark::contactview::S(v,line) }
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]

foldpark gui
settle 200
testkit same contactview_hidden_by_default [winfo exists $cw] 0

if {!$::invmd} {
    # no track: the window says it waits for one
    set ::foldpark::gui::S(v,contactmap) 1
    ::foldpark::gui::ContactMap
    settle
    testkit same contactview_shown_from_the_check [winfo exists $cw] 1
    testkit same contactview_waiting [line] "Waiting for a structure…"
    foreach name {contactview_computing contactview_map_drawn contactview_line_counts contactview_line_one contactview_markers contactview_lift_line contactview_click_seeks contactview_chromosome contactview_chromosome_line contactview_no_distance} {
        testkit skip $name "needs VMD: a track is built from a molecule"
    }
    destroy $cw
    settle
    testkit same contactview_close_unticks $::foldpark::gui::S(v,contactmap) 0
    destroy .foldpark
    settle
    testkit same contactview_no_bgerror $::bgerrors ""
    testkit done -min 14
    return
}

set m [mol new [file join $::plugintest::repo tests data 1UBQ.pdb] waitfor all]
foldpark build -mol $m
set track [::foldpark::player::track]
set n [dict get $track nRes]
set xyz [::foldpark::contacts::coords [dict get $track residues]]
set sites [::foldpark::tour::sites $track]

set ::foldpark::gui::S(v,contactmap) 1
::foldpark::gui::ContactMap
testkit same contactview_shown_from_the_check [winfo exists $cw] 1
testkit same contactview_computing [line] "Computing contacts…"
for {set k 0} {$k < 100 && [vmdkit job running -host FoldPark] ne ""} {incr k} { settle 100 }
settle

# the map: one photo of the canvas's size, a filled bin in the ink
set map [::foldpark::contacts::map $xyz]
set B [dict get $map bins]
set occupied [dict get $map occupied]
set c $::foldpark::contactview::S(canvas)
set photo $::foldpark::contactview::S(photo)
set size [image width $photo]
set first [lsearch $occupied 1]
set bi [expr {$first / $B}]
set bj [expr {$first % $B}]
set ink [winfo rgb $c [dict get [vmdkit theme colors Fp] ink]]
set ink [lmap v $ink { expr {$v / 257} }]
set got [$photo get [expr {int(($bj + 0.5) * $size / $B)}] [expr {int(($bi + 0.5) * $size / $B)}]]
testkit same contactview_map_drawn [list $size [image height $photo] $got] [list 384 384 $ink]

# the line: the current position's partners counted
proc first_with {count} {
    global n xyz
    for {set k 0} {$k < $n} {incr k} {
        if {[llength [::foldpark::contacts::partners $xyz $k]] == $count} { return $k }
    }
    return -1
}
proc at {k} {
    foldpark seek [dict get $::sites $k u]
    settle
}
proc named {k} {
    set r [lindex [dict get $::track residues] $k]
    return "[dict get $r resName] [dict get $r resSeq][dict get $r iCode]"
}
set k3 [first_with 3]
at $k3
testkit same contactview_line_counts [line] "[named $k3] · 3 contacts"
set partners [::foldpark::contacts::partners $xyz $k3]
testkit same contactview_markers [list [llength [$c find withtag here]] [llength [$c find withtag partner]]] \
    [list 1 [expr {2 * [llength $partners]}]]
set k1 [first_with 1]
if {$k1 >= 0} {
    at $k1
    testkit same contactview_line_one [line] "[named $k1] · 1 contact"
} else {
    testkit skip contactview_line_one "1UBQ has no position with one partner"
}

# the lift: outside the structure
foreach meta [dict get $track sampleMeta] {
    if {[dict get $meta isLift]} { set liftU [dict get $meta u]; break }
}
foldpark seek [expr {($liftU + 1.0) / 2}]
settle
testkit same contactview_lift_line [line] "Scenic return · outside the structure"

# a click on row k: the cart at residue k
set k 20
event generate $c <ButtonPress-1> -x 10 -y [expr {int(($k + 0.5) * $size / $n)}]
settle
testkit near contactview_click_seeks [dict get [foldpark status] u] [dict get $sites $k u] 1e-9

# a chromosome: beads, within twice their median spacing, named by their base pairs
set g [foldpark open [file join $::plugintest::repo tests data synthetic_walk.ndb]]
foldpark build -mol $g
for {set k 0} {$k < 100 && [vmdkit job running -host FoldPark] ne ""} {incr k} { settle 100 }
settle
set pairs [dict get [foldpark contacts] pairs]
testkit same contactview_chromosome [lmap v {head rule scale} { set ::foldpark::contactview::S(v,$v) }] \
    [list "Model contacts" "Beads ≤ 2× the median bead step · each filled cell holds a contact" "Chr1 (1–200) · 1–2 beads/bin · $pairs contacts"]
set track [::foldpark::player::track]
set xyz [::foldpark::contacts::coords [dict get $track residues]]
set near [llength [::foldpark::contacts::partners $xyz 30 [::foldpark::contacts::cutoff $xyz 1]]]
foldpark seek [dict get [::foldpark::tour::sites $track] 30 u]
settle
testkit same contactview_chromosome_line [line] \
    "[::foldpark::chromosome::interval [lindex [dict get $track residues] 30]] · $near contact[expr {$near == 1 ? {} : {s}}]"
mol delete $g
# half the beads or more at one place: no distance to call a contact, said in the window
set f [open [file join $::plugintest::out heap.ndb] w]
foreach {k x} {1 0 2 5 3 5 4 5 5 5 6 5 7 5 8 9} { puts $f "CHROM $k A1 X $k $x 0 0" }
close $f
set g [foldpark open [file join $::plugintest::out heap.ndb]]
foldpark build -mol $g
settle 300
testkit check contactview_no_distance {[string match "*no distance to call a contact*" [line]]}
mol delete $g

# closed: the FoldPark window's check unticked
destroy $cw
settle
testkit same contactview_close_unticks $::foldpark::gui::S(v,contactmap) 0
destroy .foldpark
settle
foldpark clear
mol delete $m
testkit same contactview_no_bgerror $::bgerrors ""
testkit done -min 14
