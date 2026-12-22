# kinesinrun::gui — the panel: a circuit to choose, Play, sound, calm, and the keyboard. It
# acts through the game's commands and follows what happens (drive::on). Never update
# (T-TK4).
#
# The keys act here while a game is open, and in VMD's 3D window, whose first key gives
# this panel the keyboard (from_display): Enter and the space bar cannot be had there.

package require Tcl 8.6-
package require Tk
package require vmdkit
vmdkit need KinesinRun 1.9
package require vmdkit::theme
package require vmdkit::fonts
package require vmdkit::window
package require vmdkit::tip
package require kinesinrun::drive 0.1

namespace eval ::kinesinrun::gui {
    variable w .kinesinrun
    # widgets: circuit play stop sound calm best keys; values under v,<name>
    variable S
    array set S {}
    variable Token ""
    variable KEYS {
        Left left a left A left Right right d right D right Up jump w jump W jump j jump J jump space jump
        m mega M mega Down land s land S land f boost F boost p pause P pause v flyover V flyover
        Return go KP_Enter go n sound N sound c calm C calm Escape panel
    }
    # keys down: keysym → the ms it counts as down until; let go: keysym → ms
    variable Down [dict create]
    variable Up [dict create]
    variable REPEAT 30
}

proc ::kinesinrun::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

proc ::kinesinrun::gui::Make {} {
    variable w
    variable S
    variable Token
    array unset S
    vmdkit theme init Kr
    vmdkit window make $w -title "Kinesin Run" -prefix Kr -layout {main status} -minmain {380 120} \
        -ondestroy ::kinesinrun::gui::Destroyed
    set f [vmdkit window part $w main]
    ttk::label $f.lcircuit -text Circuit
    set S(circuit) [ttk::combobox $f.circuit -state readonly -width 26]
    set i 0
    foreach name [::kinesinrun::course::names] { lappend names "[incr i]  $name" }
    $S(circuit) configure -values $names
    set S(play) [ttk::button $f.play -text Play -command ::kinesinrun::gui::Play]
    set S(stop) [ttk::button $f.stop -text Stop -command {::kinesinrun::gui::Do stop}]
    vmdkit tip add $S(stop) "Close the game: VMD as it was before it"
    set S(best) [ttk::label $f.best -textvariable ::kinesinrun::gui::S(v,best)]
    set S(sound) [ttk::checkbutton $f.sound -text "Sound and music" -variable ::kinesinrun::gui::S(v,sound) \
        -command {::kinesinrun::gui::Do sound $::kinesinrun::gui::S(v,sound)}]
    set S(calm) [ttk::checkbutton $f.calm -text Calm -variable ::kinesinrun::gui::S(v,calm) \
        -command {::kinesinrun::gui::Do calm $::kinesinrun::gui::S(v,calm)}]
    vmdkit tip add $S(calm) "The view neither shakes nor zooms, and nothing flashes"
    set S(keys) [ttk::label $f.keys -justify left -text "← → A D  another lane\n↑ W J Space  jump     M  mega jump, over the wide breaks\n↓ S  land at once     F  ATP boost: smash through\nP  pause     V  flyover     N  sound     C  calm\nEnter or J  goes on     Esc  back to this panel"]
    grid $f.lcircuit $f.circuit $f.play $f.stop -sticky w -padx 4 -pady 4
    grid $f.best -row 1 -column 1 -columnspan 3 -sticky w -padx 4 -pady {0 4}
    grid $f.sound -row 2 -column 1 -sticky w -padx 4 -pady 2
    grid $f.calm -row 2 -column 2 -columnspan 2 -sticky w -padx 4 -pady 2
    grid $f.keys -row 3 -column 0 -columnspan 4 -sticky w -padx 4 -pady {8 4}
    grid columnconfigure $f 3 -weight 1
    $S(circuit) current $::kinesinrun::drive::Last
    bind $S(circuit) <<ComboboxSelected>> ::kinesinrun::gui::Chosen
    # a bind tag ahead of every part's own: a key of the game is no key of a button
    bind KinesinRunKeys <KeyPress> {::kinesinrun::gui::KeyDown %K}
    # (Command-W is the window's, not a jump)
    foreach with {Command Control} { bind KinesinRunKeys <$with-KeyPress> {# not the game's} }
    bind KinesinRunKeys <KeyRelease> {::kinesinrun::gui::KeyUp %K}
    foreach part [Below $w] { bindtags $part [linsert [bindtags $part] 0 KinesinRunKeys] }
    bind $w <FocusOut> {::kinesinrun::gui::Left %W %d}
    set Token [::kinesinrun::drive::on ::kinesinrun::gui::Heard]
    vmdkit window fit $w
    Follow
}

proc ::kinesinrun::gui::Below {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[Below $child] }
    return $out
}

# The panel closed: the game too, VMD as it was.
proc ::kinesinrun::gui::Destroyed {top} {
    variable S
    variable Token
    variable Down
    if {$Token ne ""} { ::kinesinrun::drive::off $Token; set Token "" }
    set Down [dict create]
    array unset S
    ::kinesinrun::drive::stop
}

# A command of the game's; its error goes to the status line.
proc ::kinesinrun::gui::Do {args} {
    variable w
    if {[catch { ::kinesinrun {*}$args } err]} { vmdkit window status $w $err; return 0 }
    return 1
}
proc ::kinesinrun::gui::Running {} { expr {[dict get [::kinesinrun::drive::status] state] eq "running"} }
proc ::kinesinrun::gui::Open {} { expr {[dict get [::kinesinrun::drive::status] state] ne "closed"} }

# --- the game -------------------------------------------------------------------------------------

proc ::kinesinrun::gui::Play {} {
    variable w
    variable S
    if {[Open]} {
        ::kinesinrun::drive::press [expr {[dict get [::kinesinrun::drive::status] state] eq "running" ? "pause" : "go"}]
    } elseif {![Do play [expr {[$S(circuit) current] + 1}]]} return
    focus $w
}
proc ::kinesinrun::gui::Chosen {} {
    variable w
    variable S
    if {[Open]} { Do play [expr {[$S(circuit) current] + 1}] } else Best
    focus $w
}

# What happened in the game.
proc ::kinesinrun::gui::Heard {event args} { if {$event in {state sound}} Follow }

# The panel as the game is.
proc ::kinesinrun::gui::Follow {} {
    variable w
    variable S
    if {![info exists S(play)] || ![winfo exists $S(play)]} return
    set st [::kinesinrun::drive::status]
    set state [dict get $st state]
    if {$state ne "closed"} { $S(circuit) current [dict get $st circuit n] }
    $S(play) configure -text [dict get {closed Play title Run flyover Run running Pause paused "Go on" replay Skip result "Go on"} $state]
    $S(stop) state [expr {$state eq "closed" ? "disabled" : "!disabled"}]
    set S(v,sound) [::kinesinrun::drive::sound]
    # (closed, it is not known: the player is started with the game)
    if {[::kinesinrun::sound::state] eq "failed"} {
        $S(sound) configure -text "No sound on this computer" -state disabled
    } else { $S(sound) configure -text "Sound and music" -state normal }
    set S(v,calm) [::kinesinrun::drive::calm]
    Best
    vmdkit window status $w [switch $state {
        closed { set - "Play opens the game in VMD's window." }
        title { set - "Enter or J runs. Left and Right choose the circuit." }
        flyover { set - "Over the circuit. Enter or J runs." }
        running { set - "The keys are this panel's: keep it in front." }
        paused { set - "Paused. P, J or Enter goes on." }
        replay { set - "Delivered. Enter or J skips the replay." }
        result { set - "Enter or J goes on." }
    }]
}
proc ::kinesinrun::gui::Best {} {
    variable S
    set r [::kinesinrun::records::best [$S(circuit) current]]
    if {$r eq ""} { set S(v,best) "Not delivered yet" } else {
        set S(v,best) "Best: [dict get $r score] points, [dict get $r count] pickups, [dict get $r medal] medal"
    }
}

# --- the keys -------------------------------------------------------------------------------------

# A key pressed. While a game is open its keys go no further (-code break), so that Enter
# or the space bar does not press the button in focus as well. Held, an arrow goes on in a
# run (the keyboard repeats it); all else acts once.
proc ::kinesinrun::gui::KeyDown {keysym} {
    variable KEYS
    variable Down
    variable Up
    variable REPEAT
    if {![dict exists $KEYS $keysym] || ![Open]} return
    set ms [clock milliseconds]
    # (macOS presses again and again; X11 lets go and presses at once)
    set repeat [expr {([dict exists $Down $keysym] && $ms < [dict get $Down $keysym]) || ([dict exists $Up $keysym] && $ms - [dict get $Up $keysym] < $REPEAT)}]
    dict set Down $keysym Inf
    dict unset Up $keysym
    set does [dict get $KEYS $keysym]
    if {!$repeat || ($does in {left right land} && [Running])} { Act $does }
    return -code break
}
proc ::kinesinrun::gui::KeyUp {keysym} {
    variable Down
    variable Up
    if {[dict exists $Down $keysym]} { dict unset Down $keysym; dict set Up $keysym [clock milliseconds] }
}
proc ::kinesinrun::gui::Act {does} {
    if {$does eq "panel"} {
        if {[dict get [::kinesinrun::drive::status] state] eq "running"} { ::kinesinrun::drive::press pause }
    } else { ::kinesinrun::drive::press $does }
}

# A key of VMD's 3D window, which never says when it is let go: it acts once, and the
# panel has the keyboard from then on. What a key switches is not switched back by the
# same key still held.
proc ::kinesinrun::gui::from_display {keysym} {
    variable w
    variable KEYS
    variable Down
    if {![winfo exists $w]} { show }
    if {[dict exists $KEYS $keysym] && [Open]} {
        set does [dict get $KEYS $keysym]
        Act $does
        if {$does in {pause flyover sound calm}} { dict set Down $keysym [expr {[clock milliseconds] + 600}] }
        if {$does eq "panel"} { raise $w }
    }
    focus -force $w
    return ""
}

# The keyboard gone to another window: no key is held.
proc ::kinesinrun::gui::Left {widget detail} {
    variable w
    variable Down
    if {$widget eq $w && $detail ne "NotifyInferior"} { set Down [dict create] }
}

package provide kinesinrun::gui 0.1.0
