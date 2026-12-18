# T0 · the whole track: samples, frames, banking, bend speeds and
# sampleTrackAtU, against what the website's coasterMath.js made
# (tests/fixtures/case_*.json).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
package require foldpark::track
testkit begin track
set T ::foldpark::track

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

foreach c [::fptest::cases] {
    set ref [::fptest::fixture $c]
    set in [dict get $ref input]
    set opts [dict get $in options]
    set t0 [clock milliseconds]
    set t [${T}::build [::fptest::structure $c] [dict get $in chainId] \
        -smoothing [dict get $opts smoothing] -loops [dict get $opts helixLoopScale] -closed [dict get $opts closeLoop]]
    set ms [expr {[clock milliseconds] - $t0}]
    if {$c eq "1MBN_A_s62_c"} { testkit note "build 1MBN_A_s62_c: $ms ms" }
    set r [dict get $ref track]
    set stride [dict get $r stride]
    testkit same ${c}_M [dict get $t M] [dict get $r M]
    testkit near ${c}_length [expr {[dict get $t totalLength] / [dict get $r totalLength]}] 1.0 1e-6
    testkit near ${c}_ds [expr {[dict get $t ds] / [dict get $r ds]}] 1.0 1e-6
    testkit near ${c}_points [::fptest::maxdiff [strided [dict get $t points] $stride] [dict get $r points]] 0 0.01
    testkit near ${c}_tangents [maxangle [strided [dict get $t tangents] $stride] [dict get $r tangents]] 0 0.5
    testkit near ${c}_normals [maxangle [strided [dict get $t normals] $stride] [dict get $r normals]] 0 0.5
    set meta [strided [dict get $t sampleMeta] $stride]
    testkit same ${c}_resIdx [lmap m $meta {dict get $m resIdx}] [lmap m [dict get $r meta] {lindex $m 2}]
    testkit same ${c}_isLift [lmap m $meta {dict get $m isLift}] [lmap m [dict get $r meta] {lindex $m 3}]
    testkit same ${c}_ss [lmap m $meta {dict get $m ss}] [lmap m [dict get $r meta] {lindex $m 5}]
    set bend [lmap a [strided [dict get $t bendSpeeds] $stride] b [dict get $r bendSpeeds] {expr {$a / $b}}]
    testkit near ${c}_bendSpeeds [::fptest::maxdiff $bend [lrepeat [llength $bend] 1.0]] 0 1e-6
    set worst 0.0
    foreach p [dict get $ref probes] {
        set s [${T}::sample $t [dict get $p u]]
        set worst [expr {max($worst, [::fptest::maxdiff \
            [list [dict get $s position] [dict get $s tangent] [dict get $s normal] [list [dict get $s resFloat]]] \
            [list [dict get $p position] [dict get $p tangent] [dict get $p normal] [list [dict get $p resFloat]]]])}]
    }
    testkit near ${c}_probes $worst 0 1e-6
}

set chrom [::fptest::structure 1UBQ_A_s62_c]
dict set chrom chains [list [dict replace [lindex [dict get $chrom chains] 0] isChromosome 1]]
testkit err chromosome_refused {${T}::build $chrom A} *later* {FOLDPARK VALUE*}
set t [${T}::build [::fptest::structure 1UBQ_A_s62_c] A]
lassign [dict get [::fptest::fixture 1UBQ_A_s62_c] input center] cx cy cz
testkit near to_angstrom_first [::fptest::maxdiff [list [${T}::to_angstrom $t [lindex [dict get $t rawPoints] 0]]] \
    [list [lmap k {x y z} {dict get [lindex [dict get [lindex [dict get [::fptest::fixture 1UBQ_A_s62_c] input chains] 0] residues] 0] $k}]]] 0 1e-9
# A long chain (3,060 residues: 20 copies of 1MBN side by side): the build
# says how far it is often enough for a job to keep VMD's window alive
# (the spec's anti-goal: never freeze VMD). The longest time between two
# ticks, without the curve's sampling, which ticked before.
set s [::fptest::structure 1MBN_A_s62_c]
set c [lindex [dict get $s chains] 0]
set big {}
for {set k 0} {$k < 20} {incr k} {
    foreach r [dict get $c residues] {
        dict set r x [expr {[dict get $r x] + 40.0 * ($k % 5)}]
        dict set r y [expr {[dict get $r y] + 40.0 * ($k / 5)}]
        lappend big $r
    }
}
dict set c residues $big
set ::last [clock microseconds]
set ::gap 0
proc ticked {done total} {
    set now [clock microseconds]
    set ::gap [expr {max($::gap, $now - $::last)}]
    set ::last $now
}
${T}::build [dict create center {0 0 0} chains [list $c]] A -progress ticked
testkit check build_long_chain_ticks_often {$::gap < 250000}
# a chain whose residues all stand within 1 Å (placeholder coordinates):
# refused, open or closed (no track to ride: the chase camera's look ahead
# is divided by the track's length)
set R {resName ALA resSeq 1 iCode "" x 1.0 y 2.0 z 3.0 ss LOOP bFactor 0.0 index 0}
set residues [lmap i {1 2 3 4 5 6 7 8} { dict set R resSeq $i; dict set R x [expr {1.0 + $i * 0.01}] }]
set point [dict create center {1.0 2.0 3.0} chains [list [dict create id A key {chain A} label "chain A" \
    isNucleic 0 isChromosome 0 residues $residues]]]
foreach closed {0 1} {
    testkit err track_one_point_refused_$closed {${T}::build $point A -closed $closed} "chain A: *" {FOLDPARK VALUE*}
}
testkit done -min 137
