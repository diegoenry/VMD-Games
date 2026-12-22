# T0 · The driver: screens, keys, the stick, pausing, and what is kept. The clock is moved by hand.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin drive
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-di-[pid]-[clock clicks]"]
package require druginvaders
set ::druginvaders::sound::Command {}
set ::druginvaders::pad::Command {}
set ::druginvaders::drive::Auto 0
# (named one by one: VMD 2.1 has a gamepad of its own)
foreach n {on off start stop press release stick status state run sound calm lost_focus} { namespace import ::druginvaders::drive::$n }
set heard {}
set token [on {apply {{what args} { lappend ::heard $what [lindex $args 0] }}}]
proc ms {n} { for {set i 0} {$i < $n} {incr i 16} { run 0.0167 } }
proc st {args} { dict get $::druginvaders::drive::St {*}$args }
proc tap {k} { press $k; release $k }

testkit same "closed at first" [list [state] [dict get [status] state]] {closed closed}
press go
testkit same "a key does nothing then" [state] closed
start 0
testkit same "it opens at its title" [state] title
tap right; tap right; tap right; tap left
testkit same "left and right choose the level, round and round" $::druginvaders::drive::Level 2
stick 0.9 0; stick 0.95 0
testkit same "the stick does too, once for each lean" $::druginvaders::drive::Level 0
stick 0.1 0; stick -0.8 0; stick 0 0; tap right
testkit same "and back" $::druginvaders::drive::Level 0
tap A
testkit same "A begins: what is coming" [list [state] [::druginvaders::drive::choosing]] {brief 0}
tap A
testkit same "the A that began does not skip it" [state] brief
ms 400; press A; stick 1 0; press up
testkit same "a Cadet's drugs are loaded: A goes on" [state] play
ms 300
testkit same "that A, still held, fires nothing" [list [st shots] [st held]] {{} {}}
testkit check "a stick and a key held since before do steer" {[st x] > 700 && [st y] < 560}
release A; release up; stick 0 0; dict set ::druginvaders::drive::St x 640.0
press right; ms 300
testkit check "held, a key moves the ship" {[st x] > 700}
release right; set x [st x]; ms 100
testkit near "let go, it stands" [st x] $x 0.01
stick 0.5 0; ms 200; set half [expr {[st x] - $x}]; set x [st x]; stick 1.0 0; ms 200
testkit check "the stick moves it as far as it is pushed" {$half > 10 && [st x] - $x > 1.6 * $half}
stick 0.1 0.1; set x [st x]; ms 100
testkit near "near its middle it is still" [st x] $x 0.01
# (looked at before it can hit anything: each run has its own wave)
press Y; ms 16
testkit check "a button held fires" {[llength [st shots]] > 0}
lost_focus
testkit same "the keyboard gone: a pause, and no key held" [list [state] $::druginvaders::drive::Down] {paused {}}
set t [st t]; ms 200
testkit same "in which nothing moves" [st t] $t
tap A; tap B
testkit same "a button still being hammered ends no pause" [state] paused
ms 400; tap B
testkit same "B never ends the run: it is a fire button" [state] paused
tap pause
testkit same "and on" [state] play
press dodge; ms 20
testkit check "a dodge" {[st dash] > 0}
release dodge

# the controller
::druginvaders::drive::PadIs connected
::druginvaders::drive::PadSays down X; ms 60
testkit same "a controller's button is a key" [st held] X
::druginvaders::drive::PadIs waiting
testkit same "the controller gone: a pause" [state] paused
::druginvaders::drive::PadSays down MENU
testkit same "Menu goes on" [state] play
::druginvaders::drive::PadIs connected
testkit same "words are for what was used last: the controller" $::druginvaders::drive::Used pad
lost_focus
testkit same "which plays on in another window" [state] play
::druginvaders::drive::keyed left 1; ::druginvaders::drive::keyed left 0
testkit same "then a key" $::druginvaders::drive::Used keys
::druginvaders::drive::PadSays stick 0.04 0.02
testkit same "a stick that trembles is not used" $::druginvaders::drive::Used keys
lost_focus
testkit same "now a lost window pauses, controller or not" [state] paused
tap pause
::druginvaders::drive::PadIs waiting
if {[state] eq "paused"} { tap pause }

# a slow computer: no jump, the game is slower
set t [st t]; run 0.1; run 0.1
testkit check "a late picture is no leap" {[st t] - $t < 0.18}

# to the end of a stage
dict set ::druginvaders::drive::St coming {}
dict set ::druginvaders::drive::St enemies {}
ms 50
testkit same "the last one gone: a moment first" [state] ending
ms 1700
testkit same "then the card" [state] clear
tap A
testkit same "which a hammered button does not skip" [state] clear
start 1; tap go; ms 400
testkit same "a Pilot loads the drugs" [::druginvaders::drive::choosing] 1
tap right; press B; release B
testkit same "the drug pointed at goes on the button pressed" [st slots B] indinavir
tap go; ms 100
testkit same "begun" [state] play
dict set ::druginvaders::drive::St score 777
dict set ::druginvaders::drive::St hearts 1
set ev {}; ::druginvaders::rules::Hurt ::druginvaders::drive::St ev
ms 1700
testkit same "out of hearts" [list [state] $::druginvaders::drive::Record] {over 1}
testkit same "kept" [druginvaders records] {2 {score 777 medal none share 0 stage 1}}
tap A
testkit same "the card waits a moment" [state] over
ms 600; tap A
testkit same "on from the same stage" [list [state] [st score] [st hearts]] {brief 388 4}
ms 400; tap back
testkit same "or back to the title" [state] title
calm 1
testkit same "calm is kept" [list [calm] [dict get [druginvaders status] calm]] {1 on}
calm 0
stop
testkit same "closed" [list [state] $::druginvaders::drive::Timer] {closed {}}
testkit check "who listens was told" {"state" in $heard && "frame" in $heard}
off $token

# the clock of its own
set ::druginvaders::drive::Auto 1
start 0
::plugintest::settle 400
testkit check "it goes by itself" {$::druginvaders::drive::Since > 0.2}
stop
set n [llength [after info]]
testkit check "and leaves nothing behind" {$n <= 1 && [state] eq "closed"}
::druginvaders::drive::stop
set ::druginvaders::pad::State waiting
stop
testkit same "closing with no game open lets the controller's helper go too" [::druginvaders::pad::state] off
# VMD 2.1 turns its view with the same controller (here by a stand-in for its command)
set ::vmds {}
if {[info commands ::gamepad] ne ""} { rename ::gamepad ::vmds_gamepad }
proc ::gamepad {args} { lappend ::vmds $args; if {$args eq "status"} { return "built 1 connected 1" } }
start 0
testkit same "played with the keyboard, VMD keeps the controller" [lsearch -all -inline $::vmds o*] {}
::druginvaders::drive::PadIs connected
::druginvaders::drive::PadIs waiting
::druginvaders::drive::PadIs connected
testkit same "a controller is the game's alone" [lsearch -all -inline $::vmds o*] off
stop
testkit same "and VMD's again when it is closed" [lsearch -all -inline $::vmds o*] {off on}
stop
testkit same "once" [lsearch -all -inline $::vmds o*] {off on}
rename ::gamepad {}
if {[info commands ::vmds_gamepad] ne ""} { rename ::vmds_gamepad ::gamepad }
testkit done -min 46
