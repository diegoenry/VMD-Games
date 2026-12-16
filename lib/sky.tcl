# racetrack::sky — the sky and the haze a race is driven under, and the user's
# own display put back exactly after it. (As FoldPark's lib/scenery.tcl Keep
# and putback.)
#
# A blue gradient down to a pale horizon, and a haze of the horizon's colour, so
# that distance and speed can be seen. VMD has 33 named colours; two of them are
# borrowed for the sky and given back.

package require Tcl 8.6-

namespace eval ::racetrack::sky {
    variable TOP {0.13 0.30 0.62}
    variable HORIZON {0.80 0.90 0.97}
    variable IDS {31 32}
    variable CUE {depthcue on cuemode Linear cuestart 18 cueend 75}
    # what was there before: {rgb colours gradient mode cue axes}, "" when the
    # sky is the user's
    variable Kept ""
}

proc ::racetrack::sky::is_on {} { variable Kept; expr {$Kept ne ""} }

# The race's sky; what it changes kept first.
proc ::racetrack::sky::on {} {
    variable Kept
    variable IDS
    variable TOP
    variable HORIZON
    variable CUE
    if {$Kept ne ""} return
    set k [dict create rgb [lmap id $IDS { list $id [colorinfo rgb $id] }] colours {} cue {} mode ""]
    foreach item {Background BackgroundTop BackgroundBot} { dict lappend k colours $item [colorinfo category Display $item] }
    dict set k gradient [display get backgroundgradient]
    # (a VMD with background pictures has a mode beside the gradient)
    if {![catch {display get backgroundmode} mode]} { dict set k mode $mode }
    foreach c {depthcue cuemode cuestart cueend cuedensity} { dict lappend k cue $c [display get $c] }
    dict set k axes [axes location]
    set Kept $k
    lassign $IDS top horizon
    color change rgb $top {*}$TOP
    color change rgb $horizon {*}$HORIZON
    color Display Background $horizon
    color Display BackgroundTop $top
    color Display BackgroundBot $horizon
    display backgroundgradient on
    if {[dict get $k mode] ne ""} { display backgroundmode gradient }
    Cue $CUE
    axes location Off
    return ""
}

# The haze set. (VMD refuses, without a word, a start not before the end it has:
# so the start goes out of the way first, and is set last.)
proc ::racetrack::sky::Cue {cue} {
    display cuestart 0
    foreach {c v} $cue { if {$c ne "cuestart"} { display $c $v } }
    display cuestart [dict get $cue cuestart]
}

# The user's display back as it was.
proc ::racetrack::sky::put_back {} {
    variable Kept
    if {$Kept eq ""} return
    set k $Kept
    set Kept ""
    foreach pair [dict get $k rgb] { color change rgb [lindex $pair 0] {*}[lindex $pair 1] }
    foreach {item name} [dict get $k colours] { color Display $item $name }
    display backgroundgradient [dict get $k gradient]
    if {[dict get $k mode] ne ""} { display backgroundmode [dict get $k mode] }
    Cue [dict get $k cue]
    axes location [dict get $k axes]
    return ""
}

package provide racetrack::sky 0.2.0
