# odyssey::gui — the panel: a difficulty to choose, Play, the lab, sound, calm, a game
# controller, and the keyboard. It
# acts through the game's commands and follows what happens (drive::on). Never update
# (T-TK4).
#
# The keys act here while a game is open, and in VMD's 3D window, whose first key gives
# this panel the keyboard (from_display): Enter and the space bar cannot be had there.

package require Tcl 8.6-
package require Tk
package require vmdgames::arcade 0.1
package require odyssey::drive 0.1

namespace eval ::odyssey::gui {
    # (not .odyssey: that is the first game's, 3d/odyssey)
    variable w .odyssey2
    # (the part's S has the widgets: level play stop lab sound calm pad best keys)
}
::vmdgames::arcade::use panel ::odyssey::gui {}
::vmdgames::arcade::use keyboard ::odyssey::gui {
    KEYS {
        Left left Right right Up up Down down d act D act space act
        f faster F faster b slower B slower g focus G focus p pause P pause i lab I lab
        1 1 2 2 3 3 n sound N sound c calm C calm Return go KP_Enter go Escape panel
    }
    HELD {left right up down}
    ONCE {pause lab sound calm}
}

proc ::odyssey::gui::Make {} {
    variable w
    variable S
    set f [Panel $w "Odyssey"]
    ttk::label $f.llevel -text Difficulty
    set S(level) [ttk::combobox $f.level -state readonly -width 12]
    $S(level) configure -values [lmap n {0 1 2} { ::odyssey::story::level $n }]
    set S(play) [ttk::button $f.play -text Play -command ::odyssey::gui::Play]
    set S(lab) [ttk::button $f.lab -text Lab -command {::odyssey::gui::Press lab}]
    Tip $S(lab) "The game's molecules, to turn and look into"
    Usual $f
    set S(pad) [ttk::checkbutton $f.pad -text "Game controller" -variable ::odyssey::gui::S(v,pad) -command ::odyssey::gui::Pad]
    Tip $S(pad) "An Xbox controller, or another that macOS knows"
    set S(keys) [ttk::label $f.keys -justify left -text "Arrows  steer     D or Space  act: recover, decoy, pass\nF  faster     B  slower     G  Focus     P  pause\nI  the lab     1 2 3  difficulty, at the title\nN  sound     C  calm     Enter  goes on\nEsc  pauses, back to this panel"]
    grid $f.llevel $f.level $f.play $f.lab $f.stop -sticky w -padx 4 -pady 4
    grid $f.best -row 1 -column 1 -columnspan 4 -sticky w -padx 4 -pady {0 4}
    grid $f.sound -row 2 -column 1 -sticky w -padx 4 -pady 2
    grid $f.calm -row 2 -column 2 -sticky w -padx 4 -pady 2
    grid $f.pad -row 2 -column 3 -columnspan 2 -sticky w -padx 4 -pady 2
    grid $f.keys -row 3 -column 0 -columnspan 5 -sticky w -padx 4 -pady {8 4}
    grid columnconfigure $f 4 -weight 1
    $S(level) current $::odyssey::drive::Last
    bind $S(level) <<ComboboxSelected>> [list ::odyssey::gui::Chosen $S(level)]
    Wire $w OdysseyKeys
}

proc ::odyssey::gui::State {} { dict get [::odyssey::drive::status] state }
# (the lab's arrows go on while held, as a flight's do)
proc ::odyssey::gui::Running {} { expr {[State] in {flight title lab}} }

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
proc ::odyssey::gui::Pad {} {
    variable w
    variable S
    # (the change of state is told, and shown by Follow; one that could not start too)
    ::odyssey::drive::gamepad $S(v,pad)
    Follow
    focus $w
}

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
    Choices
    set pad [::odyssey::drive::gamepad]
    set S(v,pad) [expr {$pad in {starting waiting connected}}]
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
    PanelStatus $w $text
}
proc ::odyssey::gui::Best {} {
    variable S
    set r [::odyssey::records::best [$S(level) current]]
    if {$r eq ""} { set S(v,best) "Not flown home yet" } else {
        set S(v,best) "Best: [dict get $r score] points, [dict get $r medal] medal"
    }
}

package provide odyssey::gui 0.1.0
