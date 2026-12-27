# arcade part window — a game's window and its keyboard. It wants the game's drive (on off
# start stop state press keyed lost_focus) and canvas; the game adds Heard what args, told what
# the drive says while the window is open.
#
# Closed, the window is hidden and not destroyed: VMD's Extensions menu keeps its name and
# from then on only shows it and hides it (menu … on, off; its close button does the
# latter). So the game begins when the window is shown, and ends when it is hidden.
#
# Settings: TITLE; W the window's name, no other game's; KEYS {keysym does …}, where smaller
# and larger change the window's size.

package require Tk
namespace export show

::vmdgames::arcade::first {Token "" Up {}}
# (Up: key -> the after that lets it go. Held: key -> what it does, while it is down)
variable Held
array set Held {}

proc show {} {
    variable W
    if {![winfo exists $W]} { Make }
    Wake
    wm deiconify $W
    raise $W
    focus $W
    return $W
}

proc Make {} {
    variable W
    variable TITLE
    set me [namespace current]
    toplevel $W -background black
    wm withdraw $W
    wm title $W $TITLE
    wm resizable $W 0 0
    canvas $W.c -highlightthickness 0 -borderwidth 0 -background black
    pack $W.c
    wm protocol $W WM_DELETE_WINDOW [list wm withdraw $W]
    bind $W <Destroy> [list ${me}::Event Asleep %W]
    bind $W <Map> [list ${me}::Event Shown %W]
    bind $W <Unmap> [list ${me}::Event Shown %W]
    bind $W <FocusOut> [list ${me}::Event Left %W %d]
    bind $W <KeyPress> [list ${me}::Key %K 1]
    bind $W <KeyRelease> [list ${me}::Key %K 0]
    # (Command-W is the window's, not the game's)
    foreach with {Command Control} { bind $W <$with-KeyPress> {# not the game's} }
    bind $W.c <Button-1> [list focus $W]
}
# (a window's bindings hear of what is in it too)
proc Event {does widget {detail ""}} { variable W; if {$widget eq $W && $detail ne "NotifyInferior"} $does }

# The pictures and the game there; and gone.
proc Wake {} {
    variable W
    variable Token
    if {$Token eq ""} {
        @GAME@::canvas::onto $W.c [@GAME@::canvas::fitting [winfo screenwidth $W] [winfo screenheight $W]]
        set Token [@GAME@::drive::on [namespace current]::Told]
    }
    if {[@GAME@::drive::state] eq "closed"} { @GAME@::drive::start }
}
proc Asleep {} {
    variable W
    variable Token
    if {$Token eq ""} return
    @GAME@::drive::off $Token
    set Token ""
    NoKeys
    @GAME@::drive::stop
    @GAME@::canvas::forget
    if {[winfo exists $W] && [wm state $W] ne "withdrawn"} { wm withdraw $W }
}
proc Told {what args} {
    variable W
    variable Token
    if {$Token eq "" || ![winfo exists $W.c]} return
    if {$what eq "state" && [lindex $args 0] eq "closed"} { Asleep; return }
    Heard $what {*}$args
}

# The window shown, hidden or put in the Dock, by whomever: as it is now, not as the event
# says (it may come late).
proc Shown {} {
    variable W
    switch [wm state $W] {
        normal { Wake }
        withdrawn { Asleep }
        iconic { NoKeys; if {[@GAME@::drive::state] eq "play"} { @GAME@::drive::press pause } }
    }
}

# The field one size smaller or larger, if the screen has room.
proc Step {by} {
    variable W
    set all [@GAME@::canvas::sizes]
    set most [@GAME@::canvas::fitting [winfo screenwidth $W] [winfo screenheight $W]]
    set i [expr {[lsearch $all [@GAME@::canvas::size]] + $by}]
    if {$i < 0 || $i >= [llength $all] || [lindex $all $i] > $most} return
    @GAME@::canvas::onto $W.c [lindex $all $i]
}

# No key is held any more. (What is let go in another window is not told here.)
proc NoKeys {} {
    variable Up
    variable Held
    dict for {k a} $Up { after cancel $a }
    set Up {}
    array unset Held
}
proc Left {} { NoKeys; @GAME@::drive::lost_focus }

# A key down or up. A letter is one key, with Shift or without. (X11 says a held key goes up
# and down again at once: up counts only when no down follows.)
proc Key {keysym down} {
    variable KEYS
    variable Up
    variable Held
    if {![dict exists $KEYS $keysym]} return
    set name [dict get $KEYS $keysym]
    if {$name in {smaller larger}} { if {$down} { Step [lindex {-1 1} [expr {$name eq "larger"}]] }; return }
    set key [string tolower $keysym]
    if {!$down} {
        if {[info exists Held($key)] && ![dict exists $Up $key]} { dict set Up $key [after 12 [list [namespace current]::LetGo $key]] }
        return
    }
    if {[dict exists $Up $key]} { after cancel [dict get $Up $key]; dict unset Up $key; return }
    if {[info exists Held($key)]} return
    set Held($key) $name
    @GAME@::drive::keyed $name 1
}
proc LetGo {key} {
    variable Up
    variable Held
    dict unset Up $key
    set name $Held($key)
    unset Held($key)
    # (another key for the same may be down still)
    foreach {k n} [array get Held] { if {$n eq $name} return }
    @GAME@::drive::keyed $name 0
}
