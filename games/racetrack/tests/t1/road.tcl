# T1 · a circuit drawn in VMD: its parts and where they are, the flexible
# stretches swaying in molecules of their own, the pickups, the ghost, the ball
# on the protein, and VMD otherwise as it was.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack::circuit
package require racetrack::features
package require racetrack::source
package require racetrack::road
package require vmdkit::sandbox
testkit begin road
set C ::racetrack::circuit
set W ::racetrack::road
set data [file join $::plugintest::repo tests data]
proc owned {} { vmdkit vmd owned_all -host RaceTrack }
proc parts {m} { lsort [lmap d [vmdkit vmd drawn -host RaceTrack] { if {[lindex $d 1] != $m} continue; lindex $d 0 }] }
proc shapes {m} { lmap i [graphics $m list] { graphics $m info $i } }
# The circuit of a molecule's first chain, and what draw takes.
proc made {m {color ss}} {
    set src [::racetrack::source::residues_of $m ""]
    set residues [dict get $src residues]
    set f [::racetrack::features::flex [lmap r $residues {dict get $r b}] bfactor]
    set c [::racetrack::circuit::build $residues $f]
    dict create c $c pl [::racetrack::circuit::placement $c $residues] residues $residues \
        opts [dict create color $color f $f residues $residues]
}

set mbn [mol new [file join $data 1CLL.pdb] waitfor all]
set ema [mol new [file join $data 1EMA.pdb] waitfor all]
mol top $mbn
set views [vmdkit vmd views [list $mbn $ema]]
set M [made $mbn]
set c [dict get $M c]; set pl [dict get $M pl]
set road ""
vmdkit sandbox check "road_parts: only RaceTrack's molecules are new" {
    set road [${W}::paint $c $pl "0:chain A" $mbn [dict get $M opts]]
} -changes {molecules}
testkit same "road_parts: 1CLL, loops and no jump" [parts $road] {asphalt bands fence grass ground kerbs line loops start}
testkit same "road_parts: the top molecule kept" [molinfo top] $mbn
testkit same "road_parts: the views kept" [vmdkit vmd views [list $mbn $ema]] $views
testkit same "road_parts: the road in the protein's view" [dict get [vmdkit vmd views [list $road]] $road] [dict get $views $mbn]

# where things are: each corner of the asphalt is on the circuit
proc corners {m} { concat {*}[lmap s [shapes $m] { if {[lindex $s 0] ne "trinorm"} continue; lrange $s 1 3 }] }
proc nearest {points p} {
    set best 1e9
    foreach q $points { set best [expr {min($best, [::foldpark::vec::dist2 $p $q])}] }
    expr {sqrt($best)}
}
set all [corners $road]
set want {}
foreach s {10 731 1500} { foreach d {-2.5 2.5} { lappend want [${C}::to_world $pl [${C}::on $c $s $d]] } }
set loop [lindex [dict get $c stands] 0]
foreach d {-2.5 2.5} { lappend want [${C}::to_world $pl [${C}::on $c [lindex $loop 1] $d [expr {acos(-1)}]]] }
set far 0.0
foreach p $want { set far [expr {max($far, [nearest $all $p])}] }
testkit check "road_where: the asphalt's edges on the circuit, at the top of a loop too (within [format %.3f $far] Å)" {$far < 0.65}

# VMD lights a triangle only on the side its corners wind anticlockwise round: one
# wound against its own normals is black. How many of each molecule's are.
proc black {m} {
    set out 0; set all 0
    foreach s [shapes $m] {
        if {[lindex $s 0] ne "trinorm"} continue
        lassign $s - a b c n1 n2 n3
        set wound [::foldpark::vec::cross [::foldpark::vec::sub $b $a] [::foldpark::vec::sub $c $a]]
        set mean [::foldpark::vec::add [::foldpark::vec::add $n1 $n2] $n3]
        incr all
        if {[::foldpark::vec::dot $wound $mean] < -1e-6} { incr out }
    }
    list $out [expr {$all > 0}]
}
testkit same "road_lit: 1CLL's road, no triangle wound against its normals" [black $road] {0 1}

# the flexible stretches: at rest in one molecule, those near the car in another
set rest [dict get [owned] racetrack/flex]; set live [dict get [owned] racetrack/sway]
testkit check "road_flex_only: drawn at rest" {[llength [graphics $rest list]] > 50 && [llength [graphics $live list]] == 0}
set runs [dict get $::racetrack::road::Laid runs]
lassign [lindex $runs 0] a b
set before [shapes $road]
set sway [::racetrack::features::sway [dict get $M opts f] 0.4 {} [dict get $::racetrack::road::Laid samples 0]]
${W}::sway_road $sway [expr {$a - 20}]
testkit same "road_lit: the soft road, at rest and swaying" [list [black $rest] [black $live]] {{0 1} {0 1}}
testkit same "road_flex_only: the road untouched" [shapes $road] $before
testkit check "road_flex_only: the stretch ahead sways" {[llength [graphics $live list]] > 10}
set was [shapes $live]
${W}::sway_road [::racetrack::features::sway [dict get $M opts f] 0.9 {} [dict get $::racetrack::road::Laid samples 0]] [expr {$a - 20}]
testkit check "road_flex_only: and moves" {[shapes $live] ne $was}
testkit same "road_flex_only: its ends stay on the road" \
    [list [lindex [dict get $::racetrack::road::Laid samples 0] 0 3] [lindex [dict get $::racetrack::road::Laid samples 0] end 3]] {0.0 0.0}
# near, by hand: asked twice a tick, its answer is kept, but only for the runs it was of
proc near_by_hand {s} {
    set n [dict get $::racetrack::road::Laid n]
    set s [expr {$s - $n * floor($s / double($n))}]
    set out {}
    set k -1
    foreach run [dict get $::racetrack::road::Laid runs] {
        incr k
        foreach lap [list [expr {-$n}] 0 $n] {
            if {[lindex $run 1] + $lap >= $s - 40 && [lindex $run 0] + $lap <= $s + 400} { lappend out $k; break }
        }
    }
    return $out
}
set ok 1
for {set s -50} {$s < 2 * [dict get $c n]} {incr s 37} {
    if {[${W}::near $s] ne [near_by_hand $s] || [${W}::near $s] ne [near_by_hand $s]} { set ok 0 }
}
testkit check "road_near: the runs from 40 m behind to 400 m ahead, on any lap, asked once or twice" {$ok}
testkit check "road_join: a stretch past the line is near from before it" {[llength $runs] > 1 && 0 in [${W}::near [expr {[dict get $c n] + $a - 20}]]}
testkit check "road_join: from 100 m before the line, the first metres of the next lap" \
    {[set ::racetrack::road::Laid [dict replace $::racetrack::road::Laid runs [concat [list {20 40}] [lrange $runs 1 end]]]] ne "" && 0 in [${W}::near [expr {[dict get $c n] - 100}]]}
testkit check "road_near: other runs, another answer for the same place" \
    {[${W}::near [expr {[dict get $c n] - 100}]] eq [near_by_hand [expr {[dict get $c n] - 100}]]}
dict set ::racetrack::road::Laid runs $runs
testkit same "road_near: and the first runs' again" [${W}::near [expr {[dict get $c n] - 100}]] [near_by_hand [expr {[dict get $c n] - 100}]]

# a strip's corners are the stations' points, its normals their ups (down, lit from below)
set a [${W}::Station $pl [${C}::frame_at $c 100]]; set b [${W}::Station $pl [${C}::frame_at $c 101]]
set S $::racetrack::circuit::SCALE
proc lit {st side} { format "%.4f %.4f %.4f" {*}[lmap u [lrange $st 6 8] { expr {$side * $::racetrack::circuit::SCALE * $u} }] }
testkit same "road_strip: lit from above" [${W}::Strip $a $b -2.5 3.3 0.06] \
    [list [list trinorm [${W}::Pt $a -2.5 0.06] [${W}::Pt $b -2.5 0.06] [${W}::Pt $b 3.3 0.06] [lit $a 1] [lit $b 1] [lit $b 1]] \
        [list trinorm [${W}::Pt $a -2.5 0.06] [${W}::Pt $b 3.3 0.06] [${W}::Pt $a 3.3 0.06] [lit $a 1] [lit $b 1] [lit $a 1]]]
testkit same "road_strip: lit from below" [${W}::Strip $a $b -3.7 3.7 -0.35 -1] \
    [list [list trinorm [${W}::Pt $a -3.7 -0.35] [${W}::Pt $a 3.7 -0.35] [${W}::Pt $b 3.7 -0.35] [lit $a -1] [lit $a -1] [lit $b -1]] \
        [list trinorm [${W}::Pt $a -3.7 -0.35] [${W}::Pt $b 3.7 -0.35] [${W}::Pt $b -3.7 -0.35] [lit $a -1] [lit $b -1] [lit $b -1]]]

# the pickups
set p [${W}::pickups_shown $c {}]
set n [llength [dict get $c pickups]]
testkit same "road_pickups: one each" [llength [lsearch -all -glob [parts $p] p*]] $n
${W}::pickups_shown $c {3}
testkit same "road_pickups: a taken one gone" [list [llength [parts $p]] [expr {"p3" in [parts $p]}]] [list [expr {$n - 1}] 0]
${W}::pickups_shown $c {}
testkit same "road_pickups: there again" [llength [parts $p]] $n

# the ghost and the car
${W}::car comet
${W}::ghost comet
set pose [${C}::frame_at $c 100]
proc framed {pl f} {
    lassign $f pos fw up left
    dict create position [::racetrack::circuit::to_world $pl $pos] right [::foldpark::vec::mul [::racetrack::circuit::direction $pl $left] -1] \
        up [::racetrack::circuit::direction $pl $up] forward [::racetrack::circuit::direction $pl $fw]
}
${W}::seat_at car [framed $pl $pose] [expr {1 / 1.65}]
${W}::seat_at ghost [framed $pl [${C}::frame_at $c 110]] [expr {1 / 1.65}]
testkit same "road_ghost: both shown" [lmap k {car ghost} {molinfo [dict get [owned] racetrack/$k] get drawn}] {1 1}
# (the road's view given, as the race gives the one it has just set, or read)
set seated [lmap k {car ghost} {molinfo [dict get [owned] racetrack/$k] get {center_matrix rotate_matrix scale_matrix global_matrix}}]
${W}::seat_at car [framed $pl $pose] [expr {1 / 1.65}] [${W}::road_view]
${W}::seat_at ghost [framed $pl [${C}::frame_at $c 110]] [expr {1 / 1.65}] [dict get [vmdkit vmd views [list $road]] $road]
testkit same "road_ghost: seated by the road's view given as by the one read" \
    [lmap k {car ghost} {molinfo [dict get [owned] racetrack/$k] get {center_matrix rotate_matrix scale_matrix global_matrix}}] $seated
testkit check "road_ghost: see-through" {[lsearch [material list] Transparent] in [lmap s [shapes [dict get [owned] racetrack/ghost]] { if {[lindex $s 0] ne "material"} continue; lindex $s 1 }]}

# the ball on the residue, in whatever frame VMD shows
animate dup frame now $mbn
set s [atomselect $mbn all frame 1]; $s moveby {5 0 0}; $s delete
set r [lindex [dict get $M residues] 40]
foreach frame {0 1} {
    animate goto $frame
    molinfo $mbn set frame $frame
    ${W}::marker $mbn [dict get $r index]
    set ball [lindex [lsearch -all -inline -index 0 [shapes [dict get [owned] racetrack/marker]] sphere] 0]
    set s [atomselect $mbn "index [dict get $r index]" frame $frame]; set at [lindex [$s get {x y z}] 0]; $s delete
    testkit near "road_marker: on the α carbon, frame $frame" [::foldpark::vec::dist [lindex $ball 1] $at] 0 1e-2
}
set id [graphics [dict get [owned] racetrack/marker] list]
# its molecules are found once, and again when one is no longer there
set g [${W}::mol_of ghost]
mol delete $g
testkit same "road_mol_of: a molecule deleted by hand is no longer its" [list [${W}::mol_of ghost] [${W}::mol_of car]] [list "" [dict get [owned] racetrack/car]]
${W}::ghost comet
testkit check "road_mol_of: and the one made after it is" {[${W}::mol_of ghost] ni [list "" $g] && [${W}::mol_of ghost] eq [dict get [owned] racetrack/ghost]}
${W}::drive_only
testkit same "road_mol_of: none of a race's after it" [lmap k {car ghost pickups marker} { ${W}::mol_of $k }] {{} {} {} {}}
testkit same "road_drive_only: the road's molecules stay" [lsort [dict keys [owned]]] {racetrack/flex racetrack/road racetrack/sway}
testkit same "road_drive_only: the top and the views kept" [list [molinfo top] [vmdkit vmd views [list $mbn $ema]]] [list $mbn $views]

# another circuit in the same molecules; the colours of the flexibility
set E [made $ema flex]
set t0 [clock milliseconds]
set again [${W}::paint [dict get $E c] [dict get $E pl] "1:chain A" $ema [dict get $E opts]]
set ms [expr {[clock milliseconds] - $t0}]
testkit same "road_parts: the same molecule again" $again $road
testkit check "road_parts: 1EMA, jumps and no loop" {"jumps" in [parts $road] && "loops" ni [parts $road]}
testkit note "road_time: 1EMA ([dict get $E c n] m) drawn in $ms ms, [llength [graphics $road list]] objects"
testkit check "road_time: 2 s or less" {$ms <= 2000}
testkit same "road_lit: 1EMA's, with its jumps" [black $road] {0 1}
testkit same "road_near: the second road's runs" [${W}::near 100] [near_by_hand 100]
${W}::clear
testkit same "road_clear: nothing left" [list [owned] [lsort [molinfo list]]] [list {} [lsort [list $mbn $ema]]]
testkit same "road_clear: no molecule its, no soft road near" [list [${W}::mol_of road] [${W}::mol_of sway] [${W}::near 100]] {{} {} {}}
mol delete $mbn; mol delete $ema
testkit done -min 40
