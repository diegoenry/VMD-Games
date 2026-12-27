# racetrack::keys — which driving keys are held (pure Tcl).
#
# A key is held from its press to its release. Systems repeat a held key:
# X11 sends a release and a press each time, Aqua presses only. A release
# is therefore believed only when no press of the same key follows within
# 30 ms; a press while held changes nothing.
#
# A key may be pressed provisionally, when its release cannot be heard (the 3D
# window's): it is let go after some time unless it is pressed again, as the
# system does for a key still held.
#
# The state is a dict {held {action …} pending {action release-ms …}
# until {action ms …}};
# times are milliseconds (clock milliseconds in the window).

package require Tcl 8.6-

namespace eval ::racetrack::keys {
    variable REPEAT_MS 30
    variable MAP {
        Up throttle w throttle W throttle
        Down brake s brake S brake
        Left left a left A left
        Right right d right D right
        space boost
    }
}

proc ::racetrack::keys::new {} { dict create held {} pending {} until {} }

# The driving action of a keysym, or "".
proc ::racetrack::keys::action {keysym} {
    variable MAP
    if {[dict exists $MAP $keysym]} { return [dict get $MAP $keysym] }
    return ""
}

# Pressed at ms; with a time, only until then unless it is pressed again.
proc ::racetrack::keys::press {state keysym ms {until ""}} {
    set a [action $keysym]
    if {$a eq ""} { return $state }
    dict unset state pending $a
    if {$until eq ""} {
        dict unset state until $a
    } elseif {[dict exists $state until $a] || $a ni [held $state $ms]} {
        # (provisional still, or not held: held until the later time)
        dict set state until $a $until
    }
    if {$a ni [dict get $state held]} { dict lappend state held $a }
    return $state
}

proc ::racetrack::keys::release {state keysym ms} {
    set a [action $keysym]
    if {$a eq "" || $a ni [dict get $state held]} { return $state }
    dict set state pending $a $ms
    return $state
}

# The actions held at ms, sorted.
proc ::racetrack::keys::held {state ms} {
    variable REPEAT_MS
    set out {}
    foreach a [dict get $state held] {
        if {[dict exists $state pending $a] && $ms - [dict get $state pending $a] >= $REPEAT_MS} { continue }
        if {[dict exists $state until $a] && $ms >= [dict get $state until $a]} { continue }
        lappend out $a
    }
    lsort $out
}

# The car's input at ms: {throttle brake steer boost}, steer 1 left, −1 right.
proc ::racetrack::keys::input {state ms} {
    set h [held $state $ms]
    set steer [expr {("left" in $h) - ("right" in $h)}]
    dict create throttle [expr {"throttle" in $h}] brake [expr {"brake" in $h}] steer $steer boost [expr {"boost" in $h}]
}

# Nothing held (the window lost the keyboard).
proc ::racetrack::keys::blur {state} { new }

package provide racetrack::keys 0.2.0
