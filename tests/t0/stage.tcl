# T0 · the stage: a protein chain unfolded into a road (lib/stage.tcl), on
# FoldPark's six test structures. The road never comes back near itself,
# never turns tighter than 14 m, keeps its heading, takes the chain's
# structure (strands straight, helices weaving, loops bending the chain's
# way), and lies under the protein.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
package require racetrack::stage
testkit begin stage
set S ::racetrack::stage
set PI [expr {acos(-1)}]
proc deg {r} { expr {$r * 180 / acos(-1)} }

set STRUCTURES {1UBQ.pdb A 1MBN.pdb {} 1EMA.pdb A 1CLL.pdb {} 1AOI.pdb A 1UBQ_CA.pdb {}}
set stages [dict create]
foreach {f c} $STRUCTURES {
    set res($f) [rtest::residues $f $c]
    dict set stages $f [${S}::layout $res($f)]
}

# Samples more than 40 m apart along the road that stand within 9.6 m (the
# road's width and 3 m): a grid of 10 m cells, each sample against its
# neighbours' cells.
proc too_close {st} {
    set xs [dict get $st xs]; set ys [dict get $st ys]
    set cells [dict create]
    set i 0
    foreach x $xs y $ys { dict lappend cells "[expr {int(floor($x / 10))}],[expr {int(floor($y / 10))}]" $i; incr i }
    set bad 0
    set i 0
    foreach x $xs y $ys {
        set cx [expr {int(floor($x / 10))}]; set cy [expr {int(floor($y / 10))}]
        foreach dx {-1 0 1} {
            foreach dy {-1 0 1} {
                set k "[expr {$cx + $dx}],[expr {$cy + $dy}]"
                if {![dict exists $cells $k]} { continue }
                foreach j [dict get $cells $k] {
                    if {$j - $i > 40 && hypot([lindex $xs $j] - $x, [lindex $ys $j] - $y) < 9.6} { incr bad }
                }
            }
        }
        incr i
    }
    return $bad
}

dict for {f st} $stages {
    testkit same "stage_far_apart $f: no two points more than 40 m apart along the road within 9.6 m" [too_close $st] 0
    set kmax 0.0
    foreach k [dict get $st ks] { set kmax [expr {max($kmax, abs($k))}] }
    testkit check "stage_radius $f: the tightest turn at least 14 m (got [format %.1f [expr {$kmax > 0 ? 1 / $kmax : 1e9}]] m)" {$kmax <= 1 / 14.0}
    set bmax 0.0
    foreach h [dict get $st bths] { set bmax [expr {max($bmax, abs($h))}] }
    testkit check "stage_base_heading $f: the stage's heading within ±45° (got [format %.1f [deg $bmax]]°)" {[deg $bmax] <= 45.0 + 1e-6}
    set hmax 0.0
    foreach h [dict get $st ths] { set hmax [expr {max($hmax, abs($h))}] }
    testkit check "stage_heading $f: the road's heading within ±70° (got [format %.1f [deg $hmax]]°)" {[deg $hmax] <= 70.0}
    testkit same "stage_ends $f: the start line at 40 m" [dict get $st start] 40.0
    testkit near "stage_ends $f: the finish 80 m before the end" [dict get $st finish] [expr {[dict get $st length] - 80}] 1e-6
    set kinds [dict get $st kind]
    testkit same "stage_ends $f: the grid before the start" [lsort -unique [lrange $kinds 0 39]] grid
    testkit same "stage_ends $f: the run-off after the finish" [lsort -unique [lrange $kinds [expr {int(ceil([dict get $st finish])) + 1}] end]] runoff
    testkit same "stage_ends $f: one sample a metre" [llength [dict get $st xs]] [expr {int(floor([dict get $st length])) + 1}]
    testkit same "stage_ends $f: a residue centre each" [llength [dict get $st rs]] [llength $res($f)]
}

# Strands are straight: samples of SHEET residues away from another kind.
set st [dict get $stages 1UBQ.pdb]
set r1 $res(1UBQ.pdb)
set worst 0.0
set i 0
foreach k [dict get $st ks] r [dict get $st res] {
    if {$r > 0 && $r < [llength $r1] - 1} {
        set kinds [lmap q [list [expr {$r - 1}] $r [expr {$r + 1}]] {dict get [lindex $r1 $q] ss}]
        if {$kinds eq {SHEET SHEET SHEET}} { set worst [expr {max($worst, abs($k))}] }
    }
    incr i
}
testkit check "stage_strands_straight: under 1° of turn a residue in a strand (got [format %.2f [expr {[deg $worst] * 12}]]°)" {[deg $worst] * 12 < 1.0}

# A loop residue turns the way its dihedral turns, unless it was mirrored.
set mirrored [dict get $st notes mirrored_at]
set bths [dict get $st bths]
set wrong {}
set n [llength $r1]
for {set r 1} {$r < $n - 2} {incr r} {
    if {[dict get [lindex $r1 $r] ss] ne "LOOP" || $r in $mirrored} { continue }
    set q [lmap p [lrange $r1 [expr {$r - 1}] [expr {$r + 2}]] { lassign [dict get $p xyz] x y z; dict create x $x y $y z $z }]
    set dih [::racetrack::fp::chain::Dihedral {*}$q]
    set mine [lsearch -all -exact [dict get $st res] $r]
    set turned [expr {[lindex $bths [lindex $mine end]] - [lindex $bths [lindex $mine 0]]}]
    if {abs($turned) > 1e-6 && ($turned > 0) != ($dih > 0)} { lappend wrong $r }
}
testkit same "stage_loop_sign: a loop turns the way its dihedral turns, unless mirrored" $wrong {}
testkit check "stage_loop_sign: 1UBQ's loops turn (some heading changes)" {[llength [lsearch -all -not -exact [lmap a [lrange $bths 0 end-1] b [lrange $bths 1 end] {expr {$a == $b}}] 1]] > 50}

# A helix weaves: its longest helix in 1MBN, from its base line.
set st [dict get $stages 1MBN.pdb]
set rm $res(1MBN.pdb)
set best {}; set run {}
set i 0
foreach r $rm {
    if {[dict get $r ss] eq "HELIX"} { lappend run $i } else { if {[llength $run] > [llength $best]} { set best $run }; set run {} }
    incr i
}
if {[llength $run] > [llength $best]} { set best $run }
set first [lindex $best 0]; set last [lindex $best end]
set L [expr {12.0 * [llength $best]}]
set nw [expr {max(1, round($L / 43.2))}]
set lambda [expr {$L / $nw}]
set a [expr {min(3.0, $lambda ** 2 / 592.0)}]
set idx {}
set i 0
foreach r [dict get $st res] { if {$r >= $first && $r <= $last} { lappend idx $i }; incr i }
set i0 [lindex $idx 0]
set h0 [lindex [dict get $st bths] $i0]
set x0 [lindex [dict get $st xs] $i0]; set y0 [lindex [dict get $st ys] $i0]
set off [lmap i $idx { expr {-sin($h0) * ([lindex [dict get $st xs] $i] - $x0) + cos($h0) * ([lindex [dict get $st ys] $i] - $y0)} }]
set lo [tcl::mathfunc::min {*}$off]; set hi [tcl::mathfunc::max {*}$off]
testkit near "stage_helix_weave: 1MBN's longest helix weaves 2a across ($L m, a [format %.2f $a])" [expr {$hi - $lo}] [expr {2 * $a}] 0.3
set peaks 0
for {set k 1} {$k < [llength $off] - 1} {incr k} {
    if {[lindex $off $k] > [lindex $off $k-1] && [lindex $off $k] >= [lindex $off $k+1] && [lindex $off $k] > $lo + $a} { incr peaks }
}
testkit same "stage_helix_weave: one weave every 3.6 residues" $peaks $nw

# Placement: the stage's plane under the protein.
set xyzs [lmap r $res(1UBQ.pdb) {dict get $r xyz}]
set pl [${S}::placement $xyzs]
lassign $pl origin ex ey ez
proc var_along {xyzs axis} {
    set m 0.0; set n [llength $xyzs]
    set ps [lmap p $xyzs { ::racetrack::fp::vec::dot $p $axis }]
    foreach p $ps { set m [expr {$m + $p / $n}] }
    set v 0.0
    foreach p $ps { set v [expr {$v + ($p - $m) ** 2}] }
    return $v
}
testkit check "stage_placement: up is the smallest axis" {[var_along $xyzs $ez] <= [var_along $xyzs $ey] && [var_along $xyzs $ey] <= [var_along $xyzs $ex]}
testkit near "stage_placement: right-handed (ex × ey = ez)" [::racetrack::fp::vec::dot [::racetrack::fp::vec::cross $ex $ey] $ez] 1.0 1e-9
set c {0 0 0}
foreach p $xyzs { set c [::racetrack::fp::vec::add $c [::racetrack::fp::vec::mul $p [expr {1.0 / [llength $xyzs]}]]] }
lassign [${S}::plane $pl $c] u v w
testkit near "stage_placement: the centre above the start line (u)" $u 40.0 0.01
testkit near "stage_placement: the centre above the start line (v)" $v 0.0 0.01
set wmin 1e9
foreach p $xyzs { set wmin [expr {min($wmin, [lindex [${S}::plane $pl $p] 2])}] }
testkit near "stage_placement: the lowest atom 10 Å above the road" $wmin [expr {10 * 1.65}] 1e-6
testkit near "stage_placement: to_world inverts plane" [::racetrack::fp::vec::dist [${S}::to_world $pl [${S}::plane $pl [lindex $xyzs 5]]] [lindex $xyzs 5]] 0.0 1e-9

# at: interpolated, clamped.
set st [dict get $stages 1UBQ.pdb]
set at [${S}::at $st 10.5]
testkit near "at: interpolated x on the grid" [dict get $at x] 10.5 1e-6
testkit same "at: the kind" [dict get $at kind] grid
testkit near "at: clamped below" [dict get [${S}::at $st -5] x] 0.0 1e-9
testkit same "at: clamped above" [dict get [${S}::at $st 1e9] kind] runoff
testkit done -min 75
