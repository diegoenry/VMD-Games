# T1 · the rivals in VMD: worked out in the background after a build, never
# holding VMD for long, kept on disk, never landing on another circuit; the
# ghost beside the player; medals and records at the finish.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-rivals-[pid]-[clock clicks]"]
package require racetrack
testkit begin rivals
set data [file join $::plugintest::repo tests data]
set ::racetrack::drive::Timer 0
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
proc st {key} { dict get [racetrack status] $key }
proc steps {n {dt 0.016}} { for {set k 0} {$k < $n} {incr k} { ::racetrack::drive::step $dt } }
proc settle {ms} { after $ms {set ::settled 1}; vwait ::settled }
proc rivals {} { dict get [racetrack records] rivals }
proc wait_rivals {{most 20000}} {
    set t0 [clock milliseconds]
    while {[llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]] && [clock milliseconds] - $t0 < $most} { settle 20 }
    expr {[clock milliseconds] - $t0}
}

set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
set mbn [mol new [file join $data 1MBN.pdb] waitfor all]
mol top $ubq
testkit err "records: nothing built" { racetrack records } "*build one first*" {RACETRACK STATE*}
racetrack build -mol $ubq
testkit same "rivals_come: not yet" [list [racetrack records] [st best] [st medal]] {{best {} lap {} medal none rivals {}} {} none}
testkit err "rivals_come: still being worked out" { racetrack rival expert } "*worked out*" {RACETRACK STATE*}
# the event loop has its turn all along
set ::longest 0; set ::last [clock milliseconds]
proc beat {} { set now [clock milliseconds]; set ::longest [expr {max($::longest, $now - $::last)}]; set ::last $now; set ::beating [after 10 beat] }
beat
set id [dict get [racetrack::circuit_built] id]
set order {}
set token [::racetrack::drive::on [list apply {{event status} { if {$event eq "rivals"} { lappend ::order [lindex [dict keys [rivals]] end] } }}]]
set ms [wait_rivals]
after cancel $::beating
testkit same "rivals_come: the three, the slowest wanted first" $order {flat-out careful expert}
# (a busy machine stops VMD now and then; what the rivals hold, they hold each
# time: the best of three tries is theirs)
set holds [list $::longest]
while {$::longest >= 80 && [llength $holds] < 3} {
    ::racetrack::drive::off $token
    racetrack clear
    vmdkit files write_text [::racetrack::race::record_file $id] "{}" -by RaceTrack -replace 1
    racetrack build -mol $ubq
    set ::longest 0; set ::last [clock milliseconds]
    beat
    wait_rivals
    after cancel $::beating
    lappend holds $::longest
}
set ::longest [tcl::mathfunc::min {*}$holds]
testkit note "rivals_come: $ms ms in all, VMD held at most (ms, a try each): $holds"
testkit check "rivals_come: within 20 s" {$ms < 20000}
testkit check "rivals_come: never holding VMD for 80 ms" {$::longest < 80}
testkit check "rivals_come: each faster than the one before" {[dict get [rivals] flat-out] > [dict get [rivals] careful] && [dict get [rivals] careful] > [dict get [rivals] expert]}
::racetrack::drive::off $token

# kept: the same circuit again needs no job
set times [rivals]
racetrack build -mol $ubq
testkit same "rivals_kept: there at once" [list [rivals] [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]] [list $times {}]
racetrack build -mol $ubq -flex none
testkit check "rivals_kept: another flexibility is another circuit" {[llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]] == 1}

# a build in the middle of it
settle 50
set old [dict get [racetrack::circuit_built] id]
racetrack build -mol $mbn
set id [dict get [racetrack::circuit_built] id]
# (a rival of another circuit coming in late, whatever sent it)
::racetrack::drive::RivalCame $old flat-out {t 1.0 trace {{0.0 {} 0.0 0.0}}}
testkit same "rivals_stale: another circuit's rival is not let in" [rivals] {}
settle 40
testkit same "rivals_stale: the old circuit's job is stopped by a new build" [llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]] 1
wait_rivals
set c [dict get [racetrack::circuit_built] circuit]
testkit near "rivals_stale: the new circuit's own times" [dict get [rivals] expert] [dict get [::racetrack::driver::race $c expert 2] t] 1e-6
racetrack build -mol $ubq -flex none -laps 9
settle 30
testkit same "rivals_stale: (a long race's rivals on their way)" [llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]] 1
racetrack clear
settle 40
testkit same "rivals_stale: cleared, the job ends at once" [vmdkit job running -host $::racetrack::drive::RIVALS_HOST] {}
testkit same "rivals_stale: without an error" $::bgerrors {}

# choosing one
racetrack build -mol $ubq
testkit same "rival: auto at first, the flat-out driver" [list [racetrack rival] [st rival]] {auto flat-out}
racetrack rival expert
testkit same "rival: the expert" [list [racetrack rival] [st rival]] {expert expert}
testkit err "rival: none of that name" { racetrack rival schumi } "*flat-out, careful, expert*" {RACETRACK VALUE*}
testkit err "rival: no best race yet" { racetrack rival best } "*no race of yours*" {RACETRACK STATE*}

# the ghost: on the race's clock
racetrack drive
steps 190
steps 600 [expr {1 / 60.0}]
set t [st time]
set trace [dict get $::racetrack::drive::Record rivals expert trace]
set want [::racetrack::race::at $trace $t]
testkit near "ghost_there: 10 s in, where the expert was" [dict get $::racetrack::drive::GhostSpot s] [dict get $want s] 0.5
testkit same "ghost_there: shown" [molinfo [::racetrack::road::mol_of ghost] get drawn] 1
racetrack pause
steps 60
testkit same "ghost_there: a pause holds it" $::racetrack::drive::GhostSpot $want
racetrack drive
# 30 m behind it on the start straight of the next lap … at its own speed
set n [st length]
set k 0
while {[lindex $trace $k 0] < 80} { incr k }
set v [expr {10 * ([lindex $trace $k+1 0] - [lindex $trace $k 0])}]
set ::racetrack::drive::Car [dict replace $::racetrack::drive::Car clock [expr {$k * 6}]]
::racetrack::drive::set_car [expr {[lindex $trace $k 0] - 30}] $v
testkit near "ghost_gap: 30 m behind at [format %.0f $v] m/s" [st gap] [expr {30.0 / $v}] 0.25
::racetrack::drive::set_car [expr {[lindex $trace $k 0] + 30}] $v
testkit near "ghost_gap: 30 m ahead" [st gap] [expr {-30.0 / $v}] 0.25
racetrack stop
testkit same "ghost_there: gone with the race" [::racetrack::road::mol_of ghost] ""
racetrack rival off
racetrack drive
testkit same "rival: off, no ghost" [list [st rival] [st gap] [::racetrack::road::mol_of ghost]] {{} {} {}}
racetrack stop
racetrack rival auto

# a race won: just under the flat-out driver's time, over the careful one's
proc finish_at {t} {
    racetrack drive
    steps 190
    set laps [st laps]; set n [st length]
    # (the laps before the last counted, the clock set so that the line comes at t)
    set marks {}
    for {set k 1} {$k < $laps} {incr k} { lappend marks [expr {$k * $t / $laps}] }
    set ::racetrack::drive::Car [dict replace $::racetrack::drive::Car marks $marks lap [expr {$laps - 1}] clock [expr {int(60 * $t) - 12}]]
    ::racetrack::drive::set_car [expr {$laps * $n - 6}] 30
    steps 30
    racetrack status
}
set flat [dict get [rivals] flat-out]; set careful [dict get [rivals] careful]
set got [finish_at [expr {($flat + $careful) / 2}]]
testkit same "records_new: bronze" [list [dict get $got state] [dict get $got medal] [dict get $got result medal] [dict get $got result new]] {finished bronze bronze {best lap medal}}
racetrack stop
testkit near "records_new: the best race" [dict get [racetrack records] best] [expr {($flat + $careful) / 2}] 0.3
testkit same "records_new: the careful driver next" [st rival] careful
racetrack clear
racetrack build -mol $ubq
testkit same "records_new: kept through a clear and a new build" [list [dict get [racetrack records] medal] [st medal] [st rival]] {bronze bronze careful}
set got [finish_at [expr {$flat + 5}]]
testkit same "records_new: a slower race changes nothing" [list [dict get $got result medal] [dict get $got result new] [dict get $got medal]] {none {} bronze}
racetrack stop
racetrack rival best
racetrack drive
steps 190
testkit same "rival: your own best race" [list [st rival] [molinfo [::racetrack::road::mol_of ghost] get drawn]] {best 1}
racetrack stop
racetrack records clear
testkit same "records_clear: yours forgotten, the rivals' kept" [list [dict get [racetrack records] best] [dict get [racetrack records] medal] [rivals]] [list {} none $times]
testkit same "records_clear: and the rival auto again" [list [racetrack rival] [st rival]] {auto flat-out}
racetrack clear
mol delete $ubq; mol delete $mbn
testkit same "rivals: no background error" $::bgerrors {}
testkit done -min 35
