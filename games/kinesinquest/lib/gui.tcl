# kinesinquest::gui — the window and the keyboard: the arcade part window, and what of the
# game it shows.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require kinesinquest::drive 0.1
package require kinesinquest::canvas 0.1
package require kinesinquest::view 0.1
package require kinesinquest::hud 0.1

# (not .kinesinrun nor .kinesin: those are other games')
::vmdgames::arcade::use window ::kinesinquest::gui {
    TITLE "Kinesin Quest"
    W .kinesinquest
    KEYS {
        Left left a left A left Right right d right D right space jump Up jump w jump W jump
        j shoot J shoot x shoot X shoot f shoot F shoot Down duck s duck S duck c put C put
        Shift_L boost Shift_R boost k boost K boost
        Return go KP_Enter go BackSpace back p pause P pause Escape pause
        m sound M sound t calm T calm minus smaller equal larger plus larger
    }
}

proc ::kinesinquest::gui::Heard {what args} {
    switch $what {
        frame { Draw {*}$args }
        state {
            set st $::kinesinquest::drive::St
            switch [lindex $args 0] {
                title { ::kinesinquest::view::reset }
                play { if {[dict get $st t] == 0} { ::kinesinquest::view::scene [dict get $st level]; ::kinesinquest::view::reset $st } }
            }
        }
    }
}

proc ::kinesinquest::gui::Draw {dt events} {
    set state [::kinesinquest::drive::state]
    set st $::kinesinquest::drive::St
    if {$state eq "paused"} { set dt 0.0 }
    set ::kinesinquest::view::T [expr {$::kinesinquest::view::T + $dt}]
    ::kinesinquest::canvas::begin
    ::kinesinquest::view::backdrop $::kinesinquest::drive::Level
    if {$st ne ""} {
        foreach e $events { ::kinesinquest::view::felt $e $st }
        ::kinesinquest::view::level $st $dt
    } else { ::kinesinquest::view::Behind [expr {$::kinesinquest::view::T * 40}] }
    ::kinesinquest::hud::screen $state $st
    ::kinesinquest::canvas::end
}

package provide kinesinquest::gui 0.1.0
