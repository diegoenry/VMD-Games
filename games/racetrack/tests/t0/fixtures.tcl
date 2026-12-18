# T0 · the recordings of the design's prototype (tests/fixtures, made by
# tools/record_prototype.py): made from the prototype as it is, for the
# residues the tests' own reader gives.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require vmdkit::files
testkit begin fixtures

set prototype [file join $::plugintest::root docs superpowers specs 2026-12-16-circuit prototype.py]
foreach {id chain} $::rtest::FIXTURES {
    set x [rtest::fixture $id]
    testkit same "fixture_current_$id: recorded from the prototype as it is (else run tools/record_prototype.py)" \
        [dict get $x prototype_sha256] [vmdkit files sha256 $prototype]
    set ss [lmap r [rtest::residues $id.pdb $chain] { string map {HELIX H SHEET E LOOP L} [dict get $r ss] }]
    testkit same "fixture_residues_$id: the same residues, the same structure" [dict get $x residues] $ss
    set n [dict get $x n]
    testkit same "fixture_whole_$id: an entry a metre" [lmap k {K slope grip} {llength [dict get $x $k]}] [list $n $n $n]
    testkit same "fixture_whole_$id: five races" [lsort [dict keys [dict get $x races]]] {boost careful expert flat-out hands-off}
}
testkit done -min 12
