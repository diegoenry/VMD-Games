# T2 · RaceTrack's window (tclsh with Tk, VMDKit's stubs standing in for
# VMD; and VMD with a window): the menu entry, the parts, the keys held as
# racetrack::keys says (an X11 repeat still held), the console followed. In
# VMD: Drive, Pause and Stop, the run board after a run, and the window
# closed mid-drive leaving the views as they were, with no error in the
# background. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-window-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
set ::printed {}
proc printed {call op} { lappend ::printed [lindex $call end] }
trace add execution ::puts enter printed
try { package require racetrack } finally { trace remove execution ::puts enter printed }
testkit begin window
set w .racetrack
proc S {k} { set ::racetrack::gui::S($k) }
proc settle {{ms 120}} { ::plugintest::settle $ms }
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
set ::racetrack::drive::Timer 0

if {$::invmd} {
    testkit check window_registers_menu {"racetrack" in [menu list]}
    testkit same window_registers_quietly [lsearch -all -inline $::printed "*could not*"] ""
} else {
    # (window_registers_quietly: the VMD tier, t2, checks it: VMD's vmd_install_extension requires the package again)
    testkit check window_registers_menu {[string match "*Visualization/RaceTrack*" [::vmdkit::stubs::calls vmd_install_extension]]}
}

testkit same window_shown [racetrack gui] $w
settle 250
set missing {}
foreach part {mol piece flex mutations color laps build drive reset stop camera car rival maps lap run bestlap best medal flat-out careful expert} {
    if {![info exists ::racetrack::gui::S($part)] || ![winfo exists [S $part]]} { lappend missing $part }
}
testkit same window_parts $missing ""
testkit same window_parts_idle [list [[S drive] instate disabled] [[S stop] instate disabled]] {1 1}

# the keys: the window's bindings run as a key would run them (a generated
# key event goes wherever the keyboard is, and in a full run another VMD's
# window may have it)
proc key {how sym} {
    set script [bind RaceTrackKeys [dict get {down <KeyPress> up <KeyRelease>} $how]]
    catch {uplevel #0 [string map [list %K $sym] $script]}
}
set mine [lmap x [winfo children [winfo parent [S drive]]] { expr {"RaceTrackKeys" in [bindtags $x]} }]
testkit check window_keys_bound {[bind RaceTrackKeys <KeyPress>] ne "" && [bind RaceTrackKeys <KeyRelease>] ne "" && 0 ni $mine}
key down Up
settle 50
testkit same window_keys [racetrack input] throttle
key up Up
settle 80
testkit same window_keys_released [racetrack input] {}
key down a
settle 40
# (X11's repeat: a release and a press at once)
key up a
key down a
settle 60
testkit same window_x11_repeat [racetrack input] left
key up a
settle 80
testkit same window_x11_repeat_released [racetrack input] {}
# the keyboard lost to another program: nothing held. Run by hand here, and
# not by the system: which window has the keyboard while the tests run is
# the desktop's affair, and would let a key go in the middle of any check.
set blur [string map [list %W $w %d NotifyAncestor] [bind $w <FocusOut>]]
bind $w <FocusOut> {}
key down Up
settle 50
set held [racetrack input]
uplevel #0 $blur
testkit same window_keyboard_lost [list $held [racetrack input]] {throttle {}}
# the space bar boosts, on a button too
key down space
settle 50
testkit same window_boost [racetrack input] boost
key up space
settle 80
# a key held for a second as X11 repeats it, 30 ms apart: never let go
set ::lows 0
set watch [list apply {{args} { if {"throttle" ni [racetrack input]} { incr ::lows } }}]
key down Up
settle 40
trace add execution ::racetrack::gui::Push leave $watch
for {set k 0} {$k < 33} {incr k} { key up Up; key down Up; settle 30 }
trace remove execution ::racetrack::gui::Push leave $watch
key up Up
settle 80
testkit same window_no_repeat_stutter [list $::lows [racetrack input]] {0 {}}
# a key pressed in VMD's 3D window: the window gets the keyboard, so that it
# hears the key let go
focus -force .
::racetrack::gui::from_display Up
settle 40
testkit same window_from_display [list [racetrack input] [string match $w* [focus]]] {throttle 1}
key up Up
settle 80
testkit same "window_from_display: let go" [racetrack input] {}
::racetrack::gui::from_display Left
settle 40
set held [racetrack input]
settle 900
testkit same "window_from_display: a tap, its release never heard" [list $held [racetrack input]] {left {}}
# (typing in the mutations' entry is not driving: the entry has no key binding of the window's)
testkit same window_keys_typing_mutations [lsearch -exact [bindtags [S mutations]] RaceTrackKeys] -1

# the console's input kept: the window sends only what its keys change
racetrack input brake on
settle 80
testkit same window_keeps_console_input [racetrack input] brake
key down Up
settle 50
key up Up
settle 80
testkit same window_keeps_console_input_after_keys [racetrack input] brake
racetrack input brake off

# following the console
racetrack camera cockpit
settle
testkit same window_follows_console [set ::racetrack::gui::S(v,camera)] Cockpit
racetrack car nova
settle
testkit same window_follows_console_car [set ::racetrack::gui::S(v,car)] Nova
racetrack rival off
racetrack map off
settle
testkit same window_rival_follows [list [set ::racetrack::gui::S(v,rival)] [set ::racetrack::gui::S(v,maps)]] {Nobody 0}
set ::racetrack::gui::S(v,rival) Auto
event generate [S rival] <<ComboboxSelected>>
[S maps] invoke
settle
testkit same "window_rival_follows: and the menus act" [list [racetrack rival] [racetrack map]] {auto on}
testkit same window_laps [[S laps] cget -values] {Auto 1 2 3 4 5 6 7 8 9}
set ::racetrack::gui::S(v,camera) Chase
event generate [S camera] <<ComboboxSelected>>
settle
testkit same window_camera_menu [racetrack camera] chase
racetrack car comet

# (the rest needs a stage drawn in VMD: the VMD tier of this suite, t2,
# runs it; the Tk tiers end here)
if {!$::invmd} {
    destroy $w
    settle
    testkit same window_destroyed [winfo exists $w] 0
    testkit done -min 21
    return
}

set data [file join $::plugintest::root tests data]
set ubq [mol new [file join $data 1UBQ.pdb] waitfor all]
mol top $ubq
::racetrack::gui::FillPieces $ubq
vmdkit molpick put [S mol] $ubq
settle
set views [vmdkit vmd views [list $ubq]]
set disp [list [display get projection] [display get nearclip] [display get farclip]]
[S build] invoke
for {set k 0} {$k < 100 && [vmdkit job running -host RaceTrack] ne ""} {incr k} { settle 100 }
set said [vmdkit window status $w]
if {[string match "Circuit built*" $said]} { set said built }
testkit same "window_build: the status line" $said built
# the rivals are being worked out
testkit same "window_rivals_wait: not there yet" [list [S v,flat-out] [S v,careful] [S v,expert] [S v,best] [S v,medal]] {… … … – –}
for {set k 0} {$k < 200 && [llength [vmdkit job running -host $::racetrack::drive::RIVALS_HOST]]} {incr k} { settle 50 }
settle
set want [lmap who {flat-out careful expert} { ::racetrack::hud::clock_words [dict get [racetrack records] rivals $who] }]
testkit same "window_rivals_wait: then their times" [list [S v,flat-out] [S v,careful] [S v,expert]] $want
testkit same window_build [list [dict get [racetrack status] state] [[S build] instate disabled] [[S drive] instate disabled]] {ready 0 0}
set views [vmdkit vmd views [list $ubq]]

[S drive] invoke
settle
set who [dict get [racetrack status] rival]
testkit same "window_status: the race, said" [vmdkit window status $w] "Laps: 3. Against: $who. Wait for the lights."
testkit same "window_drive_buttons: racing" [list [dict get [racetrack status] state] [[S drive] cget -text]] [list lights "Pause ❚❚"]
[S drive] invoke
settle
testkit same "window_drive_buttons: paused" [dict get [racetrack status] state] paused
key down p
settle 40
key up p
settle 40
testkit same "window_commands: P goes on" [dict get [racetrack status] state] lights
key down p
testkit same "window_commands: P pauses" [dict get [racetrack status] state] paused
key down p
key down p
testkit same "window_commands: once while held" [dict get [racetrack status] state] paused
key up p
settle 60
key down p
key up p
key down c
key up c
key down m
key up m
testkit same "window_commands: C the next camera, M the maps" [list [racetrack camera] [racetrack map]] {cockpit off}
settle 60
key down m
key up m
racetrack camera chase
for {set k 0} {$k < 80} {incr k} { ::racetrack::drive::step 0.05 }
key down r
key up r
testkit same "window_commands: R a new race" [list [dict get [racetrack status] state] [dict get [racetrack status] time]] {lights -3.0}
# in a race the 3D window's keys are the window's
set up ""
foreach k [user list keys] { if {[lindex $k 0] eq "Up"} { set up [lindex $k 1] } }
uplevel #0 $up
settle 40
testkit same "window_commands: the 3D window's own Up" [racetrack input] throttle
key up Up
settle 60
key down Escape
key up Escape
testkit same "window_commands: Escape leaves" [dict get [racetrack status] state] ready
racetrack drive
settle 40
[S stop] invoke
settle
testkit same "window_drive_buttons: stopped" [dict get [racetrack status] state] ready
testkit same "window_drive_buttons: the views back" [vmdkit vmd views [list $ubq]] $views

# a race
racetrack drive
for {set k 0} {$k < 60} {incr k} { ::racetrack::drive::step 0.06 }
key down Up
settle 40
for {set k 0} {$k < 60} {incr k} { ::racetrack::drive::step 0.05 }
settle
set st [racetrack status]
testkit same "window_board: the lap and the time" [list [S v,lap] [S v,run]] [list "1 / 3" [::racetrack::hud::clock_words [dict get $st time]]]
testkit check "window_board: the key drives" {[dict get $st v] > 5}

# to the line, a little before the flat-out driver
set t [expr {([dict get [racetrack records] rivals flat-out] + [dict get [racetrack records] rivals careful]) / 2}]
set ::racetrack::drive::Car [dict replace $::racetrack::drive::Car marks [list [expr {$t * 0.4}] [expr {$t * 0.7}]] lap 2 clock [expr {int(60 * $t) - 12}]]
::racetrack::drive::set_car [expr {3 * [dict get $st length] - 6}] 30
for {set k 0} {$k < 30} {incr k} { ::racetrack::drive::step 0.016 }
key up Up
settle 80
set rec [racetrack records]
testkit same "window_board: the race won" [list [S v,best] [S v,bestlap] [S v,medal]] \
    [list [::racetrack::hud::clock_words [dict get $rec best]] [::racetrack::hud::clock_words [dict get $rec lap]] Bronze]
testkit same "window_board: a rival who never gets there" [::racetrack::gui::Time Inf] "–"
testkit check "window_board: said" {[string match "*bronze*" [vmdkit window status $w]]}
racetrack records clear
settle
testkit same "window_board: the records cleared" [list [S v,best] [S v,bestlap] [S v,medal]] {– – –}

# nothing but driving while a circuit is being built
racetrack stop
racetrack drive
set ::racetrack::gui::S(v,laps) 2
[S build] invoke
set during {}
foreach k {r Escape p c m} { key down $k; key up $k; lappend during [dict get [racetrack status] state] }
testkit same window_busy_keys [list $during [racetrack camera] [racetrack map] [[S drive] instate disabled]] {{lights lights lights lights lights} chase on 1}
for {set k 0} {$k < 100 && [vmdkit job running -host RaceTrack] ne ""} {incr k} { settle 100 }
settle
testkit same "window_laps: as chosen" [dict get [racetrack status] laps] 2
racetrack drive
for {set k 0} {$k < 60} {incr k} { ::racetrack::drive::step 0.06 }

# the HUD in front of everything, in a picture of the screen: black is drawn
# nowhere else (the road is grey, the sky blue), so the panels' own black must
# be where the panels are, however near the road comes to the eye
proc picture {file} {
    set ch [open $file rb]
    try { set data [read $ch] } finally { close $ch }
    binary scan $data @12s1s1c1c1 w h bits desc
    dict create w [expr {$w & 0xffff}] h [expr {$h & 0xffff}] bytes [expr {$bits / 8}] top [expr {($desc & 0x20) != 0}] \
        data [string range $data [expr {18 + ([scan [string index $data 0] %c])}] end]
}
proc pixel {pic x y} {
    set L [dict get $::racetrack::hud::Drawn layout]
    set w [dict get $pic w]; set h [dict get $pic h]
    set i [expr {int(($x / [dict get $L hw] + 1) / 2 * $w)}]
    set j [expr {int(($y / [dict get $L hh] + 1) / 2 * $h)}]
    if {[dict get $pic top]} { set j [expr {$h - 1 - $j}] }
    binary scan [dict get $pic data] @[expr {($j * $w + $i) * [dict get $pic bytes]}]cu3 bgr
    return [lreverse $bgr]
}
foreach camera {chase cockpit} {
    racetrack camera $camera
    for {set k 0} {$k < 3} {incr k} { ::racetrack::drive::step 0.02 }
    display update
    settle 150
    set file [file join $::plugintest::out hud-$camera.tga]
    render snapshot $file
    set pic [picture $file]
    lassign [::racetrack::hud::Tank] left right top bottom
    set k [dict get $::racetrack::hud::Drawn k]
    set edge [expr {0.0055 * $k}]
    set dark {}
    foreach {x y} [list [expr {$left - $edge}] [expr {($top + $bottom) / 2}] 0 [expr {$bottom - $edge}] [expr {$right + $edge}] [expr {($top + $bottom) / 2}]] {
        lappend dark [tcl::mathfunc::max {*}[pixel $pic $x $y]]
    }
    testkit same "hud_seen_$camera: the boost's tank, its frame black" $dark {0 0 0}
}
racetrack camera chase

# closed mid-drive
set theirs [lsearch -all -inline -not -glob [user list keys] "*from_display*"]
destroy $w
settle 100
testkit same window_close_mid_drive_views [vmdkit vmd views [list $ubq]] $views
testkit same window_close_mid_drive_state [list [dict get [racetrack status] state] [racetrack input]] {ready {}}
testkit same "window_close_mid_drive: VMD's keys given back" [list [expr {[llength $theirs] < [llength [user list keys]]}] [lsearch -all -inline -glob [user list keys] "*from_display*"]] {1 {}}
testkit same window_close_mid_drive_no_bgerror $::bgerrors {}
racetrack clear
mol delete $ubq
testkit done -min 50
