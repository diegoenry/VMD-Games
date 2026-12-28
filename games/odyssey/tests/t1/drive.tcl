# T1 · The game's clock in VMD, with the time given by hand (Timer 0): the title that is the
# practice, keys, a gap, a hit, the shrink that is lost, things the user deletes.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source -encoding utf-8 [file join $::plugintest::root tests drive.tcl]
testkit begin drive
set mine [mol new]
set before [vmdkit sandbox state]

testkit same "closed at first" [st state] closed
testkit same "a key does nothing then" [list [catch { press left act go 1 }] [st state] [molinfo list]] [list 0 closed $mine]

set heard {}
set token [::d::on [list apply {{what args} { lappend ::heard [list $what {*}$args] }}]]
::d::start 1 5
testkit same "the title" [list [st state] [st level]] {title 1}
go 1
set x0 [st x]
press right right
go 0.4
testkit check "Finch answers the arrows there ([st x])" {[st x] > $x0 + 1}
for {set i 0} {$i < 30} {incr i} { press right up; go 0.1 }
testkit same "and nothing can be hit" [list [st state] [st lives] [lsearch -index 0 $heard hit]] {title 3 -1}
press 3
testkit same "3 is Ace" [list [st level] [st state]] {2 title}
press 2
set waited [begin_run]
testkit same "D starts, once both worlds stand ($waited s)" [list [st state] [st index] [expr {$waited < 2}] [expr {[st s] < 1}]] {flight 0 1 1}
testkit same "started once" [llength [lsearch -all $heard {state flight}]] 1
set s0 [st s]
go 1.0
testkit near "a second is a second of the leg" [expr {[st s] - $s0}] 4.45 0.7

set s0 [st s]
set now [expr {$now + 5000}]
::d::tick $now
testkit check "after a gap of 5 s it moves 0.1 s ([expr {[st s] - $s0}] units)" {[st s] - $s0 < 0.55 && [st s] > $s0}

press pause
set s0 [st s]
set y0 [st vy]
go 0.5
press up
testkit same "paused it stands, and is not steered" [list [st state] [st s] [st vy]] [list paused $s0 $y0]
press pause
go 0.1
testkit check "and goes on" {[st state] eq "flight" && [st s] > $s0}

set drawn [::odyssey::drive::Between {s 1.0 x 0.0 y 2.0 seconds 0.0 lives 3} {s 2.0 x 1.0 y 1.0 seconds 1.0 lives 2} 0.25]
testkit same "the picture is between two steps" [lmap k {s x y seconds lives} { dict get $drawn $k }] {1.25 0.25 1.75 0.25 2}

# a hit: the picture stands for 0.08 s
set heard {}
leap 0
lassign [lindex [st events] 0] - at x y
for {set i 0} {$i < 400 && [lsearch -index 0 $heard hit] < 0} {incr i} {
    # (steered into it)
    lassign [::odyssey::rules::thing [dict get $::odyssey::drive::S(run) st] [st next]] - - x y
    foreach k {x y} v [list $x $y] { dict set ::odyssey::drive::S(run) st $k $v }
    go 0.016
}
testkit check "a hit is said" {[lsearch -index 0 $heard hit] >= 0}
set s0 [st s]
go 0.07 0.01
testkit near "it stands for 0.08 s" [st s] $s0 1e-9
go 0.05 0.01
testkit check "and goes on" {[st s] > $s0}

# the air gives out in the shrink: the view stops, the leg is flown again in a whole vessel
leap 2 s 84.0 route shelter made 1 air 0.3
go 0.1
testkit check "in the shrink" {[::odyssey::world::part [dict get $::odyssey::drive::S(run) st]] > 0.4}
go 0.5
testkit same "lost there: the card says why" [list [st state] [st at] [dict get [st last] why]] {card retry air}
set s0 $::odyssey::drive::S(coast)
go 1.0
testkit same "the view stands" $::odyssey::drive::S(coast) $s0
press act
go 0.05
set cell [molinfo [::odyssey::stage::id crowd/0] get drawn]
set wall [molinfo [::odyssey::stage::id vessel/0] get drawn]
testkit same "D: the leg again, in the vessel, whole" [list [st state] [st index] $cell $wall [expr {[st s] < 1}] [lindex [molinfo [::odyssey::stage::id vessel/0] get scale_matrix] 0 0 0]] {flight 2 0 1 1 1}
# no air tank: no shrink
leap 2 s 84.0 route shelter made 0 air 9
go 0.2
testkit same "without a tank there is no shrink" [molinfo [::odyssey::stage::id crowd/0] get drawn] 0
until card 6
testkit same "and the leg is lost for it" [dict get [st last] why] objective

# slow pictures: the crowd is thinned, once, and only for that
press act
leap 3
go 3 0.1
testkit same "a computer that is slow, or a window out of view, is not told apart from a gap" $::odyssey::cell::Thin 0
go 3 0.05
testkit same "50 ms a picture: the second layer goes" $::odyssey::cell::Thin 1

# a listener that fails is logged and the game goes on
set log {}
::vmdgames::arcade::say_to [list apply {{level text} { lappend ::log $text }}]
set bad [::d::on [list error "no good"]]
go 0.2
testkit check "a listener that fails stops nothing" {[st state] eq "flight" && [string match "*no good*" [lindex $log 0]]}
::d::off $bad
::vmdgames::arcade::say_to ""

# a Focus: the colours cool, and come back with its end
proc tissue {} { lmap k {wall crowdA} { colorinfo rgb [::odyssey::stage::hue $k] } }
set warm [tissue]
leap 3
press focus
go 0.1
set cold [tissue]
testkit check "a Focus cools the colours" {[lindex $cold 0 0] < 0.8 * [lindex $warm 0 0] && [lindex $cold 0 2] > 1.5 * [lindex $warm 0 2] && [lindex $cold 1] ne [lindex $warm 1]}
press pause
go 0.1
testkit same "a pause leaves them so" [tissue] $cold
press pause
until none 8
testkit same "its end brings them back" [list [expr {[st focus] <= 0}] [tissue]] [list 1 $warm]

# the controller lost in Kite's scene: paused too; and it is not said of a later pause
leap 4
::odyssey::drive::To scene
set ::odyssey::drive::Pads connected
::odyssey::drive::Pad failed
testkit same "the controller gone in the scene: paused, and why" [list [st state] [st lost]] {paused 1}
::d::start 0 5
begin_run
press pause
testkit same "a later pause does not say it" [list [st state] [st lost]] {paused 0}
press pause

# a word of the last game is not said in the next
go 30 0.5
set ::odyssey::hud::S(t) 300.0
::odyssey::hud::heard {nope aim} [dict get $::odyssey::drive::S(run) st]
::d::stop
::d::start 0 5
begin_run
go 1.0
set texts [lmap i [graphics [::odyssey::stage::id hud] list] { set g [graphics [::odyssey::stage::id hud] info $i]; if {[lindex $g 0] ne "text"} continue; lindex $g 2 }]
testkit same "a new game begins without the old one's words" [list [lsearch $texts [::odyssey::story::nope aim]] [expr {[llength $texts] > 8}]] {-1 1}

# the user deletes things
mol delete [::odyssey::stage::id crowd/0]
testkit same "the crowd deleted ends the game quietly" [list [catch { go 0.05 }] [st state]] {0 closed}
testkit same "and VMD is as it was" [vmdkit sandbox diff $before [vmdkit sandbox state]] {}
::d::start 0 5
begin_run
foreach m [molinfo list] { mol delete $m }
testkit same "all of them, too" [list [catch { go 0.05 }] [st state] [molinfo list]] {0 closed {}}
::d::start 0 5
go 0.05
::d::stop
::d::stop
testkit same "stopped while it is built, and twice" [list [st state] [molinfo list]] {closed {}}
# --- a second of play: nothing in it that is slow in VMD (its lassign is a script procedure)
set ::slow {}
proc slow {call op} {
    # (only the game's own: its parts are in its namespace)
    if {[string match ::odyssey* [uplevel 1 {namespace current}]]} { lappend ::slow [lindex [info level -1] 0] }
}
::d::start 1 5
begin_run
go 0.3
trace add execution ::lassign enter slow
set s0 [st s]
go 1.0
trace remove execution ::lassign enter slow
testkit same "a second of play makes no lassign call of the game's" [list [expr {[st s] > $s0}] [lsort -unique $::slow]] {1 {}}
# (and the trace does see one)
trace add execution ::lassign enter slow
namespace eval ::odyssey::drive { lassign {1 2} ::seen_a ::seen_b }
trace remove execution ::lassign enter slow
testkit same "one would be seen" [llength $::slow] 1
::d::stop
testkit done -min 37
