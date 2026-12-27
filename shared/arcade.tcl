# vmdgames::arcade — what the arcade games have in common: VMD's display taken and given
# back, records, sound, sparks, the screen's drawing, the clock, the keyboard, a game
# controller, the replay; and, for a game in a window of its own, the window, its canvas and
# its clock.
#
# Each part is one body of code (shared/arcade/<part>.tcl) that is placed in a namespace of
# the game's: the code is there once, and the state is the game's own.
#
#   vmdgames::arcade::use stage ::kinesinrun::stage {TITLE "Kinesin Run" PALETTE {…} …}
#
# The settings are variables of that namespace. A body calls its own procedures by their
# short names, and the game's other parts as [namespace parent]::<part>::….

package require Tcl 8.6-
package require vmdkit
vmdkit need VMDGames 1.9

namespace eval ::vmdgames::arcade {
    variable HERE [file join [file dirname [file normalize [info script]]] arcade]
    # part → the settings it must be given
    variable NEEDS {
        bits     {TITLE}
        canvas   {ART LAYERS}
        clock    {TITLE}
        keyboard {KEYS HELD ONCE}
        loop     {TITLE}
        pad      {TITLE}
        records  {TITLE FOLDER FIELDS}
        screen   {TITLE}
        sound    {TITLE HERE}
        stage    {NIGHT PALETTE GLOW SURFACE}
        track    {WORTH}
        view     {}
        window   {TITLE W KEYS}
    }
    variable Bodies [dict create]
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
    if {![dict exists $Bodies $part]} {
        package require vmdkit::files
        dict set Bodies $part [vmdkit files read_text [file join $HERE $part.tcl]]
    }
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

package provide vmdgames::arcade 0.1.0
