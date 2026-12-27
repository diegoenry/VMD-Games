# arcade part keyboard — the keys of a game's panel, and of VMD's 3D window, whose first key
# gives the panel the keyboard: Enter and the space bar cannot be had there. The panel is w,
# made by show. The game adds Running (1: keys steer now) and Open (1: not closed).
#
# Settings: KEYS {keysym does …}, "panel" being back to the panel; HELD what goes on
# while its key is held, in a run; ONCE what a held key must not switch back.

::vmdgames::arcade::first {Down {} Up {} REPEAT 30}
# (Down: keysym → the ms it counts as down until; Up, let go: keysym → ms)

proc Below {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[Below $child] }
    return $out
}

# A key pressed. While a game is open its keys go no further (-code break), so that Enter
# or the space bar does not press the button in focus as well. Held, an arrow goes on in a
# run (the keyboard repeats it); all else acts once.
proc KeyDown {keysym} {
    variable KEYS
    variable Down
    variable Up
    variable REPEAT
    variable HELD
    if {![dict exists $KEYS $keysym] || ![Open]} return
    set does [dict get $KEYS $keysym]
    set keysym [Plain $keysym]
    set ms [clock milliseconds]
    # (macOS presses again and again; X11 lets go and presses at once)
    set repeat [expr {([dict exists $Down $keysym] && $ms < [dict get $Down $keysym]) || ([dict exists $Up $keysym] && $ms - [dict get $Up $keysym] < $REPEAT)}]
    dict set Down $keysym Inf
    dict unset Up $keysym
    if {!$repeat || ($does in $HELD && [Running])} { Act $does }
    return -code break
}

proc KeyUp {keysym} {
    variable Down
    variable Up
    set keysym [Plain $keysym]
    if {[dict exists $Down $keysym]} { dict unset Down $keysym; dict set Up $keysym [clock milliseconds] }
}

# A letter as it is held: let go with Shift down, j comes back as J.
proc Plain {keysym} { if {[string length $keysym] == 1} { string tolower $keysym } else { return $keysym } }

proc Act {does} {
    if {$does eq "panel"} {
        if {[Running]} { @GAME@::drive::press pause }
    } else { @GAME@::drive::press $does }
}

# A key of VMD's 3D window, which never says when it is let go: it acts once, and the
# panel has the keyboard from then on. What a key switches is not switched back by the
# same key still held.
proc from_display {keysym} {
    variable w
    variable KEYS
    variable Down
    variable ONCE
    if {![winfo exists $w]} { show }
    if {[dict exists $KEYS $keysym] && [Open]} {
        set does [dict get $KEYS $keysym]
        Act $does
        if {$does in $ONCE} { dict set Down [Plain $keysym] [expr {[clock milliseconds] + 600}] }
        if {$does eq "panel"} { raise $w }
    }
    focus -force $w
    return ""
}

# The keyboard gone to another window: no key is held.
proc Left {widget detail} {
    variable w
    variable Down
    if {$widget eq $w && $detail ne "NotifyInferior"} { set Down [dict create] }
}
