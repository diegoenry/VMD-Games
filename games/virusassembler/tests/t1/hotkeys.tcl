# T1 · the 3D window's keys taken for a game and given back (lib/hotkeys.tcl).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require virusassembler::hotkeys
testkit begin hotkeys
set H ::virusassembler::hotkeys
proc command_of {key} { foreach k [user list keys] { if {[lindex $k 0] eq $key} { return [lindex $k 1] } }; return "(none)" }
proc heard {sym} { lappend ::heard $sym }
user add key w {puts "the user's own"}
user add key z {rock y by 2} "Rocks it"
set was [user list keys]
${H}::take heard
set missing {}
foreach k [set ${H}::KEYS] { if {![string match "heard *" [command_of $k]]} { lappend missing $k } }
testkit same "hotkeys_take: every key of the game" $missing {}
set ::heard {}
foreach k {Up w F Escape} { uplevel #0 [command_of $k] }
testkit same "hotkeys_take: each says its keysym" $::heard {Up w F Escape}
testkit same "hotkeys_take: x still VMD's" [string match "heard *" [command_of x]] 0
${H}::take heard
${H}::put_back
testkit same "hotkeys_round_trip: the whole list as it was" [user list keys] $was
${H}::put_back
testkit same "hotkeys_round_trip: nothing to put back, nothing done" [user list keys] $was
# what each key does, for both windows
testkit same "keys" [lmap k {Left a W Down q E space F t Z h p R Escape x 1} {${H}::action $k}] {{move left} {move left} {move up} {move down} {turn -1} {turn 1} dock dock calm undo hint pause again stop {} {}}
testkit done -min 6
