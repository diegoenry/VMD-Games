# T0 · records (lib/records.tcl): kept whole, merged with what is there, a damaged file
# set aside; when that cannot be, said once, and truly.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-records-[pid]-[clock clicks]"]
package require virusassembler::records
package require vmdkit::files
testkit begin records
set R ::virusassembler::records
set ::heard {}
vmdkit logto [list lappend ::heard]
set sha 0123456789abcdef
set none {clock {best {} medal none n 0 games 0} calm {best {} medal none n 0 games 0}}
testkit same "records: none yet" [${R}::fetch $sha] $none
testkit check "records: in the kit's folder, under the game's name" {[string match "$::env(VMDKIT_HOME)/VirusAssembler/records/$sha.json" [${R}::file_of $sha]]}

lassign [${R}::improve $none clock 151.5 silver 17] rec new
testkit same "records_improve: the first" [list [dict get $rec clock] $new] {{best 151.5 medal silver n 17 games 1} {best medal}}
lassign [${R}::improve $rec clock 160.0 silver 15] rec new
testkit same "records_improve: a slower one counts as a game" [list [dict get $rec clock] $new] {{best 151.5 medal silver n 17 games 2} {}}
lassign [${R}::improve $rec clock 90.25 gold 18] rec new
testkit same "records_improve: faster, and gold" [list [dict get $rec clock] $new] {{best 90.25 medal gold n 18 games 3} {best medal}}
testkit same "records_improve: calm is apart" [dict get $rec calm] [dict get $none calm]
testkit same "records_improve: a later bronze takes no gold away" [dict get [lindex [${R}::improve $rec clock 95.0 bronze 30] 0] clock medal] gold
lassign [${R}::improve $rec calm 18 gold 16] rec new

testkit same "records_round_trip" [list [${R}::keep $sha $rec "Hepatitis B core"] [${R}::fetch $sha]] [list 1 $rec]
# another VMD kept something better meanwhile
lassign [${R}::improve $none clock 80.0 gold 17] other -
${R}::keep $sha $other "Hepatitis B core"
set now [${R}::fetch $sha]
testkit same "records_merge: the better of each, the most games" [list [dict get $now clock] [dict get $now calm best]] {{best 80.0 medal gold n 17 games 3} 18}
testkit same "records: nothing said so far" $::heard {}

# damaged
set f [${R}::file_of $sha]
foreach {what text} [list "cut short" "{\"version\": 1, \"clo" "another thing" "\[1,2\]" "a word for a number" {{"version":1,"name":"x","clock":{"best":"fast","medal":"gold","n":1,"games":1},"calm":{"best":null,"medal":"none","n":0,"games":0}}} "a medal there is not" {{"version":1,"name":"x","clock":{"best":1.0,"medal":"platinum","n":1,"games":1},"calm":{"best":null,"medal":"none","n":0,"games":0}}}] {
    set ch [open $f w]; puts -nonewline $ch $text; close $ch
    set ::heard {}
    set before [llength [glob -nocomplain $f.bad-*]]
    set got [${R}::fetch $sha]
    testkit same "records_damaged: $what: as if there were none, set aside, said once" [list [expr {$got eq $none}] [expr {[llength [glob -nocomplain $f.bad-*]] - $before}] [file exists $f] [llength $::heard]] {1 1 0 2}
}
testkit check "records_damaged: what was in it is still there" {[vmdkit files read_text [lindex [lsort [glob $f.bad-*]] 0]] ne ""}

if {$::tcl_platform(platform) eq "unix" && $::tcl_platform(user) ne "root"} {
    set folder [file dirname $f]
    set ch [open $f w]; puts -nonewline $ch "damaged"; close $ch
    file attributes $folder -permissions 0555
    set ::heard {}
    ${R}::fetch $sha; ${R}::fetch $sha; ${R}::fetch $sha
    testkit same "records_damaged_readonly: said once" [llength $::heard] 2
    testkit check "records_damaged_readonly: and truly" {[string match "*could not be set aside*" [lindex $::heard 1]]}
    set ::heard {}
    set kept [${R}::keep $sha $rec x]; ${R}::keep $sha $rec x
    testkit same "records_readonly: not kept, said once, no error" [list $kept [llength $::heard]] {0 2}
    file attributes $folder -permissions 0755
} else {
    testkit skip records_readonly "root may write anywhere"
}
${R}::forget $sha
testkit same "records_forget" [list [${R}::fetch $sha] [file exists $f]] [list $none 0]
vmdkit logto ""
testkit done -min 19
