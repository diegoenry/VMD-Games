# T2 · The panel (tclsh with Tk on VMDKit's stubs, and VMD with a window): the menu entry,
# the parts, every key once, Enter and Space not acting twice, the 3D window's keys, the
# panel closed in the middle of a game leaving VMD as it was. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-window-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
package require odyssey
testkit begin window
set ::odyssey::drive::Timer 0
set ::odyssey::sound::Command ""
set w .odyssey2
proc S {k} { set ::odyssey::gui::S($k) }
proc settle {{ms 100}} { ::plugintest::settle $ms }
# The keyboard given to another window of ours, one that is shown (a withdrawn one cannot have it).
proc elsewhere {} {
    if {![winfo exists .elsewhere]} { toplevel .elsewhere; settle }
    focus -force .elsewhere
    settle
}
# 1 when the panel has the keyboard. Another program in front has it for all of us (focus is
# then ""): nothing to see. A window of ours that has it instead is named, and fails.
proc keyboard {} {
    set f [focus]
    if {$f eq ""} { puts "NOTE another program is in front: who has the keyboard is not seen" }
    if {$f eq "" || [string match $::w* $f]} { return 1 }
    return $f
}
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
if {$::invmd} { testkit check "in VMD's menu" {"odyssey2" in [menu list]} } else {
    testkit check "in VMD's menu" {[string match "*Visualization/Odyssey*" [::vmdkit::stubs::calls vmd_install_extension]]}
}

testkit same "shown" [odyssey gui] $w
settle 200
testkit same "its parts" [lmap k {level play lab stop sound calm pad best keys} { winfo exists [S $k] }] {1 1 1 1 1 1 1 1 1}
testkit same "idle" [list [[S play] cget -text] [[S stop] instate disabled] [[S lab] instate disabled]] {Play 1 1}
testkit check "it fits 1280 x 720 ([winfo reqwidth $w] x [winfo reqheight $w])" {[winfo reqwidth $w] < 1200 && [winfo reqheight $w] < 640}
testkit same "three difficulties, the second chosen" [list [[S level] cget -values] [[S level] current]] {{Cadet Pilot Ace} 1}

# the panel's bindings run as a key would run them (see RaceTrack's window test); returns
# 1 when the key goes no further, so that a focused button does not act as well
# (the bindings are taken off the panel: it has the keyboard, and what someone types while
# the tests run would be played too)
set ::pressed {}
foreach event {KeyPress KeyRelease} { set ::Bound($event) [bind OdysseyKeys <$event>]; bind OdysseyKeys <$event> {} }
testkit check "the panel has its keys" {$::Bound(KeyPress) ne "" && $::Bound(KeyRelease) ne ""}
proc key {sym} {
    set code [catch { uplevel #0 [string map [list %K $sym] $::Bound(KeyPress)] }]
    return [expr {$code == 3}]
}
proc up {sym} { uplevel #0 [string map [list %K $sym] $::Bound(KeyRelease)]; settle 45 }
testkit same "with no game, Enter and Space are the button's" [list [key Return] [up Return] [key space] [up space]] {0 {} 0 {}}
testkit same "every part hears the keys" [lsearch -all -inline -not [lmap x [::vmdgames::hotkeys::below $w] { expr {[lindex [bindtags $x] 0] eq "OdysseyKeys"} }] 1] {}

rename ::odyssey::drive::press ::odyssey::drive::press_
proc ::odyssey::drive::press {k} { lappend ::pressed $k }
proc ::odyssey::gui::Open {} { return 1 }
proc ::odyssey::gui::Running {} { return 1 }
foreach {syms does} {{Left} left {Right} right {Up} up {Down} down {d D space} act {f F} faster {b B} slower {g G} focus {p P} pause {i I} lab {Return KP_Enter} go 1 1 2 2 3 3} {
    foreach sym $syms {
        set ::pressed {}
        set stops [key $sym]
        up $sym
        testkit same "$sym: $does, and goes no further" [list $::pressed $stops] [list $does 1]
    }
}
set ::pressed {}
key Left; key Left; key Left; up Left
testkit same "held, an arrow goes on" $::pressed {left left left}
set ::pressed {}
key d; key d; key d; up d; key Return; key Return; up Return; key p; key p; up p
testkit same "held, the others act once" $::pressed {act go pause}
set ::pressed {}
key d; uplevel #0 $::Bound(KeyRelease); up d; key d; up d
testkit same "let go and pressed again" $::pressed {act act}
set ::pressed {}
proc ::odyssey::gui::Running {} { return 0 }
key Left; key Left; key Left; up Left
testkit same "held, an arrow goes on only while something moves" $::pressed {left}
proc ::odyssey::gui::Running {} { return 1 }
set ::pressed {}
key d; up d; key d; up d
# a key typed by someone else meanwhile
event generate $w <KeyPress-d>
settle 30
testkit same "another key is not the game's" [list [key x] [llength $::pressed]] {0 2}
elsewhere
set ::pressed {}
::odyssey::from_display Right
settle
testkit same "a key of the 3D window acts, and gives the panel the keyboard" [list $::pressed [keyboard]] {right 1}
rename ::odyssey::drive::press {}
rename ::odyssey::drive::press_ ::odyssey::drive::press
proc ::odyssey::gui::Open {} { expr {[dict get [odyssey status] state] ne "closed"} }
proc ::odyssey::gui::Running {} { expr {[dict get [odyssey status] state] in {flight title lab}} }

testkit check "a key with Command is not the game's" {[bind OdysseyKeys <Command-KeyPress>] ne ""}
set ::odyssey::sound::State failed
::odyssey::gui::Heard sound
testkit same "sound that cannot play is said" [list [[S sound] cget -text] [[S sound] instate disabled]] [list "No sound on this computer" 1]
set ::odyssey::sound::State off
::odyssey::gui::Heard sound
testkit same "and that it can" [list [[S sound] cget -text] [[S sound] instate disabled]] [list "Sound and music" 0]
[S calm] invoke
[S sound] invoke
testkit same "the boxes act" [list [odyssey calm] [odyssey sound]] {on off}
set ::odyssey::pad::Command [list /bin/sh -c "echo ready; echo connected Stand-in; while read l; do :; done"]
[S pad] invoke
for {set i 0} {$i < 40 && [odyssey gamepad] ne "connected"} {incr i} { settle 50 }
testkit same "a controller, when asked for" [list [odyssey gamepad] [S v,pad]] {connected 1}
[S pad] invoke
testkit same "and not" [list [odyssey gamepad] [S v,pad]] {off 0}
set ::odyssey::pad::Command /no/such/helper
[S pad] invoke
testkit same "one that cannot be had: the box says so" [list [odyssey gamepad] [S v,pad]] {failed 0}
[S pad] invoke
[S pad] invoke
set ::odyssey::pad::Command {/bin/cat}
key n; up n
testkit same "with no game N is not a key" [odyssey sound] off
[S sound] invoke
[S calm] invoke
if {!$::invmd} {
    destroy $w
    settle
    testkit same "closed" [winfo exists $w] 0
    testkit same "no error in the background" $::bgerrors {}
    testkit done -min 38
    return
}

package require vmdkit::sandbox
set mine [mol new]
set before [vmdkit sandbox state]
set was [user list keys]
set now 1000.0
proc go {secs} { while {$secs > 0} { set secs [expr {$secs - 0.02}]; set ::now [expr {$::now + 20}]; ::odyssey::drive::tick $::now } }
proc st {k} { dict get [odyssey status] $k }
[S level] current 2
event generate [S level] <<ComboboxSelected>>
settle
testkit same "choosing a difficulty starts nothing" [st state] closed
[S play] invoke
settle
testkit same "Play: its title, and the keyboard is the panel's" [list [st state] [st difficulty] [keyboard]] {title 3 1}
key 1; up 1
testkit same "1: Cadet, in the panel too" [list [st difficulty] [[S level] current]] {1 0}
[S level] current 1
event generate [S level] <<ComboboxSelected>>
settle
testkit same "chosen in the panel, shown on the screen" [st difficulty] 2
key Return; up Return
for {set i 0} {$i < 200 && [st state] ne "flight"} {incr i} { go 0.1 }
go 1
testkit same "Enter: flying" [list [st state] [[S play] cget -text]] {flight Pause}
[S lab] invoke
testkit same "the lab" [list [st state] [[S play] cget -text] [[S lab] instate disabled]] {lab Back 1}
key i; up i
testkit same "and back, paused" [st state] paused
[S play] invoke
key n; up n
key c; up c
testkit same "N and C, and their boxes" [list [odyssey sound] [odyssey calm] [S v,sound] [S v,calm]] {off on 0 1}
[S play] invoke
testkit same "Pause" [list [st state] [[S play] cget -text]] [list paused "Go on"]
[S play] invoke
testkit same "Go on" [st state] flight
elsewhere
set esc ""
foreach k [user list keys] { if {[lindex $k 0] eq "Escape"} { set esc [lindex $k 1] } }
uplevel #0 $esc
settle
testkit same "Escape in the 3D window: paused, the panel has the keyboard" [list [st state] [keyboard]] {paused 1}
[S stop] invoke
settle
testkit same "Stop: VMD as it was" [list [st state] [vmdkit sandbox diff $before [vmdkit sandbox state]] [string equal $was [user list keys]] [[S play] cget -text]] {closed {} 1 Play}
[S play] invoke
key Return; up Return
go 1
destroy $w
settle
testkit same "the panel closed in a flight: the same" [list [st state] [vmdkit sandbox diff $before [vmdkit sandbox state]] [string equal $was [user list keys]]] {closed {} 1}
testkit same "opened again" [list [odyssey gui] [st state]] [list $w closed]
settle
destroy $w
testkit same "no error in the background" $::bgerrors {}
testkit done -min 54
