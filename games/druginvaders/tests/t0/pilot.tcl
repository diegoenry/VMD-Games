# T0 - Whole runs, flown by code that sees everything a quarter of a second late.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests pilot.tcl]
testkit begin pilot
package require druginvaders::rules
set Points {}
proc won {level seeds {wild 0}} { set n 0; set ::Points 0; foreach s $seeds { set ::last [::pilot::fly $level $s 14 $wild]; incr ::Points [dict get $::last score]; incr n [expr {[dict get $::last mode] eq "won"}]; testkit note "level $level seed $s wild $wild: [dict get $::last mode] [::druginvaders::rules::result $::last] in [format %.0f [dict get $::last time]] s" }; set n }
testkit same "the same seed and keys: the same run" [::pilot::fly 1 7] [::pilot::fly 1 7]
testkit check "Cadet: flown home nearly always" {[won 0 {1 2 3 4 5}] >= 4}
testkit check "a run lasts three to seven minutes" {[dict get $::last time] > 160 && [dict get $::last time] < 420}
testkit check "Pilot: now and then" {[won 1 {1 2 3 4 5}] in {1 2 3 4}}
set looked [expr {$Points / 5}]
testkit check "Ace: hard" {[won 2 {1 2 3 4}] <= 2}
testkit same "firing every drug at everything does not win" [won 1 {1 2 3 4 5 6} 1] 0
testkit check "and gets less than half the points" {$Points / 6 < $looked / 2}

# a wave always ends: with nothing right aboard, the drugs come by themselves
set st [::druginvaders::rules::fresh 0 11]
dict set st slots {X {} Y {} A {} B {}}
::druginvaders::rules::go st
dict set st hearts 99
set ::pilot::Then {}
for {set n 0} {$n < 60 * 180 && [dict get $st mode] eq "play"} {incr n} { ::druginvaders::rules::step st [::pilot::input $st 14] }
testkit same "a wave begun with no drug at all still ends" [dict get $st mode] clear
testkit done -min 7
