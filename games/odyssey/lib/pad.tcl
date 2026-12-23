# odyssey::pad — a game controller, started only when asked for: the arcade part of that
# name, and what each button and the stick do here: what a key does. When the helper dies or
# the controller goes, the game pauses and says so.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use pad ::odyssey::pad {TITLE Odyssey}
namespace eval ::odyssey::pad {
    variable DOES {A act B pause MENU pause X lab Y go LB focus RB focus LT slower RT faster LEFT left RIGHT right UP up DOWN down}
    # what goes on while it is held, and after how many ms again
    variable AGAIN {left 145 right 145 up 145 down 145 slower 250 faster 250}
    variable DEAD 0.45         ;# how far the stick is pushed before it steers
    variable Down {}           ;# what is held: button, or side of the stick → action
    variable Timer             ;# action → when it is done again
    array set Timer {}
    variable Press ""          ;# a command called with an action
    variable Event ::odyssey::pad::Heard
}

proc ::odyssey::pad::Heard {what args} {
    variable DOES
    variable DEAD
    if {$what ne "stick"} {
        if {[dict exists $DOES [lindex $args 0]]} { Held [lindex $args 0] [dict get $DOES [lindex $args 0]] [expr {$what eq "down"}] }
        return
    }
    lassign $args x y
    Held stick-x- left [expr {$x < -$DEAD}]
    Held stick-x+ right [expr {$x > $DEAD}]
    Held stick-y- up [expr {$y < -$DEAD}]
    Held stick-y+ down [expr {$y > $DEAD}]
}

proc ::odyssey::pad::Held {by does on} {
    variable Down
    if {!$on} { dict unset Down $by; return }
    if {[dict exists $Down $by]} return
    set new [expr {$does ni [dict values $Down]}]
    dict set Down $by $does
    if {$new} { Do $does }
}

proc ::odyssey::pad::Do {does} {
    variable AGAIN
    variable Down
    variable Timer
    variable Press
    if {[info exists Timer($does)]} { after cancel $Timer($does) }
    if {$does ni [dict values $Down]} return
    if {[dict exists $AGAIN $does]} { set Timer($does) [after [dict get $AGAIN $does] [list ::odyssey::pad::Do $does]] }
    if {$Press ne ""} { uplevel #0 [list {*}$Press $does] }
}

# Nothing is held any more.
proc ::odyssey::pad::let_go {} { variable Down; set Down {} }

package provide odyssey::pad 0.1.0
