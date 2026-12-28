# kinesinrun::gui — the panel: a circuit to choose, Play, sound, calm, and the keyboard. It
# acts through the game's commands and follows what happens (drive::on). Never update
# (T-TK4).
#
# The keys act here while a game is open, and in VMD's 3D window, whose first key gives
# this panel the keyboard (from_display): Enter and the space bar cannot be had there.

package require Tcl 8.6-
package require Tk
package require vmdgames::arcade 0.1
package require kinesinrun::drive 0.1

namespace eval ::kinesinrun::gui {
    variable w .kinesinrun
    # (the part's S has the widgets: circuit play stop sound calm best keys)
}
::vmdgames::arcade::use panel ::kinesinrun::gui {}
::vmdgames::arcade::use keyboard ::kinesinrun::gui {
    KEYS {
        Left left a left A left Right right d right D right Up jump w jump W jump j jump J jump space jump
        m mega M mega Down land s land S land f boost F boost p pause P pause v flyover V flyover
        Return go KP_Enter go n sound N sound c calm C calm Escape panel
    }
    HELD {left right land}
    ONCE {pause flyover sound calm}
}

proc ::kinesinrun::gui::Make {} {
    variable w
    variable S
    set f [Panel $w "Kinesin Run"]
    ttk::label $f.lcircuit -text Circuit
    set S(circuit) [ttk::combobox $f.circuit -state readonly -width 26]
    set i 0
    foreach name [::kinesinrun::course::names] { lappend names "[incr i]  $name" }
    $S(circuit) configure -values $names
    set S(play) [ttk::button $f.play -text Play -command ::kinesinrun::gui::Play]
    Usual $f
    set S(keys) [ttk::label $f.keys -justify left -text "← → A D  another lane (between runs: circuit)\n↑ W J Space  jump     M  mega jump, over the wide breaks\n↓ S  land at once     F  ATP boost: smash through\nP  pause     V  flyover     N  sound     C  calm\nEnter or a jump key  goes on     Esc  back to this panel"]
    grid $f.lcircuit $f.circuit $f.play $f.stop -sticky w -padx 4 -pady 4
    grid $f.best -row 1 -column 1 -columnspan 3 -sticky w -padx 4 -pady {0 4}
    grid $f.sound -row 2 -column 1 -sticky w -padx 4 -pady 2
    grid $f.calm -row 2 -column 2 -columnspan 2 -sticky w -padx 4 -pady 2
    grid $f.keys -row 3 -column 0 -columnspan 4 -sticky w -padx 4 -pady {8 4}
    grid columnconfigure $f 3 -weight 1
    $S(circuit) current $::kinesinrun::drive::Last
    bind $S(circuit) <<ComboboxSelected>> [list ::kinesinrun::gui::Chosen $S(circuit)]
    Wire $w KinesinRunKeys
}

proc ::kinesinrun::gui::Running {} { expr {[dict get [::kinesinrun::drive::status] state] eq "running"} }

# --- the game -------------------------------------------------------------------------------------

proc ::kinesinrun::gui::Play {} {
    variable w
    variable S
    if {[Open]} {
        ::kinesinrun::drive::press [expr {[dict get [::kinesinrun::drive::status] state] eq "running" ? "pause" : "go"}]
    } elseif {![Do play [expr {[$S(circuit) current] + 1}]]} return
    focus $w
}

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
    Choices
    PanelStatus $w [switch $state {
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

package provide kinesinrun::gui 0.1.0
