# T1 · the commands (virusassembler.tcl; docs/commands.md): what they answer, and what
# they refuse.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-command-[pid]-[clock clicks]"]
package require virusassembler
testkit begin command
set ::virusassembler::play::Timer 0
set l [virusassembler levels]
testkit same "levels: the five" [lmap x $l {list [dict get $x number] [dict get $x entry] [dict get $x capsomers] [dict get $x par]}] {{1 3DKT 12 4} {2 1CWP 32 12} {3 1QGT 42 16} {4 3E8K 72 27} {5 3J3Y 70 26}}
testkit same "levels: their records" [dict get [lindex $l 0] clock] {best {} medal none n 0 games 0}
testkit same "status: before a game" [lmap k {state level mode} {dict get [virusassembler status] $k}] {{} {} {}}
foreach {call why code} {
    {virusassembler play 9} "*no level*" VALUE
    {virusassembler play nothing} "*no level*" VALUE
    {virusassembler play 1 -mode fast} "*clock, calm*" VALUE
    {virusassembler play 1 2 3} "*" USAGE
    {virusassembler play 1 -speed 3} "*" USAGE
    {virusassembler calm} "*no game*" STATE
    {virusassembler pause} "*no game*" STATE
    {virusassembler resume} "*no game*" STATE
    {virusassembler restart} "*no game*" STATE
    {virusassembler move left} "*no game*" STATE
    {virusassembler undo} "*no game*" STATE
    {virusassembler hint} "*no game*" STATE
    {virusassembler records everything} "*clear*" VALUE
} { testkit err "refused: $call" $call $why [list VIRUSASSEMBLER $code*] }
virusassembler play 1
testkit same "play: calm when not said" [list [dict get [virusassembler status] mode] [dict get [virusassembler status] state]] {calm playing}
foreach {call why code} {
    {virusassembler move sideways} "*left, right, up or down*" VALUE
    {virusassembler turn much} "*" VALUE
    {virusassembler site 99} "*" VALUE
    {virusassembler calm} "*calm already*" STATE
    {virusassembler undo} "*nothing*" STATE
    {virusassembler resume} "*not paused*" STATE
    {virusassembler stop now} "*" USAGE
} { testkit err "refused: $call, in a game" $call $why [list VIRUSASSEMBLER $code*] }
set s [dict get [virusassembler status] site]
virusassembler move right
testkit check "move: to another site" {[dict get [virusassembler status] site] != $s}
set k [dict get [virusassembler status] spin]
virusassembler turn; virusassembler turn -1
testkit same "turn: one way and back" [dict get [virusassembler status] spin] $k
virusassembler play 1CWP -mode clock
testkit same "play: by its entry, another instead" [list [dict get [virusassembler status] level] [dict get [virusassembler status] mode]] [list "Cowpea chlorotic mottle virus" clock]
virusassembler play [file join $::plugintest::root levels 3-hepatitis-b.level]
testkit same "play: a file" [dict get [virusassembler status] level] "Hepatitis B core"
testkit same "status: all of it" [lsort [dict keys [virusassembler status]]] {best bonds entry fell fits hints holds left level loose medal mode par pieces score site spin state time}
# a level made again is read again
set own [file join $::plugintest::out own-[pid]-[clock clicks].level]
file copy [file join $::plugintest::root levels 1-encapsulin.level] $own
virusassembler play $own
set first [dict get [virusassembler status] level]
file copy -force [file join $::plugintest::root levels 2-ccmv.level] $own
virusassembler play $own
testkit same "play: a file written again is read again" [list $first [dict get [virusassembler status] level]] {Encapsulin {Cowpea chlorotic mottle virus}}
testkit same "clear" [list [virusassembler clear] [dict get [virusassembler status] state] [vmdkit vmd owned_all -host VirusAssembler]] {{} {} {}}
testkit same "records: of each level; cleared" [list [llength [virusassembler records]] [virusassembler records clear]] {5 {}}
testkit done -min 32
