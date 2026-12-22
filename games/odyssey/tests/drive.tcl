# What the suites of the clock and the states share: the game with the time given by hand.

source -encoding utf-8 [file join $::plugintest::root tests pilot.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-[pid]-[clock clicks]"]
package require odyssey::drive
package require vmdkit::sandbox
namespace eval ::d { namespace import ::odyssey::drive::* }
set ::odyssey::drive::Timer 0
set ::odyssey::sound::Command ""
set now 1000.0
proc go {secs {dt 0.016}} { while {$secs > 1e-9} { set h [expr {min($dt, $secs)}]; set secs [expr {$secs - $h}]; set ::now [expr {$::now + 1000 * $h}]; ::d::tick $::now } }
proc st {k} { dict get [::d::status] $k }
proc press {args} { foreach k $args { ::d::press $k } }
proc until {state {most 40}} { set n 0; while {[st state] ne $state && [incr n] < $most / 0.05} { go 0.05 0.05 }; return [st state] }
# D at the title, and the wait until both worlds stand: {seconds}
proc begin_run {} { press act; set n 0; while {[st state] ne "flight" && [incr n] < 250} { go 0.016 }; expr {$n * 0.016} }
# the leg flown on by the scripted pilot, until something else comes
proc fly {{side shelter}} {
    for {set i 0} {$i < 1200 && [st state] eq "flight"} {incr i} {
        foreach k [::pilot::keys [dict get $::odyssey::drive::S(run) st] $side] { ::d::press $k }
        go 0.1 0.05
    }
    return [st state]
}
# straight to a leg (its index), at a state of the rules changed as said
proc leap {index args} {
    set run $::odyssey::drive::S(run)
    dict set run index $index
    if {$index > 3} { dict set run branch shelter }
    lassign [::odyssey::rescue::Begin $run] run ev
    dict for {k v} $args { dict set run st $k $v }
    if {[dict exists $args s]} {
        set n 0
        foreach e [dict get $run st events] { if {[lindex $e 1] < [dict get $args s]} { incr n } }
        dict set run st next $n
    }
    set ::odyssey::drive::S(run) $run
    ::odyssey::drive::Happens $ev
}
