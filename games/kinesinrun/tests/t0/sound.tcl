# T0 · The sound, with a stand-in for the program that plays: what is asked of it, that
# silence is silent, that a player that dies or is not there stops nothing; and the files.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-sound-[pid]-[clock clicks]"]
testkit begin sound
package require kinesinrun::rules
package require kinesinrun::sound
namespace eval ::s { namespace import ::kinesinrun::sound::* }
set log {}
::vmdgames::arcade::say_to [list apply {{level text} { lappend ::log $text }}]
proc rest {ms} { set ::w 0; after $ms {set ::w 1}; vwait ::w }
proc until {cond {ms 3000}} { set n 0; while {![uplevel #0 [list expr $cond]] && $n < $ms} { rest 20; incr n 20 } }
file mkdir $::plugintest::out
set heard [file join $::plugintest::out "sound-[pid]-[clock clicks].txt"]
proc lines {} { if {![file exists $::heard]} { return {} }; set ch [open $::heard]; set l [split [string trim [read $ch]] \n]; close $ch; return $l }
# what the player was told by a script: up to a mark sent after it
set mark 0
proc told {script} {
    set n [llength [lines]]
    uplevel #0 $script
    ::kinesinrun::sound::Say "mark [incr ::mark]"
    until {[lindex [lines] end] eq "mark $::mark"}
    lrange [lines] $n end-1
}
proc asked {event {st {}}} { told [list ::s::heard $event [dict merge [dict create combo 1 life 3 atp 1] $st]] }
set stand_in [list /bin/sh -c "echo ready; while read l; do echo \"\$l\" >> '$heard'; test \"\$l\" = quit && exit; done"]

set ::kinesinrun::sound::Command ""
::s::start
testkit same "without a player there is none" [::s::state] off
::s::heard jump {combo 0}
testkit same "and nothing goes wrong" [catch { ::s::leg 2; ::s::mute 1; ::s::mute 0; ::s::stop }] 0

set ::kinesinrun::sound::Command $stand_in
::s::start
until {[::s::state] eq "on"}
testkit same "ready" [::s::state] on
told {}
testkit check "the level is told first" {[string match "level *" [lindex [lines] 0]]}
foreach {event word} {
    {jump} jump {mega 0} mega {land 9.0} land {step 1} step {hit wall 0} hit {shielded wall 0} glass
    {smash wall 0} smash {boost} boost {leg 2} gate {lastlife} last {won} win {lost wall} lose
} { testkit check "$event is heard" {[lsearch -glob [asked $event] "play $word*"] >= 0} }
testkit check "a leg adds a layer of music" {"music 3" in [asked {leg 3}]}
testkit check "the last life thins it" {"music 1" in [asked lastlife]}
testkit check "a hit dips it" {[lsearch -glob [asked {hit wall 0}] "dip*"] >= 0}
set notes [lmap n {1 2 3 4 5 6 7 8 9 30} { lindex [asked {pickup gold 0 0 100} [list combo $n]] 0 1 }]
testkit same "a streak rises, eight notes" $notes {pickup1 pickup2 pickup3 pickup4 pickup5 pickup6 pickup7 pickup8 pickup8 pickup8}
testkit check "a soft landing is softer than a hard one" {[lindex [asked {land 3.0}] 0 2] < [lindex [asked {land 13.0}] 0 2]}
testkit same "muted: the level 0" [told {::s::mute 1}] {{level 0}}
testkit same "and nothing more" [asked jump] {}
::s::leg 4
testkit same "heard again, with the music of now" [told {::s::mute 0}] [list "level $::kinesinrun::sound::Level" "music 4"]
testkit same "the choice is kept" [::kinesinrun::records::choice sound 1] 1

::s::stop
until {[lindex [lines] end] eq "quit"}
testkit same "stopped it is told to go" [list [lindex [lines] end] [::s::state]] {quit off}

# it dies in the middle, or is not there, or says that it cannot
set log {}
set said 0
set ::kinesinrun::sound::Changed {incr ::said}
set ::kinesinrun::sound::Command [list /bin/sh -c "echo ready; sleep 0.1; exit 1"]
::s::start
until {[::s::state] eq "failed"}
testkit same "a player that dies: failed, said once, and to the game, which was told it was ready" [list [::s::state] [llength $log] $said] {failed 1 2}
testkit same "and the game goes on" [catch { for {set i 0} {$i < 50} {incr i} { ::s::heard jump {combo 0} }; ::s::leg 2; ::s::mute 1; ::s::mute 0; ::s::stop }] 0
set log {}
foreach cmd [list /no/such/program [list /bin/sh -c "echo error no device; sleep 5"]] {
    set ::kinesinrun::sound::Command $cmd
    ::s::start
    until {[::s::state] eq "failed"}
    testkit same "a player that cannot play ($cmd)" [::s::state] failed
    ::s::stop
}
testkit same "said once each" [llength $log] 2

# the files
set dir [file join $::plugintest::root sounds]
set all 0; set clipped {}; set sizes {}
foreach f [lsort [glob -nocomplain -directory $dir *.wav]] {
    incr all [file size $f]
    set ch [open $f rb]; set data [read $ch]; close $ch
    binary scan [string range $data 44 end] s* v
    foreach q $v { if {$q > 32000 || $q < -32000} { lappend clipped [file tail $f]; break } }
    if {[string match music* [file tail $f]]} { lappend sizes [llength $v] }
}
testkit same "no sound is clipped" $clipped {}
testkit check "all together at most 5 MB ($all)" {$all > 0 && $all <= 5000000}
testkit same "four layers of music, equally long" [list [llength $sizes] [llength [lsort -unique $sizes]]] {4 1}
testkit same "every sound the game asks for is there" [lmap n [::kinesinrun::sound::names] { if {[file exists [file join $dir $n.wav]]} continue; set n }] {}
file delete $heard
testkit done -min 35
