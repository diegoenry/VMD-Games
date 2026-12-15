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
foreach part {mol piece flex mutations color build drive reset stop camera car run last best speed used} {
    if {![info exists ::racetrack::gui::S($part)] || ![winfo exists [S $part]]} { lappend missing $part }
}
testkit same window_parts $missing ""
testkit same window_parts_idle [list [[S drive] instate disabled] [[S stop] instate disabled]] {1 1}

# the keys (a key goes where the keyboard is: the window takes it)
focus -force $w
settle 60
event generate $w <KeyPress> -keysym Up
settle 50
testkit same window_keys [racetrack input] throttle
event generate $w <KeyRelease> -keysym Up
settle 80
testkit same window_keys_released [racetrack input] {}
event generate $w <KeyPress> -keysym a
settle 40
event generate $w <KeyRelease> -keysym a
after 10 [list event generate $w <KeyPress> -keysym a]
settle 60
testkit same window_x11_repeat [racetrack input] left
event generate $w <KeyRelease> -keysym a
settle 80
testkit same window_x11_repeat_released [racetrack input] {}
# (a key goes where the keyboard is: in the entry, typing is not driving)
testkit same window_keys_typing_mutations [lsearch -exact [bindtags [S mutations]] RaceTrackKeys] -1
focus -force [S mutations]
settle 40
if {[focus] eq [S mutations]} {
    event generate [S mutations] <KeyPress> -keysym w
    settle 40
    testkit same window_keys_typing_mutations_input [racetrack input] {}
    event generate [S mutations] <KeyRelease> -keysym w
    settle 40
    set ::racetrack::gui::S(v,mutations) ""
} else {
    testkit skip window_keys_typing_mutations_input "the window did not take the keyboard here"
}
focus -force $w
settle 40

# the console's input kept: the window sends only what its keys change
racetrack input brake on
settle 80
testkit same window_keeps_console_input [racetrack input] brake
event generate $w <KeyPress> -keysym Up
settle 50
event generate $w <KeyRelease> -keysym Up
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
    testkit done -min 12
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
if {[string match "Stage built*" $said]} { set said built }
testkit same "window_build: the status line" $said built
testkit same window_build [list [dict get [racetrack status] state] [[S build] instate disabled] [[S drive] instate disabled]] {ready 0 0}
set views [vmdkit vmd views [list $ubq]]

[S drive] invoke
settle
testkit same "window_drive_buttons: driving" [list [dict get [racetrack status] state] [[S drive] cget -text]] [list driving "Pause ❚❚"]
[S drive] invoke
settle
testkit same "window_drive_buttons: paused" [dict get [racetrack status] state] paused
event generate $w <KeyPress> -keysym space
settle 40
event generate $w <KeyRelease> -keysym space
settle 40
testkit same "window_space: drives again" [dict get [racetrack status] state] driving
[S stop] invoke
settle
testkit same "window_drive_buttons: stopped" [dict get [racetrack status] state] stopped
testkit same "window_drive_buttons: the views back" [vmdkit vmd views [list $ubq]] $views

# a run
racetrack drive
::racetrack::drive::set_car [expr {[dict get [racetrack status] length] - 85.0}] 20.0
event generate $w <KeyPress> -keysym Up
settle 40
for {set k 0} {$k < 100} {incr k} { ::racetrack::drive::step 0.05 }
settle
set best [dict get [racetrack runs] best]
testkit check "window_board: a run" {$best ne ""}
testkit same "window_board: Last and Best shown" [list [S v,last] [S v,best]] [list [format "%.2f s" $best] [format "%.2f s" $best]]

# closed mid-drive
destroy $w
settle 100
testkit same window_close_mid_drive_views [vmdkit vmd views [list $ubq]] $views
testkit same window_close_mid_drive_state [list [dict get [racetrack status] state] [racetrack input]] {stopped {}}
testkit same window_close_mid_drive_no_bgerror $::bgerrors {}
racetrack clear
mol delete $ubq
testkit done -min 24
