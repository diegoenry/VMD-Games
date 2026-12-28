# arcade part command — a game's command (kinesinrun play, kinesinrun stop…): each subcommand
# is a procedure cmd_<subcommand> of the game's namespace, where the part is placed. Here are
# those that are alike in every game (version, stop, press, release, pause, sound, calm,
# gamepad, records, gui), and
# what the game's own say when they are asked wrongly. It wants the game's drive (status stop
# sound calm, gamepad where there is one), its records, its gui (show) and its version.
#
# Settings: NAME, the command; SUBCOMMANDS; ACTIONS, what press takes; WORDS {a b c}: press
# takes "a", one it does not know is no "b", and "<name> c" opens a game; KINDS, how many
# kinds of run have a record (circuits, levels); MENU {label ?name?}, its place in VMD's
# Extensions menu.

# (subcommands go to cmd_<name>: some are named like Tcl's commands, T-NS2)
apply [list {} {
    variable NAME
    variable SUBCOMMANDS
    set map {}
    foreach c $SUBCOMMANDS { lappend map $c [namespace current]::cmd_$c }
    namespace ensemble create -command ::$NAME -map $map
} [namespace current]]

# --- asked wrongly: the error is the command's that calls ----------------------------------------

proc Fail {kind text} { variable NAME; return -level 2 -code error -errorcode [list [string toupper $NAME] $kind] "$NAME $text" }
proc Usage {call} { variable NAME; return -level 2 -code error -errorcode [list [string toupper $NAME] USAGE] "wrong # args: should be \"$NAME $call\"" }

# A game is open, or the call fails.
proc Open {call} {
    variable NAME
    variable WORDS
    if {[dict get [drive::status] state] eq "closed"} { Fail STATE "$call: no game is open ($NAME [lindex $WORDS 2])" }
}

# The one word of press and the like: what a key does.
proc Named {call words} {
    variable ACTIONS
    variable WORDS
    if {[llength $words] != 1} { Usage "$call [lindex $WORDS 0]" }
    set name [lindex $words 0]
    if {$name ni $ACTIONS} { Fail VALUE "$call: no [lindex $WORDS 1] \"$name\": [join $ACTIONS {, }]" }
    Open $call
    return $name
}

# The number play is given, counted from 0: 1 to most (9 at most); without one, the last.
proc Chosen {word most last words} {
    if {[llength $words] > 1} { Usage "play ?$word?" }
    set n [expr {$last + 1}]
    if {[llength $words]} { set n [lindex $words 0] }
    if {![regexp "^\[1-$most\]\$" $n]} { Fail VALUE "play: there is no $word $n: 1 to $most" }
    expr {$n - 1}
}

# A choice of the drive's set on or off, or asked for: what the drive says of it.
proc Switch {name words} {
    if {[llength $words] > 1} { Usage "$name ?on|off?" }
    set on ""
    if {[llength $words]} {
        if {![string is boolean -strict [lindex $words 0]]} { Fail VALUE "$name: on or off, not \"[lindex $words 0]\"" }
        set on [expr {!![lindex $words 0]}]
    }
    drive::$name $on
}

# --- the subcommands every game has ---------------------------------------------------------------

# The game's version.
proc cmd_version {args} { if {[llength $args]} { Usage version }; variable version; return $version }

# The game closed.
proc cmd_stop {args} { if {[llength $args]} { Usage stop }; drive::stop; return "" }

# A key or button down, by what it does; and up again. A game stopped where it is, or gone on
# with.
proc cmd_press {args} { drive::press [Named press $args]; return "" }
proc cmd_release {args} { drive::release [Named release $args]; return "" }
proc cmd_pause {args} { if {[llength $args]} { Usage pause }; Open pause; drive::press pause; return "" }

# Sound and music, on or off; kept for the next time.
proc cmd_sound {args} { lindex {off on} [Switch sound $args] }
# Without shaking and flashing; kept for the next time.
proc cmd_calm {args} { lindex {off on} [Switch calm $args] }
# A game controller, on or off: off, starting, waiting, connected or failed.
proc cmd_gamepad {args} { Switch gamepad $args }

# The best run of each kind, kind → record; clear forgets them.
proc cmd_records {args} {
    variable KINDS
    if {[llength $args] > 1} { Usage "records ?clear?" }
    if {[llength $args]} {
        if {[lindex $args 0] ne "clear"} { Fail VALUE "records: clear, not \"[lindex $args 0]\"" }
        records::clear
        return ""
    }
    set out {}
    for {set n 0} {$n < $KINDS} {incr n} {
        set r [records::best $n]
        if {$r ne ""} { dict set out [expr {$n + 1}] $r }
    }
    return $out
}

# The game's window: its panel, or the window it is played in.
proc cmd_gui {args} {
    variable NAME
    if {[llength $args]} { Usage gui }
    if {[catch { package require Tk } err]} { Fail STATE "gui: it needs a window ($err)" }
    package require ${NAME}::gui 0.1
    gui::show
}

# A key pressed in VMD's 3D window during a game played there: the panel's, which is opened
# when it is not there and has the keyboard from then on.
proc from_display {keysym} {
    variable NAME
    package require ${NAME}::gui 0.1
    gui::from_display $keysym
}

# VMD's Extensions menu, Visualization, when VMD has a window. (Called after the package is
# provided: VMD requires it again.)
proc Menu {} {
    variable NAME
    variable MENU
    if {[info commands ::vmd_install_extension] eq "" || [info commands ::tk] eq ""} return
    catch { ::vmd_install_extension $NAME [namespace current]::cmd_gui "Visualization/[lindex $MENU 0]" {*}[lrange $MENU 1 end] }
    return
}
