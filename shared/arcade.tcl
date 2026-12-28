# vmdgames::arcade — what the arcade games have in common: VMD's display taken and given
# back, records, sound, sparks, the screen's drawing, the clock, the keyboard, a game
# controller, the replay, a panel of buttons, the game's command; and, for a game in a window
# of its own, the window, its canvas and its clock. It needs Tcl, and Tk for what has a window: nothing else.
#
# Each part is one body of code (shared/arcade/<part>.tcl) that is placed in a namespace of
# the game's: the code is there once, and the state is the game's own.
#
#   vmdgames::arcade::use stage ::kinesinrun::stage {TITLE "Kinesin Run" PALETTE {…} …}
#
# The settings are variables of that namespace. A body calls its own procedures by their
# short names, and the game's other parts as [namespace parent]::<part>::….

package require Tcl 8.6-

namespace eval ::vmdgames::arcade {
    variable HERE [file join [file dirname [file normalize [info script]]] arcade]
    # part → the settings it must be given
    variable NEEDS {
        bits     {TITLE}
        canvas   {ART LAYERS}
        clock    {TITLE BACK OFF}
        command  {NAME SUBCOMMANDS ACTIONS WORDS KINDS MENU}
        fx       {FX}
        keyboard {KEYS HELD ONCE}
        loop     {TITLE}
        pad      {TITLE}
        panel    {}
        records  {TITLE FOLDER FIELDS}
        screen   {TITLE}
        sound    {TITLE HERE}
        stage    {NIGHT PALETTE GLOW SURFACE}
        track    {WORTH}
        view     {}
        window   {TITLE W KEYS}
    }
    variable Bodies [dict create]
    # where say's lines go: a command prefix, "" for VMD's console
    variable Sink ""
}

proc ::vmdgames::arcade::parts {} { variable NEEDS; lsort [dict keys $NEEDS] }

proc ::vmdgames::arcade::use {part ns settings} {
    variable NEEDS
    variable Bodies
    variable HERE
    if {![dict exists $NEEDS $part]} { error "vmdgames::arcade: no part \"$part\": [join [parts] {, }]" }
    set needs [dict get $NEEDS $part]
    foreach name $needs { if {![dict exists $settings $name]} { error "vmdgames::arcade: $part needs $name" } }
    foreach name [dict keys $settings] { if {$name ni $needs} { error "vmdgames::arcade: $part has no setting $name" } }
    if {![dict exists $Bodies $part]} { dict set Bodies $part [read_text [file join $HERE $part.tcl]] }
    foreach {name value} $settings { namespace eval $ns [list variable $name $value] }
    # (@GAME@ in a body is the namespace its parts are in)
    namespace eval $ns [string map [list @GAME@ [namespace qualifiers $ns]] [dict get $Bodies $part]]
    return ""
}

# In a body: variables with their first values, kept when the part is placed again.
proc ::vmdgames::arcade::first {pairs} {
    set ns [uplevel 1 {namespace current}]
    foreach {name value} $pairs {
        namespace eval $ns [list variable $name]
        if {![info exists ${ns}::$name]} { set ${ns}::$name $value }
    }
}

# A game in a window of its own, started by a script (vmd -e, or wish): its window in front.
# Without VMD wish's own empty window is hidden, and the program ends when the game is closed.
proc ::vmdgames::arcade::launch {name} {
    set alone [expr {[info commands ::vmdinfo] eq ""}]
    if {$alone && [info commands ::wm] ne ""} { wm withdraw . }
    focus -force [$name gui]
    # (closed, the program ends: once, and when Tk is done with hiding the window)
    if {$alone} { ::${name}::drive::on {apply {{what args} { if {$what eq "state" && [lindex $args 0] eq "closed"} { after 50 exit } }}} }
    return
}

# --- what the parts need of the computer ---------------------------------------------------------

# A line for the user: level is error, warning or info. In VMD it is written as VMD writes
# its own; elsewhere to stderr.
proc ::vmdgames::arcade::say {level text} {
    variable Sink
    # (a sink that fails: the line still goes out)
    if {$Sink ne "" && ![catch { {*}$Sink $level $text }]} return
    if {[llength [info commands ::vmdcon]] && ![catch { ::vmdcon [dict get {error -err warning -warn info -info} $level] $text }]} return
    catch { puts stderr "[dict get {error "ERROR) " warning "Warning) " info "Info) "} $level]$text" }
    return
}

# Where say's lines go from now on: a command prefix called with the level and the text, ""
# for the console. It returns the one before. (For tests.)
proc ::vmdgames::arcade::say_to {cmd} {
    variable Sink
    set was $Sink
    set Sink $cmd
    return $was
}

# The folder the games keep their records in, each in a folder of its own there: the one
# VMDKIT_HOME names, else ~/.vmdkit. (Its name is from the time the games kept them with
# VMDKit: the records stay where they are.) It is not made here.
proc ::vmdgames::arcade::home {} {
    if {[info exists ::env(VMDKIT_HOME)] && $::env(VMDKIT_HOME) ne ""} { return [file normalize $::env(VMDKIT_HOME)] }
    # (Tcl 9 has file home, and no ~)
    if {[catch { file home } home]} {
        if {[info exists ::env(HOME)] && $::env(HOME) ne ""} { set home [file normalize $::env(HOME)] } else { set home [file normalize ~] }
    }
    file join $home .vmdkit
}

# A file's text, UTF-8.
proc ::vmdgames::arcade::read_text {file} {
    set ch [open $file r]
    try {
        fconfigure $ch -encoding utf-8
        return [read $ch]
    } finally { close $ch }
}

# A text written to a file, UTF-8: to a new file beside it, which then takes its place, so
# that the file is whole or as it was.
proc ::vmdgames::arcade::write_text {file text} {
    set new [file join [file dirname $file] ".[file tail $file].new[pid]"]
    if {[catch {
        set ch [open $new w]
        fconfigure $ch -encoding utf-8 -translation lf
        puts -nonewline $ch $text
        close $ch
        file rename -force -- $new $file
    } err opts]} {
        catch { close $ch }
        catch { file delete -- $new }
        return -options $opts $err
    }
    return $file
}

package provide vmdgames::arcade 0.1.0
