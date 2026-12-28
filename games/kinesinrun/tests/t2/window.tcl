# T2 · The panel (tclsh with Tk on VMDKit's stubs, and VMD with a window): the menu entry,
# the parts, every key once, Enter and Space not acting twice, the 3D window's keys, the
# panel closed in the middle of a game leaving VMD as it was. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-window-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
package require kinesinrun
testkit begin window
set ::kinesinrun::drive::Timer 0
set ::kinesinrun::sound::Command ""
set w .kinesinrun
proc S {k} { set ::kinesinrun::gui::S($k) }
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
if {$::invmd} { testkit check "in VMD's menu" {"kinesinrun_tk" in [menu list] || "kinesinrun" in [menu list]} } else {
    testkit check "in VMD's menu" {[string match "*Visualization/Kinesin Run*" [::vmdkit::stubs::calls vmd_install_extension]]}
}

testkit same "shown" [kinesinrun gui] $w
settle 200
testkit same "its parts" [lmap k {circuit play stop sound calm best keys} { winfo exists [S $k] }] {1 1 1 1 1 1 1}
testkit same "idle" [list [[S play] cget -text] [[S stop] instate disabled]] {Play 1}
testkit check "it fits 1280 x 720 ([winfo reqwidth $w] x [winfo reqheight $w])" {[winfo reqwidth $w] < 1200 && [winfo reqheight $w] < 640}
testkit same "six circuits to choose from" [llength [[S circuit] cget -values]] 6
# the panel is the shared part: a line at its foot, tips, a least size
testkit same "the line at the foot says what to do" [$w.all.status cget -text] "Play opens the game in VMD's window."
set wide [winfo reqwidth $w]
::kinesinrun::gui::PanelStatus $w [string repeat "a long line " 40]
settle 100
testkit same "a long line does not widen the panel" [winfo reqwidth $w] $wide
::kinesinrun::gui::Follow
testkit check "it is never made smaller than its parts ([wm minsize $w])" {[lindex [wm minsize $w] 0] >= 396 && [lindex [wm minsize $w] 1] >= 150}
::kinesinrun::gui::TipShow [S stop]
settle 50
testkit same "a tip" [list [winfo exists $w.tip] [$w.tip.words cget -text]] {1 {Close the game: VMD as it was before it}}
::kinesinrun::gui::TipHide [S stop]
testkit same "and it goes" [winfo exists $w.tip] 0
testkit same "the first" [[S circuit] current] 0

# the panel's bindings run as a key would run them (see RaceTrack's window test); returns
# 1 when the key goes no further, so that a focused button does not act as well
# (the bindings are taken off the panel: it has the keyboard, and what someone types while
# the tests run would be played too)
set ::pressed {}
foreach event {KeyPress KeyRelease} { set ::Bound($event) [bind KinesinRunKeys <$event>]; bind KinesinRunKeys <$event> {} }
testkit check "the panel has its keys" {$::Bound(KeyPress) ne "" && $::Bound(KeyRelease) ne ""}
proc key {sym} {
    set code [catch { uplevel #0 [string map [list %K $sym] $::Bound(KeyPress)] }]
    return [expr {$code == 3}]
}
proc up {sym} { uplevel #0 [string map [list %K $sym] $::Bound(KeyRelease)]; settle 45 }
testkit same "with no game, Enter and Space are the button's" [list [key Return] [up Return] [key space] [up space]] {0 {} 0 {}}
testkit same "every part hears the keys" [lsearch -all -inline -not [lmap x [::vmdgames::hotkeys::below $w] { expr {[lindex [bindtags $x] 0] eq "KinesinRunKeys"} }] 1] {}

rename ::kinesinrun::drive::press ::kinesinrun::drive::press_
proc ::kinesinrun::drive::press {k} { lappend ::pressed $k }
proc ::kinesinrun::gui::Open {} { return 1 }
proc ::kinesinrun::gui::Running {} { return 1 }
foreach {syms does} {{Left a A} left {Right d D} right {Up w W j J space} jump {m M} mega {Down s S} land {f F} boost {p P} pause {v V} flyover {Return KP_Enter} go} {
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
key j; key j; key j; up j; key Return; key Return; up Return; key p; key p; up p
testkit same "held, the others act once" $::pressed {jump go pause}
set ::pressed {}
key j; uplevel #0 $::Bound(KeyRelease); up j; key j; up j
testkit same "let go and pressed again" $::pressed {jump jump}
set ::pressed {}
key j; up J; key j; up j
testkit same "let go with Shift held, and pressed again" $::pressed {jump jump}
set ::pressed {}
proc ::kinesinrun::gui::Running {} { return 0 }
key Left; key Left; key Left; up Left
testkit same "held, an arrow goes on only in a run" $::pressed {left}
proc ::kinesinrun::gui::Running {} { return 1 }
set ::pressed {}
key j; up j; key j; up j
# a key typed by someone else meanwhile
event generate $w <KeyPress-j>
settle 30
testkit same "another key is not the game's" [list [key x] [llength $::pressed]] {0 2}
elsewhere
set ::pressed {}
::kinesinrun::from_display Right
settle
testkit same "a key of the 3D window acts, and gives the panel the keyboard" [list $::pressed [keyboard]] {right 1}
rename ::kinesinrun::drive::press {}
rename ::kinesinrun::drive::press_ ::kinesinrun::drive::press
proc ::kinesinrun::gui::Open {} { expr {[dict get [kinesinrun status] state] ne "closed"} }
proc ::kinesinrun::gui::Running {} { expr {[dict get [kinesinrun status] state] eq "running"} }

testkit check "a key with Command is not the game's" {[bind KinesinRunKeys <Command-KeyPress>] ne ""}
set ::kinesinrun::sound::State failed
::kinesinrun::gui::Heard sound
testkit same "sound that cannot play is said" [list [[S sound] cget -text] [[S sound] instate disabled]] [list "No sound on this computer" 1]
set ::kinesinrun::sound::State off
::kinesinrun::gui::Heard sound
testkit same "and that it can" [list [[S sound] cget -text] [[S sound] instate disabled]] [list "Sound and music" 0]
[S calm] invoke
[S sound] invoke
testkit same "the boxes act" [list [kinesinrun calm] [kinesinrun sound]] {on off}
key n; up n
testkit same "with no game N is not a key" [kinesinrun sound] off
[S sound] invoke
[S calm] invoke
if {!$::invmd} {
    destroy $w
    settle
    testkit same "closed" [winfo exists $w] 0
    testkit same "no error in the background" $::bgerrors {}
    testkit done -min 43
    return
}

package require vmdkit::sandbox
set mine [mol new]
set before [vmdkit sandbox state]
set was [user list keys]
set now 1000.0
proc go {secs} { while {$secs > 0} { set secs [expr {$secs - 0.02}]; set ::now [expr {$::now + 20}]; ::kinesinrun::drive::tick $::now } }
proc st {k} { dict get [kinesinrun status] $k }
[S circuit] current 1
event generate [S circuit] <<ComboboxSelected>>
settle
testkit same "choosing a circuit starts nothing" [st state] closed
[S play] invoke
settle
testkit same "Play: its title, and the keyboard is the panel's" [list [st state] [st circuit] [keyboard]] {title 2 1}
key Right; up Right
testkit same "Right: the next, in the panel too" [list [st circuit] [[S circuit] current]] {3 2}
[S circuit] current 0
event generate [S circuit] <<ComboboxSelected>>
settle
testkit same "chosen in the panel, shown on the screen" [st circuit] 1
key Return; up Return
go 1
testkit same "Enter: running" [list [st state] [[S play] cget -text]] {running Pause}
key n; up n
key c; up c
testkit same "N and C, and their boxes" [list [kinesinrun sound] [kinesinrun calm] [S v,sound] [S v,calm]] {off on 0 1}
[S play] invoke
testkit same "Pause" [list [st state] [[S play] cget -text]] [list paused "Go on"]
[S play] invoke
testkit same "Go on" [st state] running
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
testkit same "the panel closed in a run: the same" [list [st state] [vmdkit sandbox diff $before [vmdkit sandbox state]] [string equal $was [user list keys]]] {closed {} 1}
testkit same "opened again" [list [kinesinrun gui] [st state]] [list $w closed]
settle
destroy $w
testkit same "no error in the background" $::bgerrors {}
testkit done -min 60
