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
testkit done -min 134
exit 0
