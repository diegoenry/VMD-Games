# druginvaders::gui — the window and the keyboard: the arcade part window, and what of the
# game it shows. It draws what the driver says is there.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require druginvaders::drive 0.1
package require druginvaders::canvas 0.1
package require druginvaders::view 0.1
package require druginvaders::hud 0.1

# (not .druginvaders: that is the first game's, tk/druginvaders)
::vmdgames::arcade::use window ::druginvaders::gui {
    TITLE "Drug Invaders"
    W .druginvaders2
    KEYS {
        Left left Right right Up up Down down a left A left d right D right w up W up s down S down
        j X J X i Y I Y k A K A l B L B z X Z X x Y X Y c A C A v B V B
        space dodge e blast E blast Return go KP_Enter go BackSpace back p pause P pause Escape pause
        m sound M sound t calm T calm minus smaller equal larger plus larger
    }
}

proc ::druginvaders::gui::Heard {what args} {
    switch $what {
        frame { Draw {*}$args }
        state {
            switch [lindex $args 0] {
                title - brief { ::druginvaders::view::reset }
                play { if {[dict get $::druginvaders::drive::St t] == 0} { ::druginvaders::view::banner "STAGE [expr {[dict get $::druginvaders::drive::St stage] + 1}]" "" 1.2 } }
            }
        }
    }
}

proc ::druginvaders::gui::Draw {dt events} {
    set state [::druginvaders::drive::state]
    set st $::druginvaders::drive::St
    if {$state eq "paused"} { set dt 0.0 }
    set ::druginvaders::view::T [expr {$::druginvaders::view::T + $dt}]
    ::druginvaders::canvas::begin
    if {$state in {play paused ending clear over result}} {
        foreach e $events { ::druginvaders::view::felt $e $st }
        ::druginvaders::view::field $st $dt
    } else { ::druginvaders::view::Stars $dt }
    ::druginvaders::hud::screen $state $st
    ::druginvaders::canvas::end
}

package provide druginvaders::gui 0.1.0
