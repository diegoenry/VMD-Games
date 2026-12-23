# druginvaders::gui — the window: the field, and the keyboard. It draws what the driver says
# is there. Never update (T-TK4).
#
# Closed, the window is hidden and not destroyed: VMD's Extensions menu keeps its name and
# from then on only shows it and hides it (menu … on, off; its close button does the
# latter). So the game begins when the window is shown, and ends when it is hidden.

package require Tcl 8.6-
package require Tk
package require druginvaders::drive 0.1
package require druginvaders::art 0.1
package require druginvaders::view 0.1
package require druginvaders::hud 0.1

namespace eval ::druginvaders::gui {
    namespace export show
    # (not .druginvaders: that is the first game's, tk/druginvaders)
    variable w .druginvaders2
    variable KEYS {
        Left left Right right Up up Down down a left A left d right D right w up W up s down S down
        j X J X i Y I Y k A K A l B L B z X Z X x Y X Y c A C A v B V B
        space dodge e blast E blast Return go KP_Enter go BackSpace back p pause P pause Escape pause
        m sound M sound t calm T calm minus smaller equal larger plus larger
    }
    variable Token ""
    variable Up {}             ;# key -> the after that lets it go
    variable Held              ;# key -> what it does, while it is down
    array set Held {}
}

proc ::druginvaders::gui::show {} {
    variable w
    if {![winfo exists $w]} { Make }
    Wake
    wm deiconify $w
    raise $w
    focus $w
    return $w
}

proc ::druginvaders::gui::Make {} {
    variable w
    toplevel $w -background black
    wm withdraw $w
    wm title $w "Drug Invaders"
    wm resizable $w 0 0
    canvas $w.c -highlightthickness 0 -borderwidth 0 -background black
    pack $w.c
    wm protocol $w WM_DELETE_WINDOW [list wm withdraw $w]
    bind $w <Destroy> {if {"%W" eq $::druginvaders::gui::w} ::druginvaders::gui::Asleep}
    bind $w <Map> {if {"%W" eq $::druginvaders::gui::w} ::druginvaders::gui::Shown}
    bind $w <Unmap> {if {"%W" eq $::druginvaders::gui::w} ::druginvaders::gui::Shown}
    bind $w <KeyPress> {::druginvaders::gui::Key %K 1}
    bind $w <KeyRelease> {::druginvaders::gui::Key %K 0}
    # (Command-W is the window's, not the game's)
    foreach with {Command Control} { bind $w <$with-KeyPress> {# not the game's} }
    bind $w <FocusOut> {if {"%W" eq $::druginvaders::gui::w && "%d" ne "NotifyInferior"} ::druginvaders::gui::Left}
    bind $w.c <Button-1> [list focus $w]
}

# The pictures and the game there; and gone.
proc ::druginvaders::gui::Wake {} {
    variable w
    variable Token
    if {$Token eq ""} {
        Sized [::druginvaders::art::fitting [winfo screenwidth $w] [winfo screenheight $w]]
        set Token [::druginvaders::drive::on ::druginvaders::gui::Heard]
    }
    if {[::druginvaders::drive::state] eq "closed"} { ::druginvaders::drive::start }
}
proc ::druginvaders::gui::Asleep {} {
    variable w
    variable Token
    if {$Token eq ""} return
    ::druginvaders::drive::off $Token
    set Token ""
    NoKeys
    ::druginvaders::drive::stop
    if {[winfo exists $w.c]} { $w.c delete all }
    ::druginvaders::view::forget
    ::druginvaders::art::forget
    if {[winfo exists $w] && [wm state $w] ne "withdrawn"} { wm withdraw $w }
}

# The window shown, hidden or put in the Dock, by whomever: as it is now, not as the event
# says (it may come late).
proc ::druginvaders::gui::Shown {} {
    variable w
    switch [wm state $w] {
        normal { Wake }
        withdrawn { Asleep }
        iconic { NoKeys; if {[::druginvaders::drive::state] eq "play"} { ::druginvaders::drive::press pause } }
    }
}

# The field drawn at another size.
proc ::druginvaders::gui::Sized {z} {
    variable w
    ::druginvaders::art::use $z
    $w.c configure -width [expr {round(1280 * $z)}] -height [expr {round(720 * $z)}]
    ::druginvaders::view::onto $w.c
}
proc ::druginvaders::gui::Step {by} {
    variable w
    set all [::druginvaders::art::sizes]
    set most [::druginvaders::art::fitting [winfo screenwidth $w] [winfo screenheight $w]]
    set i [expr {[lsearch $all [::druginvaders::art::size]] + $by}]
    if {$i < 0 || $i >= [llength $all] || [lindex $all $i] > $most} return
    Sized [lindex $all $i]
}

# No key is held any more. (What is let go in another window is not told here.)
proc ::druginvaders::gui::NoKeys {} {
    variable Up
    variable Held
    dict for {k a} $Up { after cancel $a }
    set Up {}
    array unset Held
}
proc ::druginvaders::gui::Left {} { NoKeys; ::druginvaders::drive::lost_focus }

# A key down or up. A letter is one key, with Shift or without. (X11 says a held key goes up
# and down again at once: up counts only when no down follows.)
proc ::druginvaders::gui::Key {keysym down} {
    variable KEYS
    variable Up
    variable Held
    if {![dict exists $KEYS $keysym]} return
    set name [dict get $KEYS $keysym]
    if {$name in {smaller larger}} { if {$down} { Step [lindex {-1 1} [expr {$name eq "larger"}]] }; return }
    set key [string tolower $keysym]
    if {!$down} {
        if {[info exists Held($key)] && ![dict exists $Up $key]} { dict set Up $key [after 12 [list ::druginvaders::gui::LetGo $key]] }
        return
    }
    if {[dict exists $Up $key]} { after cancel [dict get $Up $key]; dict unset Up $key; return }
    if {[info exists Held($key)]} return
    set Held($key) $name
    ::druginvaders::drive::keyed $name 1
}
proc ::druginvaders::gui::LetGo {key} {
    variable Up
    variable Held
    dict unset Up $key
    set name $Held($key)
    unset Held($key)
    # (another key for the same may be down still)
    foreach {k n} [array get Held] { if {$n eq $name} return }
    ::druginvaders::drive::keyed $name 0
}

proc ::druginvaders::gui::Heard {what args} {
    variable w
    if {$::druginvaders::gui::Token eq "" || ![winfo exists $w.c]} return
    switch $what {
        frame { Draw {*}$args }
        state {
            switch [lindex $args 0] {
                closed { Asleep }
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
    ::druginvaders::view::begin $dt
    if {$state in {play paused ending clear over result}} {
        foreach e $events { ::druginvaders::view::felt $e $st }
        ::druginvaders::view::field $st $dt
    } else { ::druginvaders::view::Stars $dt }
    ::druginvaders::hud::screen $state $st
    ::druginvaders::view::end
}

package provide druginvaders::gui 0.1.0
