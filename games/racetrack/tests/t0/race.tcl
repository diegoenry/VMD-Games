# T0 · the race (lib/race.tcl): the lights, the medals, the rival to race, the
# ghost's place, what makes two circuits one, and the records kept on disk.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests residues.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-race-[pid]-[clock clicks]"]
package require racetrack::circuit
package require racetrack::race
testkit begin race
set R ::racetrack::race

testkit same "race_light" [lmap t {-3.0 -1.5 -0.2 0.0 0.9 1.1} {${R}::lights $t}] {3 2 1 go go {}}

set times {flat-out 100.0 careful 95.0 expert 90.0}
testkit same "race_medal: by the time" [lmap t {89 94 99 101} {${R}::medal $t $times}] {gold silver bronze none}
testkit same "race_medal: level rivals beaten together, the better medal" [${R}::medal 94 {flat-out 95.0 careful 95.0 expert 90.0}] silver
testkit same "race_medal: the expert not there yet" [${R}::medal 80 {flat-out 100.0 careful 95.0}] silver
testkit same "race_medal: a rival who never gets there" [${R}::medal 80 {flat-out Inf careful 95.0 expert Inf}] silver
testkit same "race_medal: silver only for who beats the flat-out driver too" [lmap t {74.0 72.8 71.0 59.0} {${R}::medal $t {flat-out 71.8 careful 73.8 expert 60.0}}] {none none silver gold}
testkit same "race_medal: nobody there yet" [${R}::medal 80 {}] none

testkit same "race_target: the slowest not beaten, then your own best" \
    [list [${R}::target "" $times] [${R}::target 97.0 $times] [${R}::target 92.0 $times] [${R}::target 89.0 $times]] {flat-out careful expert best}
testkit same "race_target: chosen" [list [${R}::target 97.0 $times expert] [${R}::target 97.0 $times off] [${R}::target "" $times best]] {expert {} {}}
testkit same "race_target: none known" [${R}::target "" {}] ""

# a ghost, ten places a second
set trace {{0.0 {} 0.0 0.0} {2.0 {} 1.0 0.0} {4.0 {} 1.0 0.5} {5.0 1.0 0.0 0.0} {5.0 6.2 0.0 0.0} {6.0 {} 0.0 0.0}}
testkit same "race_ghost: halfway" [${R}::at $trace 0.15] {s 3.0 phi {} d 1.0 z 0.25}
testkit same "race_ghost: before and after" [list [dict get [${R}::at $trace -1.0] s] [dict get [${R}::at $trace 99] s]] {0.0 6.0}
testkit near "race_ghost: round a loop" [dict get [${R}::at $trace 0.35] phi] 3.6 1e-9
set last 0.0
set back 0
for {set t 0.3} {$t <= 0.5} {set t [expr {$t + 0.01}]} {
    set p [${R}::at $trace $t]
    set phi [dict get $p phi]
    if {$phi eq ""} { set phi [expr {2 * acos(-1) + [dict get $p s] - 5.0}] }
    if {$phi < $last - 1e-9} { incr back }
    set last $phi
}
testkit same "race_ghost: out of the loop, never backward" $back 0

# what makes a circuit the same
set u [rtest::residues 1UBQ.pdb A]
set c [::racetrack::circuit::build $u [lrepeat 76 0.0]]
set id [${R}::fingerprint $c 3]
testkit check "race_fingerprint: sixteen hex digits" {[regexp {^[0-9a-f]{16}$} $id]}
testkit same "race_fingerprint: the same twice" [${R}::fingerprint [::racetrack::circuit::build $u [lrepeat 76 0.0]] 3] $id
set other [list [${R}::fingerprint $c 2] \
    [${R}::fingerprint [dict replace $c pickups [lrange [dict get $c pickups] 1 end]] 3] \
    [${R}::fingerprint [::racetrack::circuit::build $u [lrepeat 76 0.5]] 3]]
set segs [dict get $c segs]
set k [lindex [lsearch -all -index 0 $segs L] 3]
lset segs $k 2 [expr {[lindex $segs $k 2] + 0.0524}]
lappend other [${R}::fingerprint [dict replace $c segs $segs] 3]
testkit same "race_fingerprint: another with other laps, a pickup less, less grip, a corner 3° off" [llength [lsort -unique [concat $id $other]]] 5

# --- records --------------------------------------------------------------------------------------

testkit same "records: none yet" [${R}::read_record $id] {}
lassign [${R}::improve {} {t 140.5 lap 46.2 trace {{0.0 {} 0.0 0.0} {5.0 1.25 0.5 0.0}}}] rec new
testkit same "records_improve: a first race" [list [dict get $rec best] [dict get $rec lap] $new] {140.5 46.2 {best lap}}
set rec [dict merge $rec {medal bronze rivals {flat-out {t 145.2 trace {{0.0 {} 0.0 0.0}}}} name 1ubq chain {chain A} mutations K48R}]
testkit same "records_round_trip: kept" [${R}::keep_record $id $rec] 1
testkit same "records_round_trip: and read" [${R}::read_record $id] [dict create {*}$rec]
lassign [${R}::improve $rec {t 141.0 lap 45.0 trace {{9.0 {} 0.0 0.0}}}] slower new
testkit same "records_improve: a slower race may better the lap" [list [dict get $slower best] [dict get $slower lap] [dict get $slower trace] $new] \
    [list 140.5 45.0 [dict get $rec trace] lap]
# another VMD has written a better race meanwhile
${R}::keep_record $id [dict merge $rec {best 130.0 trace {{1.0 {} 0.0 0.0}} medal silver}]
${R}::keep_record $id [dict merge $rec {lap 44.0}]
set now [${R}::read_record $id]
testkit same "records_merge: the better of each kept" [lmap k {best lap medal trace} {dict get $now $k}] {130.0 44.0 silver {{1.0 {} 0.0 0.0}}}
testkit same "records_forget: the best gone, the rivals kept" [list [${R}::forget_record $id] [lsort [dict keys [${R}::read_record $id]]]] {1 {chain mutations name rivals}}

set file [${R}::record_file $id]
set ch [open $file w]; puts -nonewline $ch "{\"best\": 1"; close $ch
testkit same "records_damaged: as if there were none" [${R}::read_record $id] {}
set aside [glob -nocomplain $file.bad-*]
set ch [open [lindex $aside 0]]; set was [read $ch]; close $ch
testkit same "records_damaged: set aside as it was" [list [llength $aside] $was [file exists $file]] [list 1 "{\"best\": 1" 0]
testkit same "records_damaged: and a new one kept" [list [${R}::keep_record $id $rec] [dict get [${R}::read_record $id] best]] {1 140.5}
foreach junk {{[1,2]} {{"best":"fast"}} {{"version":1,"best":12.0}} {{"best":12.0,"trace":[[1]]}}} {
    set ch [open $file w]; puts -nonewline $ch $junk; close $ch
    testkit same "records_damaged: $junk" [${R}::read_record $id] {}
}

if {$::tcl_platform(platform) eq "unix" && $::tcl_platform(user) ne "root"} {
    set folder [file dirname $file]
    ${R}::keep_record $id $rec
    file attributes $folder -permissions 0555
    set said {}
    set ok [${R}::keep_record $id [dict merge $rec {best 1.0}]]
    set again [${R}::keep_record $id [dict merge $rec {best 1.0}]]
    file attributes $folder -permissions 0755
    testkit same "records_readonly: not kept, and no error" [list $ok $again [dict get [${R}::read_record $id] best]] {0 0 140.5}
    testkit same "records_readonly: said once" $::racetrack::race::Told 1
} else {
    testkit skip "records_readonly" "root may write anywhere"
}
${R}::forget_record $id
set rec {rivals {flat-out {t Inf trace {{0.0 {} 0.0 0.0}}} careful {t 95.0 trace {{3.0 1.5 0.0 0.0}}}}}
${R}::keep_record $id $rec
testkit same "records_round_trip: a rival who never gets there" [dict get [${R}::read_record $id] rivals flat-out t] Inf
lassign [${R}::improve $rec {t 90.0 lap 30.0 trace {{0.0 {} 0.0 0.0}}}] rec new
testkit same "records_improve: a medal won" [list [dict get $rec medal] $new] {silver {best lap medal}}
testkit done -min 35
