# T2 · FoldPark's window (tclsh with Tk, VMDKit's stubs standing in for VMD;
# and VMD 2.1a1 with a window): the menu entry, the parts of the spec's
# sketch, a click on the progress bar read as a place on the track. In VMD:
# Build run in the background with its controls disabled, Space pausing and
# resuming the ride, and the window closed mid-ride leaving the views as
# they were, with no error in the background. Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
# (a home of its own: the preferences of another run are not this run's)
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-window-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
# (what loading prints: VMD's vmd_install_extension prints its refusals)
set ::printed {}
proc printed {call op} { lappend ::printed [lindex $call end] }
trace add execution ::puts enter printed
try { package require foldpark } finally { trace remove execution ::puts enter printed }
testkit begin window
set w .foldpark
proc S {k} { set ::foldpark::gui::S($k) }
proc settle {{ms 120}} { ::plugintest::settle $ms }
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]

if {$::invmd} {
    # (VMD requires the package again to register it: a refusal is only printed)
    testkit check window_registers_menu {"foldpark" in [menu list]}
    testkit same window_registers_quietly [lsearch -all -inline $::printed "*could not*"] ""
} else {
    testkit check window_registers_menu {[string match "*Visualization/FoldPark*" [::vmdkit::stubs::calls vmd_install_extension]]}
    testkit skip window_registers_quietly "needs VMD: its vmd_install_extension requires the package again"
}

testkit same window_shown [foldpark gui] $w
settle 250
set missing {}
foreach part {mol open piece info smoothing loops closed spine pillars color build board pause restart overview camera scenery cart speed cruise bar where tour contactmap card} {
    if {![info exists ::foldpark::gui::S($part)] || ![winfo exists [S $part]]} { lappend missing $part }
}
testkit same window_has_parts $missing ""
testkit same window_card_hidden [winfo ismapped [S card]] 0
set width [winfo width [S bar]]
testkit check window_bar_drawn {$width > 100}
testkit near window_progress_click_seeks [::foldpark::gui::progress_u [expr {$width / 2.0}]] 0.5 [expr {1.0 / $width}]
testkit same window_progress_ends [list [::foldpark::gui::progress_u -50] [::foldpark::gui::progress_u [expr {$width + 50}]]] {0.0 1.0}

# scenery, cruise and pillars: the controls do what the subcommands do, and
# follow them (no track needed)
proc pick {k label} { set ::foldpark::gui::S(v,$k) $label; event generate [S $k] <<ComboboxSelected>>; settle }
pick scenery "Twilight Reef"
testkit same window_scenery_menu [foldpark scenery] reef
foldpark scenery night
settle
testkit same window_scenery_menu_follows $::foldpark::gui::S(v,scenery) "Bioluminescent Night"
testkit same window_cart_menu_titles [[S cart] cget -values] {Comet Pulse Nova Skylark Orbit}
pick cart Orbit
testkit same window_cart_menu [foldpark cart] orbit
foldpark cart nova
settle
testkit same window_cart_menu_follows $::foldpark::gui::S(v,cart) Nova
foldpark cart comet
settle
[S cruise] invoke
settle
testkit same window_cruise_switch [dict get [foldpark status] cruise] 1
foldpark cruise off
settle
testkit same window_cruise_switch_follows $::foldpark::gui::S(v,cruise) 0
[S pillars] invoke
settle
testkit same window_pillars_switch [foldpark pillars] on
foldpark pillars off
settle
testkit same window_pillars_switch_follows $::foldpark::gui::S(v,pillars) 0

# the keys, with the keyboard on a button: 1 2 3 the cameras, C the next, H folds
proc key {k} {
    set f [S build]
    focus -force $f
    event generate $f <KeyPress-$k>
    event generate $f <KeyRelease-$k>
    settle 200
}
set cams {}
foreach k {2 3 1} { key $k; lappend cams [dict get [foldpark status] camera] }
testkit same window_keys_cameras $cams {chase overview cockpit}
set cams {}
foreach k {c C c} { key $k; lappend cams [dict get [foldpark status] camera] }
testkit same window_key_cycle $cams {chase overview cockpit}
set main [vmdkit window part $w main]
set parts [list $main.track $main.tour $main.ride [vmdkit window part $w status]]
set tall [winfo height $w]
key h
testkit same window_key_fold [lmap p $parts { winfo ismapped $p }] {0 0 1 1}
testkit same window_key_fold_state $::foldpark::gui::S(v,folded) 1
testkit check window_key_fold_shorter {[winfo height $w] < $tall - 100}
key H
testkit same window_key_unfold [list {*}[lmap p $parts { winfo ismapped $p }] $::foldpark::gui::S(v,folded)] {1 1 1 1 0}

if {!$::invmd} {
    foreach name {window_build_disables_controls window_built window_bar_click_seeks window_camera_menu window_color_menu window_tour_card window_tour_next window_seek_moves_cart window_card_fits window_tour_finish window_camera_menu_follows window_space_after_board_click window_space_after_pause_click window_space_pauses window_space_resumes window_close_midride_state window_close_midride_views window_close_midride_no_bgerror window_open_chromosome window_chromosome_colors window_chromosome_built window_chromosome_where window_chromosome_bar window_kinds_apart window_other_kind_not_recoloured window_open_refused} {
        testkit skip $name "needs VMD: the ride sets VMD's views and display"
    }
    destroy $w
    settle
    testkit same window_destroyed [winfo exists $w] 0
    testkit same window_close_scenery_stays [foldpark scenery] night
    foldpark scenery off
    testkit same window_no_bgerror $::bgerrors ""
    testkit done -min 52
    return
}

set m [mol new [file join $::plugintest::repo tests data 1UBQ.pdb] waitfor all]
vmdkit molpick put [S mol] $m 1
settle
testkit same window_pieces [[S piece] cget -values] {{chain A}}
[S build] invoke
testkit same window_build_disables_controls [[S build] instate disabled] 1
for {set k 0} {$k < 100 && [vmdkit job running -host FoldPark] ne ""} {incr k} { settle 100 }
settle
testkit same window_built [list [dict get [foldpark status] state] [[S build] instate disabled]] {built 0}

# a click on the bar: the cart there, the ride paused or not begun
event generate [S bar] <ButtonPress-1> -x [expr {[winfo width [S bar]] / 2}] -y 15
settle
testkit near window_bar_click_seeks [dict get [foldpark status] u] 0.5 0.02
foldpark seek 0
settle

# the menus: what the subcommands do
proc choose {k label} { set ::foldpark::gui::S(v,$k) $label; event generate [S $k] <<ComboboxSelected>>; settle }
choose camera Chase
testkit same window_camera_menu [dict get [foldpark status] camera] chase
choose camera Cockpit
choose color "Rainbow (N → C)"
testkit same window_color_menu [dict get [foldpark status] color] rainbow
choose color Structure
# the tour's card: shown at the first stop, Next, Finish
[S tour] invoke
settle
set head $::foldpark::gui::S(v,head)
testkit check window_tour_card {[winfo ismapped [S card]] && [string match "Stop 01 / *" $head]}
[S card].buttons.next invoke
settle
testkit check window_tour_next {[string match "Stop 02 / *" $::foldpark::gui::S(v,head)]}
settle 200
set cx [expr {[lindex [[S bar] coords cart] 0] + 6}]
testkit near window_seek_moves_cart $cx [::foldpark::gui::BarX [dict get [foldpark status] u]] 1.5
set buttons [S card].buttons
testkit check window_card_fits {[winfo rooty $buttons] + [winfo height $buttons] <= [winfo rooty [vmdkit window part $w status]]}
# at the last stop the two buttons that end the tour say what each does
while {[winfo ismapped $buttons.next]} { $buttons.next invoke; settle }
testkit check window_tour_last_labels {[$buttons.ride cget -text] ne [$buttons.finish cget -text] && [winfo ismapped $buttons.ride]}
[S card].buttons.finish invoke
settle
testkit same window_tour_finish [list [winfo ismapped [S card]] [dict get [foldpark status] tour active]] {0 0}
# the tour changed the camera: the menu says which
set labels {cockpit Cockpit chase Chase overview Overview}
testkit same window_camera_menu_follows $::foldpark::gui::S(v,camera) [dict get $labels [dict get [foldpark status] camera]]
foldpark camera cockpit
foldpark overview
settle

set views0 [::foldpark::scene::views]
[S board] invoke
settle 200
focus -force $w
settle
event generate $w <space>
settle
testkit same window_space_pauses [dict get [foldpark status] state] paused
event generate $w <space>
settle
testkit same window_space_resumes [dict get [foldpark status] state] riding
# Space after a click on a ride button (a click gives the button the keyboard)
proc click {b} {
    # (a real click gives its window the keyboard; synthetic events do not)
    focus -force [winfo toplevel $b]
    event generate $b <Enter>
    event generate $b <ButtonPress-1> -x 5 -y 5
    event generate $b <ButtonRelease-1> -x 5 -y 5
    settle 200
}
proc space {} {
    set f [focus -lastfor $::w]
    if {$f eq ""} { set f $::w }
    event generate $f <KeyPress-space>
    event generate $f <KeyRelease-space>
    settle 300
}
foldpark overview
settle
click [S board]
space
testkit same window_space_after_board_click [dict get [foldpark status] state] paused
foldpark resume
settle 200
click [S pause]
space
testkit same window_space_after_pause_click [dict get [foldpark status] state] riding
settle 300
destroy $w
settle 200
testkit check window_close_midride_state {[dict get [foldpark status] state] in {paused built}}
testkit same window_close_midride_views [::foldpark::scene::views] $views0
testkit same window_close_midride_no_bgerror $::bgerrors ""
testkit same window_close_scenery_stays [foldpark scenery] night

# closed mid-build and opened again: the controls free (the build stopped),
# the build settings as they were; the speed and colour as the console set
# them, while closed and while open (the next Build keeps the colour)
foldpark gui
settle 250
set ::foldpark::gui::S(v,smoothing) 0.4
set ::foldpark::gui::S(v,closed) 0
[S build] invoke
destroy $w
for {set k 0} {$k < 100 && [vmdkit job running -host FoldPark] ne ""} {incr k} { settle 100 }
foldpark speed 2
foldpark color hydro
foldpark gui
settle 250
testkit same window_reopen_controls_free [list [[S build] instate disabled] [[S board] instate disabled] [[S restart] instate disabled]] {0 0 0}
testkit same window_reopen_settings_kept [list $::foldpark::gui::S(v,smoothing) $::foldpark::gui::S(v,closed) $::foldpark::gui::S(t,smoothing)] {0.4 0 0.40}
testkit same window_reopen_speed [list [expr {double($::foldpark::gui::S(v,speed))}] $::foldpark::gui::S(t,speed)] {2.0 2.00×}
testkit same window_reopen_color $::foldpark::gui::S(v,color) Hydrophobicity
foldpark speed 1.5
foldpark color rainbow
settle
testkit same window_speed_follows [list [expr {double($::foldpark::gui::S(v,speed))}] $::foldpark::gui::S(t,speed)] {1.5 1.50×}
testkit same window_color_follows $::foldpark::gui::S(v,color) "Rainbow (N → C)"

# a chromosome opened from the window: chosen, its own colours and smoothing
set ::said {}
proc said {call op} { lappend ::said [lindex $call end] }
trace add execution ::foldpark::gui::Status enter said
proc track_part {} {
    list $::foldpark::gui::S(v,info) [[S loops] instate disabled] [[S color] cget -values] $::foldpark::gui::S(v,color) $::foldpark::gui::S(t,smoothing)
}
proc built {} {
    [S build] invoke
    for {set k 0} {$k < 100 && [vmdkit job running -host FoldPark] ne ""} {incr k} { settle 100 }
    settle
}
::foldpark::gui::OpenChromosome [file join $::plugintest::repo tests data synthetic_walk.ndb]
settle
set g [vmdkit molpick get [S mol]]
testkit same window_open_chromosome [list [lindex [molinfo $g get name] 0] $::foldpark::gui::S(v,piece)] {synthetic_walk.ndb {chr1 (1–200)}}
testkit same window_chromosome_colors [track_part] {{(chromosome · 200 beads)} 1 {Compartment Rainbow} Compartment 0.90}
set ::foldpark::gui::S(v,smoothing) 0.8
set ::foldpark::gui::S(v,closed) 1
built
testkit same window_chromosome_built [list [dict get [foldpark status] color] [dict get [::foldpark::player::track] smoothing] [[S loops] instate disabled]] \
    {compartment 0.8 1}
set track [::foldpark::player::track]
set sites [::foldpark::tour::sites $track]
set where {}
set want {}
foreach type {A1 NA} {
    set k [lsearch -exact [lmap r [dict get $track residues] { dict get $r resName }] $type]
    if {$k < 0 || ![dict exists $sites $k]} continue
    foldpark seek [dict get $sites $k u]
    settle
    lappend where $::foldpark::gui::S(v,where)
    set label [::foldpark::tour::residue_label [dict get $track chain] [lindex [dict get $track residues] $k]]
    lappend want [dict get [list A1 "$label · A1" NA $label] $type]
}
foldpark seek 0.9995
settle
testkit same window_chromosome_where [list {*}$where $::foldpark::gui::S(v,where)] [list {*}$want "Scenic return"]
set fills [lsort -unique [lmap i [[S bar] find all] { if {[[S bar] type $i] ne "rectangle"} continue; [S bar] itemcget $i -fill }]]
set present [lsort -unique [lmap x [dict get $track sampleMeta] {
    if {[dict get $x isLift]} { string cat #73859e } else {
        ::foldpark::colors::hex [dict get [lindex [dict get $track residues] [dict get $x resIdx]] resName]
    }
}]]
testkit same window_chromosome_bar $fills $present
# a protein chosen again has its own back, and its menu leaves the chromosome drawn as it is
choose color Rainbow
vmdkit molpick put [S mol] $m 1
settle
set protein [track_part]
choose color Hydrophobicity
testkit same window_other_kind_not_recoloured [dict get [foldpark status] color] rainbow
vmdkit molpick put [S mol] $g 1
settle
testkit same window_kinds_apart [list $protein [track_part]] \
    {{{(protein · 76 res)} 0 {Structure {Rainbow (N → C)} Hydrophobicity {B-factor / pLDDT}} {Rainbow (N → C)} 0.40} {{(chromosome · 200 beads)} 1 {Compartment Rainbow} Rainbow 0.80}}
# a file that is none: said in the window, nothing loaded, the window usable
set bad [file join $::plugintest::out bad.ndb]
set f [open $bad w]
puts $f "not a chromosome"
close $f
set mols [molinfo list]
set ::said {}
::foldpark::gui::OpenChromosome $bad
settle
testkit same window_open_refused [list [string match "bad.ndb: no CHROM*" [lindex $::said end]] [expr {$mols eq [molinfo list]}] [[S build] instate disabled]] {1 1 0}
trace remove execution ::foldpark::gui::Status enter said
mol delete $g
destroy $w
settle
foldpark clear
testkit same window_no_bgerror $::bgerrors ""
mol delete $m
testkit done -min 59
