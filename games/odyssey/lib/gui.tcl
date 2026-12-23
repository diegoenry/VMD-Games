# odyssey::gui — the panel: a difficulty to choose, Play, the lab, sound, calm, a game
# controller, and the keyboard. It
# acts through the game's commands and follows what happens (drive::on). Never update
# (T-TK4).
#
# The keys act here while a game is open, and in VMD's 3D window, whose first key gives
# this panel the keyboard (from_display): Enter and the space bar cannot be had there.

package require Tcl 8.6-
package require Tk
package require vmdkit
vmdkit need Odyssey 1.9
package require vmdkit::theme
package require vmdkit::fonts
package require vmdkit::window
package require vmdkit::tip
package require vmdgames::arcade 0.1
package require odyssey::drive 0.1

namespace eval ::odyssey::gui {
    # (not .odyssey: that is the first game's, 3d/odyssey)
    variable w .odyssey2
    # widgets: level play stop lab sound calm pad best keys; values under v,<name>
    variable S
    array set S {}
    variable Token ""
}
::vmdgames::arcade::use keyboard ::odyssey::gui {
    KEYS {
        Left left Right right Up up Down down d act D act space act
        f faster F faster b slower B slower g focus G focus p pause P pause i lab I lab
        1 1 2 2 3 3 n sound N sound c calm C calm Return go KP_Enter go Escape panel
    }
    HELD {left right up down}
    ONCE {pause lab sound calm}
}

proc ::odyssey::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    wm deiconify $w
    raise $w
    return $w
}

proc ::odyssey::gui::Make {} {
    variable w
    variable S
    variable Token
    array unset S
    vmdkit theme init Od
    vmdkit window make $w -title "Odyssey" -prefix Od -layout {main status} -minmain {380 120} \
        -ondestroy ::odyssey::gui::Destroyed
    set f [vmdkit window part $w main]
    ttk::label $f.llevel -text Difficulty
    set S(level) [ttk::combobox $f.level -state readonly -width 12]
    $S(level) configure -values [lmap n {0 1 2} { ::odyssey::story::level $n }]
    set S(play) [ttk::button $f.play -text Play -command ::odyssey::gui::Play]
    set S(lab) [ttk::button $f.lab -text Lab -command {::odyssey::gui::Press lab}]
    vmdkit tip add $S(lab) "The game's molecules, to turn and look into"
    set S(stop) [ttk::button $f.stop -text Stop -command {::odyssey::gui::Do stop}]
    vmdkit tip add $S(stop) "Close the game: VMD as it was before it"
    set S(best) [ttk::label $f.best -textvariable ::odyssey::gui::S(v,best)]
    foreach {k text} {sound "Sound and music" calm Calm} {
        set S($k) [ttk::checkbutton $f.$k -text $text -variable ::odyssey::gui::S(v,$k) -command "::odyssey::gui::Do $k \$::odyssey::gui::S(v,$k)"]
    }
    set S(pad) [ttk::checkbutton $f.pad -text "Game controller" -variable ::odyssey::gui::S(v,pad) -command ::odyssey::gui::Pad]
    vmdkit tip add $S(calm) "The view neither shakes nor zooms, and nothing flashes"
    vmdkit tip add $S(pad) "An Xbox controller, or another that macOS knows"
    set S(keys) [ttk::label $f.keys -justify left -text "Arrows  steer     D or Space  act: recover, decoy, pass\nF  faster     B  slower     G  Focus     P  pause\nI  the lab     1 2 3  difficulty, at the title\nN  sound     C  calm     Enter  goes on\nEsc  pauses, back to this panel"]
    grid $f.llevel $f.level $f.play $f.lab $f.stop -sticky w -padx 4 -pady 4
    grid $f.best -row 1 -column 1 -columnspan 4 -sticky w -padx 4 -pady {0 4}
    grid $f.sound -row 2 -column 1 -sticky w -padx 4 -pady 2
    grid $f.calm -row 2 -column 2 -sticky w -padx 4 -pady 2
    grid $f.pad -row 2 -column 3 -columnspan 2 -sticky w -padx 4 -pady 2
    grid $f.keys -row 3 -column 0 -columnspan 5 -sticky w -padx 4 -pady {8 4}
    grid columnconfigure $f 4 -weight 1
    $S(level) current $::odyssey::drive::Last
    bind $S(level) <<ComboboxSelected>> ::odyssey::gui::Chosen
    # a bind tag ahead of every part's own: a key of the game is no key of a button
    bind OdysseyKeys <KeyPress> {::odyssey::gui::KeyDown %K}
    # (Command-W is the window's, not the game's)
    foreach with {Command Control} { bind OdysseyKeys <$with-KeyPress> {# not the game's} }
    bind OdysseyKeys <KeyRelease> {::odyssey::gui::KeyUp %K}
    foreach part [Below $w] { bindtags $part [linsert [bindtags $part] 0 OdysseyKeys] }
    bind $w <FocusOut> {::odyssey::gui::Left %W %d}
    set Token [::odyssey::drive::on ::odyssey::gui::Heard]
    vmdkit window fit $w
    Follow
}

# The panel closed: the game too, VMD as it was.
proc ::odyssey::gui::Destroyed {top} {
    variable S
    variable Token
    variable Down
    if {$Token ne ""} { ::odyssey::drive::off $Token; set Token "" }
    set Down [dict create]
    array unset S
    ::odyssey::drive::stop
}

# A command of the game's; its error goes to the status line.
proc ::odyssey::gui::Do {args} {
    variable w
    if {[catch { ::odyssey {*}$args } err]} { vmdkit window status $w $err; return 0 }
    return 1
}
proc ::odyssey::gui::State {} { dict get [::odyssey::drive::status] state }
# (the lab's arrows go on while held, as a flight's do)
proc ::odyssey::gui::Running {} { expr {[State] in {flight title lab}} }
proc ::odyssey::gui::Open {} { expr {[State] ne "closed"} }

# --- the game -------------------------------------------------------------------------------------

proc ::odyssey::gui::Press {key} {
    variable w
    ::odyssey::drive::press $key
    focus $w
}
proc ::odyssey::gui::Play {} {
    variable w
    variable S
    if {![Open]} {
        if {[Do play [expr {[$S(level) current] + 1}]]} { focus $w }
    } elseif {[State] eq "flight"} { Press pause } else { Press go }
}
proc ::odyssey::gui::Chosen {} {
    variable w
    variable S
    if {[Open]} { Do play [expr {[$S(level) current] + 1}] } else Best
    focus $w
}
proc ::odyssey::gui::Pad {} {
    variable w
    variable S
    # (the change of state is told, and shown by Follow; one that could not start too)
    ::odyssey::drive::gamepad $S(v,pad)
    Follow
    focus $w
}

# What happened in the game.
proc ::odyssey::gui::Heard {event args} { if {$event in {state sound pad}} Follow }

# The panel as the game is.
proc ::odyssey::gui::Follow {} {
    variable w
    variable S
    if {![info exists S(play)] || ![winfo exists $S(play)]} return
    set st [::odyssey::drive::status]
    set state [dict get $st state]
    if {$state ne "closed"} { $S(level) current [dict get $st level] }
    $S(play) configure -text [dict get {closed Play title Fly flight Pause paused "Go on" scene Skip card "Go on" lab Back replay Skip result "Go on"} $state]
    $S(stop) state [lindex {!disabled disabled} [expr {$state eq "closed"}]]
    $S(lab) state [lindex {disabled !disabled} [expr {$state in {title flight paused card result}}]]
    set S(v,sound) [::odyssey::drive::sound]
    # (closed, it is not known: the player is started with the game)
    if {[::odyssey::sound::state] eq "failed"} {
        $S(sound) configure -text "No sound on this computer" -state disabled
    } else { $S(sound) configure -text "Sound and music" -state normal }
    set S(v,calm) [::odyssey::drive::calm]
    set pad [::odyssey::drive::gamepad]
    set S(v,pad) [expr {$pad in {starting waiting connected}}]
    Best
    set text [dict get {
        closed "Play opens the game in VMD's window."
        title "Arrows steer: try it. D or Enter flies, 1 2 3 choose the difficulty."
        flight "The keys are this panel's: keep it in front."
        paused "Paused. P, D or Enter goes on."
        scene "Kite is found. Any key goes on."
        card "D or Enter goes on."
        lab "Arrows turn it, 1 2 3 choose, D plays the turn. I goes back."
        replay "Home. D or Enter skips the replay."
        result "D or Enter goes on."
    } $state]
    switch $pad {
        starting { append text " Looking for a controller." }
        waiting { append text " No controller found yet." }
        connected { append text " Controller connected." }
        failed { set text "No controller: [::odyssey::pad::why]." }
    }
    vmdkit window status $w $text
}
proc ::odyssey::gui::Best {} {
    variable S
    set r [::odyssey::records::best [$S(level) current]]
    if {$r eq ""} { set S(v,best) "Not flown home yet" } else {
        set S(v,best) "Best: [dict get $r score] points, [dict get $r medal] medal"
    }
}

package provide odyssey::gui 0.1.0
