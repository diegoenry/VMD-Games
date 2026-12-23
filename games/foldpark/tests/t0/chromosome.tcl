# T0 · chromosome rides without VMD: the NDB text read, the track, the seat,
# the contacts, the stops and the colours, against what the website's code
# made of the same synthetic models (tests/fixtures/chrom_*.json).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::chromosome
package require foldpark::track
package require foldpark::ride
package require foldpark::contacts
package require foldpark::tour
package require foldpark::colors
testkit begin chromosome
set C ::foldpark::chromosome

testkit same cases [llength [::fptest::chromosomes]] 14
foreach c [::fptest::chromosomes] {
    set s [::fptest::chromosome $c]
    set ref [::fptest::json chrom_$c.json]
    testkit same ${c}_pieces [lmap h [dict get $s chains] {dict get $h id}] [lmap p [dict get $ref parsed] {dict get $p id}]
    testkit near ${c}_scale [expr {[dict get $s scale] / [dict get $ref scale]}] 1.0 1e-9
}
foreach c {walk_s90_c short_s90_c split_s90_c loop_s90_c} {
    set beads {}
    foreach h [dict get [::fptest::chromosome $c] chains] {
        lappend beads [lmap r [dict get $h residues] {list [dict get $r resSeq] [dict get $r resName] [dict get $r startBp] [dict get $r endBp]}]
    }
    testkit same ${c}_beads $beads [lmap p [dict get [::fptest::json chrom_$c.json] parsed] {dict get $p beads}]
}
set walkText [::fptest::ndb synthetic_walk.ndb]
testkit same title [dict get [${C}::parse $walkText] title] "FoldPark test walk"
testkit same types [lmap t {0 6 A1 {} B2} {${C}::compartment $t}] {A1 NA A1 NA B2}
testkit err malformed {${C}::parse "CHROM  1 A1 X\n" bad.ndb} "bad.ndb: line 1: *" {FOLDPARK VALUE*}
testkit err not_ndb {${C}::parse "ATOM      1  CA  ALA A   1\n" a.ndb} "a.ndb: no CHROM records*" {FOLDPARK VALUE*}
testkit err empty {${C}::parse "" e.ndb} "e.ndb: no CHROM records*" {FOLDPARK VALUE*}
set same {}
for {set k 1} {$k <= 5} {incr k} { lappend same [dict create resSeq $k type A1 x 1.0 y 1.0 z 1.0 startBp "" endBp ""] }
testkit err one_point {${C}::structure [list chr1 $same]} "*no track to ride*" {FOLDPARK VALUE*}
testkit same crlf [${C}::parse [string map {\n \r\n} $walkText]] [${C}::parse $walkText]
testkit same first_model_only [${C}::parse "$walkText\nMODEL 2\n$walkText"] [${C}::parse $walkText]
# TER, a coordinate that is no number, and a number skipped each break a chain
set line {CHROM %d A1 X %d %s 0 0}
set cut {}
foreach k {1 2 3 4 5 6 7 8 9 10 11 12} {
    set x $k
    if {$k == 5} { set x nan }
    append cut [format $line $k $k $x] \n
    if {$k == 8} { append cut "TER\n" }
}
testkit same breaks [lmap h [dict get [${C}::structure [dict get [${C}::parse $cut] polymers]] chains] {dict get $h id}] {{X (1–4)} {X (9–12)}}

# --- the track ----------------------------------------------------------------------------------
set T ::foldpark::track

# A case's track, built once.
proc track_of {c} {
    global tracks
    if {![info exists tracks($c)]} {
        set in [dict get [::fptest::json chrom_$c.json] input]
        set o [dict get $in options]
        set tracks($c) [::foldpark::track::build [::fptest::chromosome $c] [dict get $in chainId] \
            -smoothing [dict get $o smoothing] -loops [dict get $o helixLoopScale] -closed [dict get $o closeLoop]]
    }
    return $tracks($c)
}
# The largest angle in degrees between two lists of unit vectors.
proc maxangle {a b} {
    set worst 0.0
    foreach x $a y $b {
        set d [expr {min(1.0, max(-1.0, [::foldpark::vec::dot $x $y]))}]
        set worst [expr {max($worst, acos($d) * 180 / acos(-1))}]
    }
    return $worst
}
proc strided {list stride} {
    set out {}
    for {set i 0} {$i < [llength $list]} {incr i $stride} { lappend out [lindex $list $i] }
    return $out
}
foreach c [::fptest::chromosomes] {
    set ref [::fptest::json chrom_$c.json]
    set t [track_of $c]
    set r [dict get $ref track]
    set stride [dict get $r stride]
    testkit same ${c}_control_count [list [llength [dict get $t controlPoints]] [dict get $t nProteinCtrl]] \
        [list [dict get $ref control count] [dict get $ref control nProtein]]
    testkit near ${c}_control [::fptest::maxdiff [dict get $t controlPoints] [dict get $ref control points]] 0 1e-6
    testkit same ${c}_M [dict get $t M] [dict get $r M]
    testkit near ${c}_length [expr {[dict get $t totalLength] / [dict get $r totalLength]}] 1.0 1e-6
    testkit near ${c}_ds [expr {[dict get $t ds] / [dict get $r ds]}] 1.0 1e-6
    testkit near ${c}_native_end [dict get $t nativeEndU] [dict get $ref nativeEndU] 1e-9
    testkit near ${c}_points [::fptest::maxdiff [strided [dict get $t points] $stride] [dict get $r points]] 0 0.01
    testkit near ${c}_tangents [maxangle [strided [dict get $t tangents] $stride] [dict get $r tangents]] 0 0.5
    testkit near ${c}_normals [maxangle [strided [dict get $t normals] $stride] [dict get $r normals]] 0 0.5
    set meta [strided [dict get $t sampleMeta] $stride]
    testkit same ${c}_meta [lmap m $meta {list [dict get $m resIdx] [dict get $m isLift] [dict get $m ss]}] \
        [lmap m [dict get $r meta] {list [lindex $m 2] [lindex $m 3] [lindex $m 5]}]
    set bend [lmap a [strided [dict get $t bendSpeeds] $stride] b [dict get $r bendSpeeds] {expr {$a / $b}}]
    testkit near ${c}_bendSpeeds [::fptest::maxdiff $bend [lrepeat [llength $bend] 1.0]] 0 1e-6
    set worst 0.0
    set under {}
    foreach p [dict get $ref probes] {
        set s [${T}::sample $t [dict get $p u]]
        set worst [expr {max($worst, [::fptest::maxdiff \
            [list [dict get $s position] [dict get $s tangent] [dict get $s normal] [list [dict get $s resFloat]]] \
            [list [dict get $p position] [dict get $p tangent] [dict get $p normal] [list [dict get $p resFloat]]]])}]
        set m [dict get $s meta]
        lappend under [list [dict get $m resIdx] [dict get $m isLift] [dict get $m ss]]
    }
    testkit near ${c}_probes $worst 0 1e-6
    testkit same ${c}_probes_meta $under [lmap p [dict get $ref probes] {list [dict get $p resIdx] [dict get $p isLift] [dict get $p ss]}]
}
set t [track_of walk_s90_c]
set first [lindex [dict get $t residues] 0]
testkit near to_angstrom_first [::fptest::maxdiff [list [${T}::to_angstrom $t [lindex [dict get $t rawPoints] 0]]] \
    [list [list [dict get $first x] [dict get $first y] [dict get $first z]]]] 0 1e-9
testkit near unit [${T}::unit $t] [expr {1.0 / [dict get [::fptest::json chrom_walk_s90_c.json] scale]}] 1e-9
testkit same protein_unit [${T}::unit {scale 1.0}] 1.0
# --- the seat and the ride ----------------------------------------------------------------------
set R ::foldpark::ride
# The largest difference between two lists of quaternions, q and −q the same.
proc qdiff {a b} {
    set worst 0.0
    foreach p $a q $b {
        set plus [::fptest::maxdiff [list $p] [list $q]]
        set minus [::fptest::maxdiff [list $p] [list [lmap x $q {expr {-$x}}]]]
        set worst [expr {max($worst, min($plus, $minus))}]
    }
    return $worst
}
# A pose against the website's, its eye brought into the website's scaled space.
proc posediff {track pose want} {
    set s [dict get $track scale]
    dict set pose eye [lmap e [dict get $pose eye] c [dict get $track center] { expr {($e - $c) * $s} }]
    ::fptest::maxdiff [lmap k {eye right up back} {dict get $pose $k}] [lmap k {eye right up back} {dict get $want $k}]
}
proc ridden {track run mode} {
    set state {u 0}
    set end 0
    set trace {}
    for {set k 1} {$k <= [dict get $run steps]} {incr k} {
        set r [::foldpark::ride::step $track $state [dict get $run dt] [dict get $run speed] $mode]
        set state [dict get $r state]
        if {$k % 30 == 0} { lappend trace [list [dict get $state u] [dict get $state v]] }
        if {[dict get $r reachedEnd]} { set end 1; break }
    }
    list [expr {min($k, [dict get $run steps])}] $end [list {*}$trace [list [dict get $state u] [dict get $state v]]]
}
foreach c [::fptest::chromosomes] {
    set ref [::fptest::json chrom_$c.json]
    set t [track_of $c]
    set frames [${R}::seat_frames $t]
    set seat [dict get $ref seat]
    testkit near ${c}_seat_frames [qdiff [strided $frames [dict get $seat stride]] [dict get $seat quats]] 0 1e-6
    testkit near ${c}_seat_probes [qdiff [lmap p [dict get $seat probes] {${R}::seat_at $t $frames [dict get $p progress]}] \
        [lmap p [dict get $seat probes] {dict get $p quat}]] 0 1e-6
    foreach run [list {*}[dict get $ref physics] [dict get $ref cruise]] mode {physics physics physics} {
        if {$run eq ""} continue
        if {$run eq [dict get $ref cruise]} { set mode constant }
        lassign [ridden $t $run $mode] taken end trace
        set name ${c}_${mode}_[dict get $run speed]
        testkit same ${name}_end [list $taken $end] [list [dict get $run taken] [expr {[dict get $run reachedEnd] ? 1 : 0}]]
        testkit near ${name}_trace [::fptest::maxdiff $trace [list {*}[dict get $run trace] [list [dict get $run u] [dict get $run v]]]] 0 1e-6
    }
    foreach which {cockpit chase} {
        set worst 0.0
        foreach p [dict get $ref poses] {
            set worst [expr {max($worst, [posediff $t [${R}::${which}_pose $t $frames [dict get $p u]] [dict get $p $which]])}]
        }
        testkit near ${c}_$which $worst 0 1e-6
    }
}

# --- contacts, stops, labels, colours -----------------------------------------------------------
foreach c [::fptest::chromosomes] {
    set ref [::fptest::json chrom_$c.json]
    set t [track_of $c]
    set want [dict get $ref contacts]
    set xyz [::foldpark::contacts::coords [dict get $t residues]]
    set cutoff [::foldpark::contacts::cutoff $xyz 1]
    testkit near ${c}_cutoff [expr {$cutoff * [dict get $t scale]}] [dict get $want cutoff] 1e-9
    set map [::foldpark::contacts::map $xyz -cutoff $cutoff]
    set B [dict get $map bins]
    testkit same ${c}_contacts [list $B [dict get $map cutoff] [dict get $map pairs]] [list [dict get $want bins] $cutoff [dict get $want pairs]]
    set rows {}
    for {set k 0} {$k < $B} {incr k} { lappend rows [join [lrange [dict get $map occupied] [expr {$k * $B}] [expr {($k + 1) * $B - 1}]] ""] }
    testkit same ${c}_map $rows [dict get $want rows]
    set stops [::foldpark::tour::stops $t]
    foreach k {label kind title text partnerLabel} {
        testkit same ${c}_stop_$k [lmap s $stops {dict get $s $k}] [lmap s [dict get $ref stops] {dict get $s $k}]
    }
    set worst 0.0
    foreach s $stops w [dict get $ref stops] {
        foreach k {u partnerU} {
            if {([dict get $s $k] eq "") != ([dict get $w $k] eq "")} { set worst Inf }
            if {[dict get $w $k] ne ""} { set worst [expr {max($worst, abs([dict get $s $k] - [dict get $w $k]))}] }
        }
    }
    testkit near ${c}_stop_u $worst 0 1e-9
    set stride [dict get $ref track stride]
    set lift {v { expr {$v eq "LIFT" ? "" : $v} }}
    testkit same ${c}_compartments [lmap v [strided [::foldpark::colors::values $t compartment] $stride] {apply $lift $v}] \
        [dict get $ref colors compartment]
    set rainbow [lmap v [strided [::foldpark::colors::values $t rainbow] $stride] {apply $lift $v}]
    testkit same ${c}_rainbow_lift [lmap v $rainbow {expr {$v eq ""}}] [lmap v [dict get $ref colors rainbow] {expr {$v eq ""}}]
    testkit near ${c}_rainbow [::fptest::maxdiff $rainbow [dict get $ref colors rainbow]] 0 1e-6
}
testkit same cutoff_protein [::foldpark::contacts::cutoff {0 0 0 1 0 0} 0] 8
testkit same colours [lmap x {A1 A2 B1 B2 B3 B4 A B A7 B9 a1 NA LIFT} {::foldpark::colors::vmd $x compartment}] \
    {red orange cyan blue violet mauve red blue red blue red gray silver}
testkit same colours_hex [lmap x {A1 B3 A7 b NA} {::foldpark::colors::hex $x}] [list #f43f5e #8b5cf6 #fb7185 #60a5fa #94a3b8]
set beadChain {isChromosome 1 isNucleic 0}
testkit same label_mb [::foldpark::tour::residue_label $beadChain {resSeq 3 startBp 17200001 endBp 17250000}] "17.20–17.25 Mb"
testkit same label_kb [::foldpark::tour::residue_label $beadChain {resSeq 3 startBp 5001 endBp 10000}] "0.005–0.010 Mb"
testkit same label_none [::foldpark::tour::residue_label $beadChain {resSeq 12 startBp {} endBp {}}] "Bead 12"
testkit same interval [${C}::interval {resSeq 3 startBp 17200001 endBp 17250000}] "17,200,001–17,250,000 bp"
testkit same interval_none [${C}::interval {resSeq 12 startBp {} endBp {}}] "Bead 12"
set t [track_of walk_s90_c]
testkit same modes [::foldpark::colors::modes $t] {compartment rainbow}
testkit same modes_protein [::foldpark::colors::modes {chain {isChromosome 0}}] {ss rainbow hydro bfactor}
testkit same modes_all [::foldpark::colors::modes] {ss rainbow hydro bfactor compartment}
testkit same default_mode [list [::foldpark::colors::default $t] [::foldpark::colors::default {chain {isChromosome 0}}]] {compartment ss}
testkit err wrong_mode {::foldpark::colors::values $t hydro} "*must be one of compartment, rainbow" {FOLDPARK VALUE*}

# A whole chromosome (5,000 beads, the size of the website's largest): the build
# says how far it is often enough for a job to keep VMD's window alive.
proc big_walk {n} {
    expr {srand(7)}
    set p {0.0 0.0 0.0}
    set d {1.0 0.0 0.0}
    set beads {}
    for {set k 1} {$k <= $n} {incr k} {
        lassign $p x y z
        lappend beads [dict create resSeq $k type [lindex {A1 B1 A2 B3} [expr {$k / 40 % 4}]] x $x y $y z $z \
            startBp [expr {($k - 1) * 50000 + 1}] endBp [expr {$k * 50000}]]
        set d [::foldpark::vec::norm [lmap u $d v $p { expr {0.55 * $u + 1.6 * (rand() - 0.5) - 0.02 * $v} }]]
        set p [::foldpark::vec::add $p $d]
    }
    return $beads
}
proc ticked {done total} {
    set now [clock microseconds]
    set ::gap [expr {max($::gap, $now - $::last)}]
    set ::last $now
}
set big [${C}::structure [list chr1 [big_walk 5000]]]
set ::gap 0
set t0 [clock microseconds]
set ::last $t0
set bigTrack [${T}::build $big chr1 -smoothing 0.9 -progress ticked]
testkit note "build of 5,000 beads: [expr {([clock microseconds] - $t0) / 1000}] ms, M [dict get $bigTrack M], control [llength [dict get $bigTrack controlPoints]], [format %.0f [dict get $bigTrack totalLength]] m, longest gap [expr {$::gap / 1000}] ms"
testkit check build_big_ticks_often {$::gap < 250000}
# the seat's frames of a long track: worked out with progress, not in silence
set ::gap 0
set ::last [clock microseconds]
${R}::seat_frames $bigTrack ticked
set ::gap [expr {max($::gap, [clock microseconds] - $::last)}]
testkit check seat_big_ticks_often {$::gap < 250000}

# numbers written with zeros before them are decimal, not octal; hexadecimal is no number
testkit same numbers [lmap x {010 -007.50 1e2 .5 0x10 1e999 5.} {${C}::Number $x}] {10.0 -7.5 100.0 0.5 {} {} 5.0}
testkit same whole_numbers [lmap x {0050000 0090000 5e4 1.5 -1} {${C}::Whole $x}] {50000 90000 50000 {} {}}

# --- the rails' stand-ins: few, close in the bends, the tube through them on the rail --------------
# How far VMD's tube through the stand-ins (a cubic a span, its tangents the
# neighbours' difference ÷ 1.25) is from the left rail, in the ride's Å: the
# 99th hundredth and the most, across the rail.
proc tube_drift {track stands} {
    set W $::foldpark::track::WORLD_SCALE
    set half [expr {-0.52 * $W}]
    set rail [lmap p [dict get $track points] b [dict get $track binormals] {
        ::foldpark::vec::mul [::foldpark::vec::addscaled $p $b $half] [expr {1.0 / $W}]
    }]
    set M [dict get $track M]
    set out {}
    for {set k 1} {$k + 2 < [llength $stands]} {incr k} {
        lassign [lmap x [lrange $stands [expr {$k - 1}] [expr {$k + 2}]] { lindex $x 0 }] a b c d
        if {$c == 0} { set c $M }
        if {$c - $b < 2} continue
        lassign [lmap i [list $a $b $c $d] { lindex $rail [expr {$i % $M}] }] p0 p1 p2 p3
        foreach t {0.25 0.5 0.75} {
            set h1 [expr {(1 + 2 * $t) * (1 - $t) ** 2}]
            set h2 [expr {$t * $t * (3 - 2 * $t)}]
            set g1 [expr {$t * (1 - $t) ** 2 / 1.25}]
            set g2 [expr {$t * $t * ($t - 1) / 1.25}]
            set q [lmap v0 $p0 v1 $p1 v2 $p2 v3 $p3 { expr {$h1 * $v1 + $h2 * $v2 + $g1 * ($v2 - $v0) + $g2 * ($v3 - $v1)} }]
            set near Inf
            for {set j $b} {$j <= $c} {incr j} {
                set e [::foldpark::vec::sub $q [lindex $rail [expr {$j % $M}]]]
                set l [::foldpark::vec::len $e]
                if {$l < $near} { set near $l; set at [expr {$j % $M}]; set off $e }
            }
            set tg [lindex [dict get $track tangents] $at]
            lappend out [::foldpark::vec::len [::foldpark::vec::addscaled $off $tg [expr {-[::foldpark::vec::dot $off $tg]}]]]
        }
    }
    # (a stand-in at every sample: nothing between them)
    if {![llength $out]} { return {0.0 0.0} }
    set out [lsort -real $out]
    list [lindex $out [expr {[llength $out] * 99 / 100}]] [lindex $out end]
}
package require foldpark::scene
foreach {name track most} [list big $bigTrack 3600 walk [track_of walk_s90_c] 900 walk_open [track_of walk_s90_o] 900] {
    set idx [::foldpark::scene::RailSamples $track]
    set stands [::foldpark::scene::Stands $track $idx]
    lassign [tube_drift $track $stands] p99 worst
    testkit note "$name: [llength $idx] stand-ins a rail of [dict get $track M] samples, the tube [format %.3f $p99] Å off (99 %), [format %.3f $worst] at most"
    testkit check stands_${name}_few {[llength $idx] <= $most}
    testkit check stands_${name}_on_the_rail {$p99 < 0.25 && $worst < 0.4}
    if {[dict get $track closeLoop]} { set last 0 } else { set last [expr {[dict get $track M] - 1}] }
    testkit same stands_${name}_ends [list [lindex $idx 0] [lindex $idx end]] [list 0 $last]
    # a stand-in at each change of colour, so that none is left out or moved
    set was ""
    set changes {}
    set i 0
    foreach v [::foldpark::colors::values $track compartment] {
        set c [::foldpark::colors::vmd $v compartment]
        if {$was ne "" && $c ne $was} { lappend changes $i }
        set was $c
        incr i
    }
    testkit same stands_${name}_at_changes [lmap i $changes { if {$i in $idx} continue; set i }] {}
}
# a bead number VMD cannot keep (its resid is 32 bits) is refused, with its line
testkit err bead_number_too_big {${C}::parse "CHROM 1 A1 X 1 0 0 0\nCHROM 2 A1 X 3000000001 1 0 0\n" big.ndb} \
    "big.ndb: line 2: *bead number*" {FOLDPARK VALUE*}

# a compartment a bead: the rails' stand-ins stay few (no stand-in forced at each change)
set beads [big_walk 5000]
set k 0
foreach b $beads { dict set b type [lindex {A1 B1} [expr {[incr k] % 2}]]; lappend striped $b }
set stripedTrack [${T}::build [${C}::structure [list chr1 $striped]] chr1 -smoothing 0.9]
set stands [::foldpark::scene::Stands $stripedTrack [::foldpark::scene::RailSamples $stripedTrack]]
lassign [tube_drift $stripedTrack $stands] p99 worst
testkit note "striped: [llength $stands] stand-ins a rail, the tube [format %.3f $p99] Å off (99 %), [format %.3f $worst] at most"
testkit check stands_striped_few {[llength $stands] <= 2 * $::foldpark::scene::RAIL_LIMIT}
testkit check stands_striped_on_the_rail {$p99 < 0.25 && $worst < 0.4}

testkit done -min 564
