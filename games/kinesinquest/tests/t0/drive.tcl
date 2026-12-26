# T0 · The driver: screens, keys, the controller, pausing, and what is kept. The clock is moved by hand.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin drive
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-kq-[pid]-[clock clicks]"]
package require kinesinquest
source [file join $::plugintest::root tests pilot.tcl]
set ::kinesinquest::sound::Command {}
set ::kinesinquest::pad::Command {}
set D ::kinesinquest::drive
set ${D}::Auto 0
# (named one by one: VMD 2.1 has a gamepad of its own)
foreach n {on off start stop press release state run calm lost_focus} { namespace import ::kinesinquest::drive::$n }
set heard {}
set token [on {apply {{what args} { lappend ::heard $what }}}]
proc ms {n} { for {set i 0} {$i < $n} {incr i 16} { run 0.0167 } }
proc st {args} { dict get $::kinesinquest::drive::St {*}$args }
proc tap {k} { press $k; release $k }

testkit same "closed at first; a key does nothing" [list [state] [press go] [state]] {closed {} closed}
start
testkit same "open, at its title" [state] title
press jump
testkit same "a jump begins" [state] play
testkit same "and is not a jump in the level" $::kinesinquest::drive::Now {}
ms 100; testkit same "it stands" [st ground] 1
release jump; press right; ms 500
testkit check "right runs" {[st x] > 200}
press jump; release jump; ms 32
testkit check "a tap shorter than a picture still jumps" {![st ground]}
release right; ms 900
lost_focus
testkit same "the keyboard gone: a pause" [list [state] $::kinesinquest::drive::Down] {paused {}}
set t [st t]; ms 300
testkit same "in which nothing moves" [st t] $t
tap go
testkit same "and on" [state] play
tap pause; tap jump
testkit same "a jump key still hammered ends no pause" [state] paused
ms 500; tap jump
testkit same "later it does" [list [state] [st ground]] {play 1}
set t [st t]; run 0.1; run 0.1
testkit check "a late picture is no leap" {[st t] - $t < 0.18}

# the controller
::kinesinquest::drive::PadIs connected
::kinesinquest::drive::PadSays stick 1 0
testkit same "the stick runs" $::kinesinquest::drive::Stick 1.0
::kinesinquest::drive::PadSays stick 0.1 0.9
testkit same "up and down it does nothing" $::kinesinquest::drive::Stick 0.0
::kinesinquest::drive::PadSays down A; ms 32
testkit check "A jumps" {![st ground]}
lost_focus
testkit same "with the controller the game plays on in another window" [state] play
::kinesinquest::drive::PadIs waiting
testkit same "the controller gone: a pause" [state] paused
::kinesinquest::drive::PadSays down MENU
testkit same "Menu goes on" [state] play
::kinesinquest::drive::keyed left 1; ::kinesinquest::drive::keyed left 0

::kinesinquest::drive::PadSays stick 0.3 0.9; ms 500
testkit same "the stick held down ducks" [list [st ground] [st down]] {1 1}
::kinesinquest::drive::PadSays stick 1 0; dict set ::kinesinquest::drive::St atp 5; ::kinesinquest::drive::PadSays down RT; ms 300
testkit same "RT boosts" [list [st down] [st fast]] {0 1}
::kinesinquest::drive::PadSays up RT; ::kinesinquest::drive::PadSays stick 0 0

# the end, reached
set v $::kinesinquest::drive::St; foreach {k x} [list x [expr {[dict get $v goal] - 100}] y 576.0 vx 0.0 vy 0.0 big 1 secrets {a b} foes {}] { dict set v $k $x }; set ::kinesinquest::drive::St $v
press right; ms 600; release right
testkit same "at the synapse: a moment first" [state] ending
ms 1800
testkit same "then the card" [state] clear
testkit same "kept" [dict get [kinesinquest records] 1 medal] silver
ms 400; tap go
testkit same "and on, to the next level" [list [state] [st level] [st score]] {play 1 0}
dict set ::kinesinquest::drive::St lives 1; dict set ::kinesinquest::drive::St y 790.0; dict set ::kinesinquest::drive::St ground 0; ms 2500
testkit same "out of lives" [state] over
ms 500; tap back
testkit same "back to the title" [state] title
tap left; tap left; set first $::kinesinquest::drive::Level; tap right; tap right; tap right
testkit same "there a level is chosen: the first, or one after a level that was finished" [list $first $::kinesinquest::drive::Level] {0 1}
::kinesinquest::drive::PadSays stick -1 0; ::kinesinquest::drive::PadSays stick -0.9 0; ::kinesinquest::drive::PadSays stick 0 0
testkit same "with the stick too" $::kinesinquest::drive::Level 0
kinesinquest play 4; start
testkit same "a level played by its number is not opened by that: the title has the last open one" $::kinesinquest::drive::Level 1
kinesinquest play 4; start; kinesinquest records clear; tap left
testkit same "the records cleared, there is a way back to the first" $::kinesinquest::drive::Level 0
calm 1
testkit same "calm is kept" [dict get [kinesinquest status] calm] on
calm 0
testkit err "a key that is none" { press fly } "*no key \"fly\"*"
stop
testkit same "closed" [list [state] $::kinesinquest::drive::Timer] {closed {}}
testkit check "who listens was told" {"state" in $heard && "frame" in $heard && "pad" in $heard}
off $token

# every event there is, small and big, heard and felt; what is said to the player is written down
start
press go; release go
kinesinquest sound on
set said {}
rename ::kinesinquest::sound::Say ::kinesinquest::sound::Says
proc ::kinesinquest::sound::Say {line} { lappend ::said $line }
set wrong {}
foreach big {0 1} {
    dict set ::kinesinquest::drive::St big $big
    foreach what [dict keys $::kinesinquest::sound::SOUNDS] {
        set said {}
        if {[catch { ::kinesinquest::drive::Felt [list $what 100 100 1] } err]} { lappend wrong "$what: $err" }
        if {[lsearch $said "play *"] < 0} { lappend wrong "$what: silent" }
        if {$what eq "grab"} { lappend music [lsearch -inline $said "music *"] }
    }
}
testkit same "every event is heard and felt, small and big" $wrong {}
testkit same "the music is fuller with a cargo" $music {{music 2} {music 4}}
rename ::kinesinquest::sound::Say {}
rename ::kinesinquest::sound::Says ::kinesinquest::sound::Say
stop

# the clock of its own
set ::kinesinquest::drive::Auto 1
start
::plugintest::settle 400
testkit check "it goes by itself" {$::kinesinquest::drive::Since > 0.2}
stop
testkit same "and stops" $::kinesinquest::drive::Timer {}
# VMD 2.1 turns its view with the same controller (here by a stand-in for its command)
set ::vmds {}
if {[info commands ::gamepad] ne ""} { rename ::gamepad ::vmds_gamepad }
proc ::gamepad {args} { lappend ::vmds $args; if {$args eq "status"} { return "built 1 connected 1" } }
start
::kinesinquest::drive::PadIs connected
stop; stop
testkit same "a controller is the game's alone, and VMD's again after" [lsearch -all -inline $::vmds o*] {off on}
rename ::gamepad {}
if {[info commands ::vmds_gamepad] ne ""} { rename ::vmds_gamepad ::gamepad }
testkit done -min 40
