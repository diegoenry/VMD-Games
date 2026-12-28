# T0 · The sound, with a stand-in for the program that plays: what is asked of it, that
# silence is silent, that a player that dies or is not there stops nothing; and the files.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-sound-[pid]-[clock clicks]"]
testkit begin sound
package require odyssey::rules
package require odyssey::sound
namespace eval ::s { namespace import ::odyssey::sound::* }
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
    ::odyssey::sound::Say "mark [incr ::mark]"
    until {[lindex [lines] end] eq "mark $::mark"}
    lrange [lines] $n end-1
}
proc asked {event {st {}}} { told [list ::s::heard $event [dict merge [dict create made 1 air 20.0 towing 0 course 0] $st]] }
set stand_in [list /bin/sh -c "echo ready; while read l; do echo \"\$l\" >> '$heard'; test \"\$l\" = quit && exit; done"]

set ::odyssey::sound::Command ""
::s::start
testkit same "without a player there is none" [::s::state] off
::s::heard {thrust 1 0} {made 0 air 20}
testkit same "and nothing goes wrong" [catch { ::s::leg 2; ::s::mute 1; ::s::mute 0; ::s::stop }] 0

set ::odyssey::sound::Command $stand_in
::s::start
until {[::s::state] eq "on"}
testkit same "ready" [::s::state] on
told {}
testkit check "the level is told first" {[string match "level *" [lindex [lines] 0]]}
foreach {event word} {
    {thrust 1 0} thrust faster faster slower slower {took log 1} item1 {took air 1} oxygen {took kite 4} kite
    {passed cell 0 2.0} pass {passed cell 0 0.2} near {through valve 1 0.4} gate {hit cell 0} hit lastshield last
    {decoy 1} decoy {nope aim} nope focus focus charge charge beat beat airlow alarm shrink shrink grow grow
    {leg gold} gold {leg clear} clear {again air} lose home win
} { testkit check "$event is heard" {[lsearch -glob [asked $event] "play $word*"] >= 0} }
testkit same "a layer of music more, the further it goes; Kite's is the fourth" [lmap i {0 1 2 3 4 5} t {0 0 0 0 0 1} { ::odyssey::sound::layers $i $t }] {1 2 2 3 3 4}
testkit check "Kite found: its theme from then on" {"music 4" in [asked {took kite 4}]}
testkit check "little air thins the music" {"music 1" in [asked airlow]}
testkit same "with Kite on the cable its theme stays" [lsearch -glob [asked airlow {towing 1 air 7.9}] "music *"] -1
testkit check "air again: the leg's music again" {"music 3" in [asked {took air 1} {air 13.0 course 5}]}
testkit same "too little of it: still thin" [lsearch -glob [asked {took air 1} {air 7.0 course 5}] "music *"] -1
testkit check "and the heart is quicker" {[lsearch -glob [asked beat {air 5.0}] "play beats*"] >= 0}
testkit check "a hit dips it" {[lsearch -glob [asked {hit cell 0}] "dip*"] >= 0}
testkit same "each thing recovered a note higher" [lmap n {1 2 3 4 9} { lindex [asked {took log 1} [list made $n]] 0 1 }] {item1 item2 item3 item4 item4}
testkit same "a Focus: everything lower, once" [told { ::odyssey::sound::dimmed 1; ::odyssey::sound::dimmed 1 }] [list "level [format %.4f [expr {$::odyssey::sound::Level * 0.45}]]"]
testkit same "and back" [told { ::odyssey::sound::dimmed 0; ::odyssey::sound::dimmed 0 }] [list "level [format %.4f $::odyssey::sound::Level]"]
testkit same "muted: the level 0" [told {::s::mute 1}] {{level 0}}
testkit same "and nothing more" [asked faster] {}
::s::leg 4
testkit same "heard again, with the music of now" [told {::s::mute 0}] [list "level $::odyssey::sound::Level" "music 4"]
testkit same "the choice is kept" [::odyssey::records::choice sound 1] 1

::s::stop
until {[lindex [lines] end] eq "quit"}
testkit same "stopped it is told to go" [list [lindex [lines] end] [::s::state]] {quit off}

# it dies in the middle, or is not there, or says that it cannot
set log {}
set said 0
set ::odyssey::sound::Changed {incr ::said}
set ::odyssey::sound::Command [list /bin/sh -c "echo ready; sleep 0.1; exit 1"]
::s::start
until {[::s::state] eq "failed"}
testkit same "a player that dies: failed, said once, and to the game, which was told it was ready" [list [::s::state] [llength $log] $said] {failed 1 2}
testkit same "and the game goes on" [catch { for {set i 0} {$i < 50} {incr i} { ::s::heard {thrust 1 0} {made 0 air 20} }; ::s::leg 2; ::s::mute 1; ::s::mute 0; ::s::stop }] 0
set log {}
foreach cmd [list /no/such/program [list /bin/sh -c "echo error no device; sleep 5"]] {
    set ::odyssey::sound::Command $cmd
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
testkit same "every sound the game asks for is there" [lmap n [::odyssey::sound::names] { if {[file exists [file join $dir $n.wav]]} continue; set n }] {}
file delete $heard
testkit done -min 35
