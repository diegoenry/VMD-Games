# T1 · playing in VMD (lib/play.tcl), stepped by hand: whole levels through the
# commands, losing, switching, pausing; keys while things move; and VMD as it was,
# however a game ends.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-play-[pid]-[clock clicks]"]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler
package require vmdkit::json
testkit begin play
set A ::virusassembler::play
set S ::virusassembler::scene
set ${A}::Timer 0
set ::virusassembler::hotkeys::Able 1
set ::bgerrors {}
interp bgerror {} [list apply {{msg opts} { lappend ::bgerrors $msg }}]
set ::logged {}
vmdkit logto [list lappend ::logged]
proc st {key} { dict get [virusassembler status] $key }
proc steps {n {dt 0.05}} { for {set i 0} {$i < $n} {incr i} { ::virusassembler::play::step $dt } }
proc settle {{ms 60}} { after $ms {set ::settled 1}; vwait ::settled }
proc game {} { set ::virusassembler::play::G }
proc best {} { ::virusassembler::players::choose [game] best }
proc put {} { lassign [best] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]; virusassembler dock }
proc shown {what} { set m [::virusassembler::scene::mol_of $what]; set i 0; set out {}; foreach c [dict get [game] level open] { if {[mol showrep $m $i]} { lappend out $c }; incr i }; return $out }
proc alike {} {
    set g [game]
    set trembling [lsort -integer [concat {*}[lmap id [dict keys [dict get $g weak]] {dict get $g pieces $id}]]]
    set steady [lsort -integer [lmap c [dict keys [dict get $g shell]] { if {$c in $trembling || $c ni [dict get $g level open]} continue; set c }]]
    expr {[shown shell] eq $steady && [shown weak] eq $trembling}
}

# the user's own: a molecule turned their way, a display, colours and a key of their own
set mine [mol new atoms 6]; animate dup $mine
set a [atomselect $mine all]; $a set {x y z} {{0 0 0} {5 0 0} {0 5 0} {0 0 5} {9 9 9} {1 2 3}}; $a delete
display resetview
rotate y by 40; scale by 1.7
color change rgb 17 0.11 0.22 0.33; color change rgb 31 0.4 0.5 0.6
color Display Background tan; display depthcue on; display cuemode Exp2; display projection Orthographic; display nearclip set 0.4; display farclip set 7; axes location LowerRight
user add key w {puts "a key of the user's own"}
proc theirs {} {
    set out [list [molinfo list] [molinfo top] [vmdkit vmd views [molinfo list]] [lmap m [molinfo list] {molinfo $m get drawn}] [axes location] [user list keys]]
    foreach i {Background BackgroundTop BackgroundBot} { lappend out [colorinfo category Display $i] }
    for {set i 0} {$i < 33} {incr i} { lappend out [colorinfo rgb $i] }
    foreach k {projection nearclip farclip depthcue cuemode cuestart cueend cuedensity backgroundgradient height distance} { lappend out [display get $k] }
    if {![catch {display get backgroundmode} mode]} { lappend out $mode }
    return $out
}
set want [theirs]

# --- nothing played
testkit same "play: nothing at first" [list [st state] [st level]] {{} {}}
testkit err "play: no piece to dock" { virusassembler dock } "*no game*" {VIRUSASSEMBLER STATE*}

# --- whole levels, through the commands
foreach {level mode} {1 calm 2 clock 3 calm 4 clock} {
    virusassembler play $level -mode $mode
    set n 0; set wrong 0
    while {[st state] eq "playing" && $n < 200} {
        put; steps 20
        incr n
        if {![alike]} { incr wrong }
    }
    testkit same "play_whole: level $level, $mode, in $n pieces: closed, the scene as the game all along" [list [st state] [st left] $wrong] {closed 0 0}
    testkit check "play_whole: level $level: a medal, and the record kept" {[st medal] in {gold silver bronze} && [dict get [::virusassembler::records::fetch [dict get [game] level sha]] $mode best] ne ""}
    virusassembler stop
    testkit same "play_whole: level $level: VMD as it was" [theirs] $want
}
testkit same "play_whole: no background error, nothing logged" [list $::bgerrors $::logged] {{} {}}

# --- lost
virusassembler play 3 -mode clock
steps 10
testkit check "play_lost: the time runs" {abs([st time] - 0.5) < 1e-6}
steps 100 1.0
testkit same "play_lost: too much loose protein" [list [st state] [expr {[st loose] > 20}]] {lost 1}
testkit err "play_lost: nothing more to dock" { virusassembler dock } "*over*" {VIRUSASSEMBLER STATE*}
virusassembler restart
testkit same "play_lost: the same deal again" [list [st state] [st left] [st mode]] {playing 42 clock}

# --- the switch
put; steps 20; put; steps 20
set before [list [st left] [st pieces]]
virusassembler calm
testkit same "play_switch: calm, the shell as it was" [list [st mode] [list [st left] [st pieces]]] [list calm $before]
steps 200 1.0
testkit same "play_switch: no hurry any more" [st state] playing
put; steps 20
virusassembler undo
testkit same "play_switch: undone to the switch" [list [st left] [alike]] [list [lindex $before 0] 1]
testkit err "play_switch: and no further" { virusassembler undo } "*nothing*" {VIRUSASSEMBLER STATE*}
virusassembler hint
testkit same "play_hint: the cursor goes there" [list [st fits] [st hints]] {1 1}
virusassembler stop

# --- the clock is the clock on the wall, however long a step takes
set ${A}::Timer 1
virusassembler play 3 -mode clock
set t0 [clock milliseconds]; set t1 [st time]
trace add execution ::virusassembler::game::tick enter {apply {{args} { after 30 }}}
settle 1500
trace remove execution ::virusassembler::game::tick enter {apply {{args} { after 30 }}}
set wall [expr {([clock milliseconds] - $t0) / 1000.0}]
testkit near "play_clock: as long as it takes" [expr {[st time] - $t1}] $wall 0.12
virusassembler stop
set ${A}::Timer 0

# --- paused
virusassembler play 2 -mode clock
steps 5
virusassembler pause
set t [st time]
steps 50
testkit same "play_pause: the clock stands, the shell is hidden" [list [st time] [molinfo [${S}::mol_of shell] get drawn]] [list $t 0]
testkit err "play_pause: no docking meanwhile" { virusassembler dock } "*paused*" {VIRUSASSEMBLER STATE*}
virusassembler resume
steps 2
testkit same "play_pause: on it goes" [list [expr {[st time] > $t}] [molinfo [${S}::mol_of shell] get drawn]] {1 1}
virusassembler stop

# --- at rest
virusassembler play 3 -mode calm
steps 20
set ::drawn 0
proc drew {call op} { if {[lindex $call 1] eq "update"} { incr ::drawn } }
trace add execution ::display enter drew
steps 40
set rest $::drawn
${A}::press Right
steps 10
set moving [expr {$::drawn - $rest}]
trace remove execution ::display enter drew
testkit check "play_rest: when nothing moves nothing is drawn ($rest, then $moving)" {$rest == 0 && $moving >= 6}
virusassembler stop

# --- keys while something moves
virusassembler play 3 -mode calm
lassign [best] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]
${A}::press space
# (the next piece, over a place where it fits)
lassign [best] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]
set could [st fits]
${A}::press space; ${A}::press f
testkit same "play_busy: docked once, however often it is pressed during the slide" [list $could [st pieces]] {1 1}
${A}::press Left; ${A}::press e
testkit check "play_busy: the cursor may move meanwhile" {[st site] in [::virusassembler::game::stands [game]]}
steps 20
testkit same "play_busy: then the scene is as the game" [alike] 1
for {set i 0} {$i < 4} {incr i} { lassign [::virusassembler::players::choose [game] anywhere] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]; virusassembler dock }
testkit same "play_busy: a script need not wait" [list [st pieces] [alike]] {5 0}
steps 60
testkit same "play_busy: and it comes out right" [alike] 1
foreach {what script} {undo {virusassembler undo} again {virusassembler restart} site {virusassembler site [lindex [::virusassembler::game::stands [game]] 0]}} {
    lassign [::virusassembler::players::choose [game] anywhere] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]; virusassembler dock
    steps 2
    eval $script
    steps 60
    testkit same "play_busy: $what in the middle of a docking" [alike] 1
}
# the eye
${A}::press Right
steps 10
set site [st site]
lassign [${S}::seen] R
testkit check "play_eye: the site seen from the side" {abs([lindex [::virusassembler::vec::moved $R [lindex [dict get [game] level normal] $site]] 2] - 0.5) < 0.01}
rotate y by 50
steps 10
lassign [${S}::seen] R2
testkit check "play_eye: the mouse may turn it" {[lindex [::virusassembler::vec::turn_of [::virusassembler::vec::compose $R2 [::virusassembler::vec::back $R]]] 1] > 0.5}
${A}::press Left; steps 10
lassign [${S}::seen] R
testkit check "play_eye: and a key brings it back" {abs([lindex [::virusassembler::vec::moved $R [lindex [dict get [game] level normal] [st site]]] 2] - 0.5) < 0.01}
virusassembler stop

# --- what the review found
proc texts {} { concat {*}[lmap m [::virusassembler::hud::mols] { lmap i [graphics $m list] { set x [graphics $m info $i]; if {[lindex $x 0] ne "text"} continue; lindex $x 2 } }] }
# paused is said at once, and the window may be reshaped meanwhile
set unsaid 0
virusassembler play 3 -mode clock
for {set i 0} {$i < 8} {incr i} { steps 3 0.03; virusassembler pause; if {"PAUSED" ni [texts]} { incr unsaid }; virusassembler resume; if {"PAUSED" in [texts]} { incr unsaid } }
testkit same "play_pause: said at once, and unsaid" $unsaid 0
virusassembler pause
set ::virusassembler::hud::Window {600 900}
steps 4
testkit near "play_pause: the window reshaped meanwhile" [expr {[lindex $::virusassembler::hud::L 0] / [lindex $::virusassembler::hud::L 1]}] [expr {600 / 900.0}] 1e-6
set ::virusassembler::hud::Window ""
virusassembler stop

# the last piece on its way: the game is won, whatever is pressed now
proc to_the_last {level mode} { virusassembler play $level -mode $mode; while {[dict get [game] over] eq ""} { steps 8; put } ; steps 1 }
set sha [dict get [::virusassembler::Level [::virusassembler::Find 1]] sha]
foreach {what script} {
    stop {virusassembler stop} Escape {::virusassembler::play::press Escape} R {::virusassembler::play::press r}
    "another level" {virusassembler play 2}
} {
    ::virusassembler::records::forget $sha
    to_the_last 1 calm
    eval $script
    testkit check "play_last_slide: $what: the record is kept" {[dict get [::virusassembler::records::fetch $sha] calm best] ne ""}
    virusassembler stop
}
to_the_last 1 calm
${A}::press p
testkit same "play_last_slide: P: closed, not paused" [st state] closed
virusassembler stop
to_the_last 1 calm
set m [${S}::mol_of piece]
${A}::press Right; ${A}::press e
testkit same "play_last_slide: an arrow: the piece goes on home" [list [mol showrep $m 0] [st state]] {1 playing}
steps 10
testkit same "play_last_slide: and closes it" [st state] closed
virusassembler stop

# a key held in the 3D window comes again and again, and VMD does not say it is held
proc hold {key times} { for {set i 0} {$i < $times} {incr i} { ::virusassembler::from_display $key; after 45; steps 2 } }
virusassembler play 3 -mode calm
virusassembler hint
hold f 30
testkit same "play_held: F docks once" [st pieces] 1
after 700
virusassembler hint; ${A}::press f; steps 10
hold z 10
testkit same "play_held: Z takes one back" [st pieces] 1
after 700
hold p 11
testkit same "play_held: P pauses" [st state] paused
after 700
hold p 1
testkit same "play_held: pressed again, on it goes" [st state] playing
set s [st site]; set seen {}
for {set i 0} {$i < 4} {incr i} { ::virusassembler::from_display Right; lappend seen [st site] }
testkit check "play_held: the arrows go on and on" {[llength [lsort -unique $seen]] > 1}

# a key brings the whole view back, not only the turn
lassign [${S}::seen] - - scale shift
scale by 2.2; translate by 0.5 0.3 0
${A}::press Left; steps 12
lassign [${S}::seen] - - scale1 shift1
testkit check "play_eye: its size and its place too" {abs($scale1 / $scale - 1) < 1e-3 && [::virusassembler::vec::dist $shift $shift1] < 1e-3}
virusassembler stop

# records cleared in the middle of a game stay cleared
::virusassembler::records::keep $sha {clock {best {} medal none n 0 games 0} calm {best 1 medal gold n 1 games 9}} x
virusassembler play 1 -mode calm
virusassembler records clear
while {[st state] eq "playing"} { put; steps 10 }
testkit same "play_records: cleared during a game, only this one is there after it" [lmap k {best games} {dict get [::virusassembler::records::fetch $sha] calm $k}] [list [st score] 1]
virusassembler stop

# what costs or helps is said
virusassembler play 3 -mode clock
set fell 0
for {set i 0} {$i < 60 && !$fell && [st state] eq "playing"} {incr i} {
    lassign [::virusassembler::players::choose [game] anywhere] s k; virusassembler site $s; virusassembler turn [expr {$k - [st spin]}]; virusassembler dock; steps 2
    set fell [st fell]
}
steps 3
testkit check "play_says: a fall, and what it costs" {$fell && [llength [lsearch -all [texts] "*fell off: +*0 s"]] == 1}
virusassembler play 3 -mode clock
while {[st loose] <= 16} { steps 1 0.5 }
steps 3
testkit check "play_says: the way to calm, when there is too much" {[llength [lsearch -all [texts] "*T for calm*"]] >= 1}
virusassembler stop

# --- however it ends
foreach how {stop clear level tick start shell weak piece frame loose hud hudlive all escape} {
    set ::logged {}
    virusassembler play 2 -mode clock
    steps 3; put; steps 2
    testkit check "play_put_back_$how: (the game has VMD)" {[theirs] ne $want}
    switch -- $how {
        stop { virusassembler stop }
        clear { virusassembler clear }
        level { virusassembler play 1; virusassembler stop }
        escape { ${A}::press Escape }
        tick {
            rename ::virusassembler::game::tick ::virusassembler::game::tick_kept
            proc ::virusassembler::game::tick {args} { error "a fault on purpose" }
            ${A}::Beat
            rename ::virusassembler::game::tick {}
            rename ::virusassembler::game::tick_kept ::virusassembler::game::tick
        }
        start {
            virusassembler stop
            rename ::virusassembler::hud::show ::virusassembler::hud::show_kept
            proc ::virusassembler::hud::show {args} { error "a fault on purpose" }
            testkit err "play_put_back_start: said" { virusassembler play 3 } "*a fault on purpose*"
            rename ::virusassembler::hud::show {}
            rename ::virusassembler::hud::show_kept ::virusassembler::hud::show
        }
        all { foreach m [molinfo list] { if {$m != $mine} { mol delete $m } }; ${A}::Beat }
        default { mol delete [${S}::mol_of $how]; ${A}::Beat }
    }
    settle
    testkit same "play_put_back_$how" [list [st state] [theirs]] [list {} $want]
}
testkit same "play_put_back: no background error" $::bgerrors {}

# --- a step while things move: nothing in it that is slow in VMD
# (VMD's lassign is a script procedure; the kit looks a molecule up in 20 µs)
virusassembler play 2 -mode clock
put; steps 1 0.01
set ::slow {}
proc slow {what call op} {
    # (the kit's own lassign is not the game's)
    if {$what eq "lassign" && ![string match ::virusassembler* [uplevel 1 {namespace current}]]} { return }
    lappend ::slow [list $what [lindex [info level -1] 0]]
}
trace add execution ::lassign enter {slow lassign}
trace add execution ::vmdkit::vmd::owned enter {slow owned}
set before [list [st state] [llength [set ${A}::Moves]]]
# (twenty hundredths: the piece slides all the while, and the clock's words change twice)
steps 20 0.01
trace remove execution ::lassign enter {slow lassign}
trace remove execution ::vmdkit::vmd::owned enter {slow owned}
testkit same "play_step: a piece sliding, the clock running" [list $before [expr {[llength [set ${A}::Moves]] > 0}]] {{playing 1} 1}
testkit same "play_step: no lassign of the game's, no molecule asked of the kit" [lsort -unique $::slow] {}
# (and the trace does see them)
set ::slow {}
trace add execution ::lassign enter {slow lassign}
namespace eval ::virusassembler::play { lassign {1 2} ::seen_a ::seen_b }
trace remove execution ::lassign enter {slow lassign}
testkit same "play_step: one would be seen" [llength $::slow] 1
virusassembler stop

# events
set ::heard {}
set token [${A}::on [list apply {{event} { lappend ::heard $event }}]]
virusassembler play 1 -mode calm; put; steps 20; virusassembler stop
${A}::off $token
testkit same "play_on: heard" [lsort -unique $::heard] {game state}
virusassembler clear
mol delete $mine
vmdkit logto ""
testkit done -min 92
