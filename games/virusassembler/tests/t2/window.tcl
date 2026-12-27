# T2 · the window (tclsh with Tk, VMDKit's stubs standing in for VMD; and VMD with a
# window): its parts, the levels' pages, a game played from it, the keys held and
# repeated, the board, and VMD as it was when it is closed in the middle of a game.
# Never update (T-TK4).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-window-[pid]-[clock clicks]"]
set ::invmd [expr {[info commands ::mol] ne ""}]
if {!$::invmd} { package require vmdkit::stubs; ::vmdkit::stubs install }
set ::printed {}
proc printed {call op} { lappend ::printed [lindex $call end] }
trace add execution ::puts enter printed
try { package require virusassembler } finally { trace remove execution ::puts enter printed }
testkit begin window
set w .virusassembler
proc S {k} { set ::virusassembler::gui::S($k) }
proc settle {{ms 120}} { ::plugintest::settle $ms }
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
set ::virusassembler::play::Timer 0

if {$::invmd} {
    testkit check window_registers_menu {"virusassembler" in [menu list]}
    testkit same window_registers_quietly [lsearch -all -inline $::printed "*could not*"] ""
} else {
    testkit check window_registers_menu {[string match "*Visualization/Virus Assembler*" [::vmdkit::stubs::calls vmd_install_extension]]}
}
testkit same window_shown [virusassembler gui] $w
settle 250
set missing {}
foreach part {level mode play calm undo hint again stop page keys} {
    if {![info exists ::virusassembler::gui::S($part)] || ![winfo exists [S $part]]} { lappend missing $part }
}
testkit same window_parts $missing ""
testkit same "window_parts: the five levels" [[S level] cget -values] {{1 Encapsulin} {2 Cowpea chlorotic mottle virus} {3 Hepatitis B core} {4 HK97 prohead} {5 HIV-1 cone}}
testkit same "window_parts: at rest only Play" [lmap b {play calm undo hint again stop} {[S $b] instate !disabled}] {1 0 0 0 0 0}
testkit same "window_board: nothing won yet" [lsort -unique [concat {*}[lmap n {1 2 3 4 5} {list [S v,clock,$n] [S v,calm,$n]}]]] –
[S level] current 2
event generate [S level] <<ComboboxSelected>>
settle
set page [[S page] get 1.0 end]
testkit check "window_page: the shell, its entry, its paper, and what is the game's" {[string match "*hepatitis B*" $page] && [string match "*1QGT*" $page] && [string match "*Wynne*" $page] && [string match "*not nature's*" $page]}

# the keys, as the bindings run them (a generated event goes wherever the keyboard is)
proc key {how sym} {
    set script [bind VirusAssemblerKeys [dict get {down <KeyPress> up <KeyRelease>} $how]]
    set code [catch {uplevel #0 [string map [list %K $sym] $script]} err]
    if {$code == 1} { error $err }
    return $code
}
testkit check window_keys_bound {"VirusAssemblerKeys" in [bindtags [S play]] && "VirusAssemblerKeys" in [bindtags $w]}
testkit same "window_keys: without a game the space bar is the buttons'" [key down space] 0
key up space

if {!$::invmd} {
    destroy $w
    settle
    testkit same window_destroyed [winfo exists $w] 0
    testkit done -min 10
    return
}

# --- a game from the window
# (the system's own loss of the keyboard would let a key go in the middle of a check:
# which window has it while the tests run is the desktop's affair; run by hand below)
set blur [string map [list %W $w %d NotifyAncestor] [bind $w <FocusOut>]]
bind $w <FocusOut> {}
proc st {k} { dict get [virusassembler status] $k }
proc steps {n {dt 0.05}} { for {set i 0} {$i < $n} {incr i} { ::virusassembler::play::step $dt } }
proc theirs {} { list [molinfo list] [vmdkit vmd views [molinfo list]] [lmap m [molinfo list] {molinfo $m get drawn}] [user list keys] [display get projection] [display get nearclip] [colorinfo rgb 17] [axes location] }
set mine [mol new atoms 5]; animate dup $mine; set a [atomselect $mine all]; $a set {x y z} {{0 0 0} {1 1 1} {5 0 0} {0 7 0} {2 2 9}}; $a delete; display resetview
set before [theirs]
set ::virusassembler::gui::S(v,mode) Calm
[S play] invoke
settle
testkit same "window_plays: the level and the mode chosen" [list [st level] [st mode] [st state]] {{Hepatitis B core} calm playing}
testkit same "window_plays: its buttons" [concat [lmap b {play calm undo hint again stop} {[S $b] instate !disabled}] [list [[S play] cget -text]]] {1 0 0 1 1 1 {Pause ❚❚}}
[S hint] invoke
key down space; key up space
steps 20
settle
testkit same "window_plays: a hint and the space bar: docked" [list [st pieces] [st hints] [[S undo] instate !disabled]] {1 1 1}
[S undo] invoke
settle
testkit same "window_plays: undone" [st pieces] 0
# held keys
set s0 [st site]
key down Right; set s1 [st site]; key down Right; set s2 [st site]
key up Right
testkit check "window_keys: a held arrow goes on" {$s1 != $s0 && $s2 != $s1}
set spin [st spin]; key down e; key down e; key up e
testkit same "window_keys: and so does a held turn" [st spin] [expr {($spin + 2) % [lindex [dict get $::virusassembler::play::G piece joins] 0 0]}]
virusassembler hint
key down space
steps 20
virusassembler hint
key down space; key down space
key up space; key down space
steps 20
testkit same "window_keys: a held space bar docks once" [st pieces] 1
key down p; key up P; settle 40; set s1 [st state]; key down p; key up p; settle 40
testkit same "window_keys: let go with Shift held, and pressed again" [list $s1 [st state]] {paused playing}
uplevel #0 $blur
virusassembler hint
set n [st pieces]
key down space; steps 20
testkit same "window_keys: the keyboard lost while held: nothing is held any more" [st pieces] [expr {$n + 1}]
key up space
settle 60
key down p
testkit same "window_keys: P pauses" [st state] paused
key down p; key up p; settle 60
testkit same "window_keys: once while held" [st state] paused
key down p; key up p
testkit same "window_keys: and goes on" [st state] playing
# with Control (or Command) it is another key
foreach how {Control-KeyPress} {
    testkit check "window_keys: Control-H is no hint" {[bind VirusAssemblerKeys <$how>] ne ""}
}
# P held in the 3D window: the keyboard comes here, and the rest of it is no new press
::virusassembler::from_display p
key down p; key up p; key down p
testkit same "window_from_display: P held pauses, and that is all" [st state] paused
key up p
settle 60
key down p; key up p
testkit same "window_from_display: pressed again it goes on" [st state] playing
# a key of the 3D window gives this one the keyboard
focus -force .
uplevel #0 [lindex [lsearch -inline -index 0 -exact [user list keys] Right] 1]
settle 40
testkit check "window_from_display: the keyboard comes here" {[string match $w* [focus]]}

# it follows the console; the board
virusassembler play 1 -mode clock
settle
testkit same "window_follows_console" [list [S v,level] [S v,mode]] {{1 Encapsulin} {Against the clock}}
testkit same "window_follows_console: its buttons" [lmap b {calm undo hint} {[S $b] instate !disabled}] {1 0 0}
while {[st state] eq "playing"} { lassign [::virusassembler::players::choose $::virusassembler::play::G best] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]; virusassembler dock; steps 20 }
settle
testkit check "window_board: the game won" {[string match "0:0*.* gold" [S v,clock,1]] && [S v,calm,1] eq "–"}
virusassembler records clear
settle
testkit same "window_board: the records cleared" [S v,clock,1] –
testkit check "window_board: said" {[string match "*gold*" [vmdkit window status $w]]}
testkit same "window_board: the play button starts another" [[S play] cget -text] "Play ▶"
[S calm] instate disabled
set ::virusassembler::gui::S(v,mode) Calm
[S play] invoke; settle
[S stop] invoke; settle
testkit same "window_stop: VMD as it was" [list [st state] [theirs]] [list {} $before]

# closed in the middle
[S play] invoke; settle
destroy $w
settle 100
testkit same window_closed_mid_game [list [st state] [theirs]] [list {} $before]
testkit same "window_closed_mid_game: no background error" $::bgerrors {}
mol delete $mine
testkit done -min 35
