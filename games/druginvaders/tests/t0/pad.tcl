# T0 · The controller, by a stand-in for its helper: what it says, what it is told, and its end.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin pad
package require druginvaders::pad
namespace import ::druginvaders::pad::*
set me [file join $::plugintest::root tests pad_stand_in.tcl]
set told [file join $::plugintest::out "pad-[pid]-[clock clicks].txt"]
set shell [info nameofexecutable]
if {![string match "*tclsh*" $shell]} { set shell [lindex [concat [auto_execok tclsh8.6] [auto_execok tclsh]] 0] }
set seen {}; set states {}
set ::druginvaders::pad::Event {apply {{args} { lappend ::seen $args }}}
set ::druginvaders::pad::Changed {apply {{s} { lappend ::states $s }}}
proc until {cond} { for {set i 0} {$i < 100 && ![uplevel #0 [list expr $cond]]} {incr i} { ::plugintest::settle 20 }; uplevel #0 [list expr $cond] }
proc heard {} { set f [open $::told]; set t [read $f]; close $f; split [string trim $t] \n }
set ::druginvaders::pad::Command [list $shell $me $told ready "connected Xbox Wireless Controller" "stick 0.5 -1" "down X" "up X" "down NONSENSE" "stick 1e9x 0" "stick 1.2.3 0" "what is this" "down RT"]
start
testkit check "it says what the controller does" {[until {[llength $::seen] >= 4}]}
::plugintest::settle 100
testkit same "and nothing that is not a word of it" $seen {{stick 0.5 -1} {down X} {up X} {down RT}}
testkit same "found, by name" [list $states [name]] {{starting waiting connected} {Xbox Wireless Controller}}
rumble 0.5 0.2
stop
testkit check "it is told to shake and to go, and its input ends" {[until {[file exists $::told] && [lindex [heard] end] eq "ended"}]}
testkit same "word for word" [heard] {{rumble 0.5 0.2} quit ended}
testkit same "off" [state] off
rumble 1 1
testkit same "no controller, no shaking" [state] off

set states {}
set ::druginvaders::pad::Command [list $shell $me /nowhere/at/all ready]
start
testkit check "a helper that ends: failed, no error" {[until {[::druginvaders::pad::state] eq "failed"}]}
set ::druginvaders::pad::Command [list $shell $me $told ready "error it broke"]
start
testkit check "one that says why" {[until {[::druginvaders::pad::why] eq "it broke"}]}
set ::druginvaders::pad::Command {/no/such/program}
start
testkit same "one that is not there" [state] failed
set ::druginvaders::pad::Command {}
stop; start
testkit same "a system without one" [list [state] [::druginvaders::pad::why]] {failed {a controller needs macOS}}
stop
file delete $told
testkit done -min 11
