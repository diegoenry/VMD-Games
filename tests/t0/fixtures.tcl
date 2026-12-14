# T0 · the reference fixtures that the website's own code wrote
# (tools/reference_tracks.mjs): every case is there and readable, and the
# website's parser agrees with what the plugin must reproduce.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixtures.tcl]
testkit begin fixtures

testkit same fixtures_cases [llength [::fptest::cases]] 12
foreach c [::fptest::cases] {
    set d [::fptest::fixture $c]
    testkit check ${c}_has_track {[dict get $d track M] >= 600}
    testkit check ${c}_has_stops {[llength [dict get $d stops]] >= 2}
}
set parsed [::fptest::json parsed.json]
set cll [lindex [dict get $parsed 1CLL chains] 0]
testkit check parsed_1cll_no_calcium {[lsearch -exact [lmap r [dict get $cll residues] {dict get $r resName}] CA] < 0}
set ema [lindex [dict get $parsed 1EMA chains] 0]
testkit check parsed_1ema_has_cro {"CRO" in [lmap r [dict get $ema residues] {dict get $r resName}]}
testkit same maxdiff_triples [::fptest::maxdiff {{0 0 0} {1 2 3}} {{0 0 0.5} {1 2 2}}] 1.0
testkit err maxdiff_lengths {::fptest::maxdiff {1 2} {1}} *length*
testkit done -min 29
exit 0
