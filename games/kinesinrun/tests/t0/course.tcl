# T0 · The courses: the same events in the same places, on the same tube, as in the first
# Kinesin Run 3D (tests/fixtures/course_<n>.txt, written by tools/record_today.tcl).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin course
package require kinesinrun::course
package require vmdkit::files

proc fixture {n} {
    set ch [open [file join $::plugintest::root tests fixtures course_$n.txt]]
    fconfigure $ch -encoding utf-8
    set lines [split [string trim [read $ch]] \n]
    close $ch
    set said [dict create event {} point {}]
    foreach l $lines {
        set rest [lrange $l 1 end]
        if {[lindex $l 0] in {event point}} { dict lappend said [lindex $l 0] $rest } else { dict set said [lindex $l 0] [join $rest] }
    }
    return $said
}

testkit same "there are six circuits" [llength [::kinesinrun::course::names]] 6
testkit err "a circuit that is not there is refused" {::kinesinrun::course::circuit 6} {*no circuit 6*}
for {set n 0} {$n < 6} {incr n} {
    set was [fixture $n]
    set c [::kinesinrun::course::circuit $n]
    set same [lmap e [dict get $c events] w [dict get $was event] {
        expr {abs([lindex $e 0] - [lindex $w 0]) < 1e-9 && [lrange $e 1 end] eq [lrange $w 1 end]}
    }]
    testkit same "circuit $n: every object, in its place" [list [llength [dict get $c events]] [expr {0 in $same}]] [list [llength [dict get $was event]] 0]
    foreach k {speed span length goal} { testkit near "circuit $n: $k" [dict get $c $k] [dict get $was $k] 1e-9 }
    foreach k {motor payload destination} { testkit same "circuit $n: $k" [dict get $c $k] [dict get $was $k] }
    set p [::kinesinrun::course::path $c]
    set worst 0.0
    foreach row [dict get $was point] {
        lassign $row lane height d x y z
        lassign [::kinesinrun::course::point $p $lane $height $d] a b e
        set worst [expr {max($worst, abs($a - $x), abs($b - $y), abs($e - $z))}]
    }
    testkit check "circuit $n: the tube goes where it went (off by at most $worst)" {$worst < 0.02}
    set worst 0.0
    foreach d {-6 0 3.3 57 141.2 300 559} {
        lassign [::kinesinrun::course::at $p $d] - r u f
        foreach {a b want} [list $r $r 1 $u $u 1 $f $f 1 $r $u 0 $r $f 0 $u $f 0] {
            set worst [expr {max($worst, abs([lindex $a 0]*[lindex $b 0] + [lindex $a 1]*[lindex $b 1] + [lindex $a 2]*[lindex $b 2] - $want))}]
        }
    }
    testkit check "circuit $n: right, up and forward are at right angles" {$worst < 1e-6}
}
testkit near "the shorter way round: 12 is one to the left of 0" [::kinesinrun::course::delta 12 0] -1 1e-9
testkit near "the shorter way round: 1 is two to the right of 25" [::kinesinrun::course::delta 1 25] 2 1e-9
# the facts: one for each circuit, about its motor, with its source
foreach n {0 1 2 3 4 5} {
    lassign [::kinesinrun::course::fact $n] text source
    set c [::kinesinrun::course::circuit $n]
    testkit check "circuit $n: its fact is about its motor, short, with a source" {
        [string first [dict get $c motor] $text] >= 0 && [string length $text] <= 170 && [regexp {^[A-Z][^()]+ [12][0-9]{3}, PMID [0-9]+$} $source] && [string is ascii $text$source]
    }
}
testkit same "six facts, no two alike" [llength [lsort -unique [lmap n {0 1 2 3 4 5} { ::kinesinrun::course::fact $n }]]] 6
set page [vmdkit files read_text [file join $::plugintest::root docs facts.md]]
testkit same "docs/facts.md has each fact and its source" [lmap n {0 1 2 3 4 5} { lassign [::kinesinrun::course::fact $n] text source; expr {[string first $text $page] >= 0 && [string first $source $page] >= 0} }] {1 1 1 1 1 1}
testkit done -min 58
