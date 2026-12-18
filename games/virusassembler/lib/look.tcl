# virusassembler::look — the display while a game is played, and the user's own put
# back exactly after it: six of VMD's colours, a dark blue sky, the projection and
# the clipping planes, the haze off, the axes away.

package require Tcl 8.6-

namespace eval ::virusassembler::look {
    # the colours lent: rings of five and six, the same lighter for the piece, the sky
    variable COLOURS {
        17 {0.95 0.55 0.15} 18 {0.30 0.52 0.78} 19 {1.00 0.72 0.42} 20 {0.60 0.76 0.94}
        31 {0.05 0.07 0.14} 32 {0.17 0.22 0.34}
    }
    variable TOP 31
    variable BOTTOM 32
    variable NEAR 0.035        ;# the HUD is just behind it (virusassembler::hud)
    variable FAR 20.0
    variable Kept ""
}

proc ::virusassembler::look::is_lent {} { variable Kept; expr {$Kept ne ""} }

proc ::virusassembler::look::lend {} {
    variable COLOURS
    variable TOP
    variable BOTTOM
    variable NEAR
    variable FAR
    variable Kept
    if {$Kept ne ""} { return }
    set k [dict create rgb {} colours {} mode ""]
    foreach {id -} $COLOURS { dict lappend k rgb $id [colorinfo rgb $id] }
    foreach item {Background BackgroundTop BackgroundBot} { dict lappend k colours $item [colorinfo category Display $item] }
    foreach what {projection nearclip farclip depthcue backgroundgradient} { dict set k $what [display get $what] }
    # (a VMD with background pictures has a mode beside the gradient)
    if {![catch {display get backgroundmode} mode]} { dict set k mode $mode }
    dict set k axes [axes location]
    set Kept $k
    foreach {id rgb} $COLOURS { color change rgb $id {*}$rgb }
    color Display Background $BOTTOM
    color Display BackgroundTop $TOP
    color Display BackgroundBot $BOTTOM
    display backgroundgradient on
    if {[dict get $k mode] ne ""} { display backgroundmode gradient }
    display depthcue off
    display projection Perspective
    Clip $NEAR $FAR
    axes location Off
    return ""
}

proc ::virusassembler::look::give_back {} {
    variable Kept
    if {$Kept eq ""} { return }
    set k $Kept
    set Kept ""
    foreach {id rgb} [dict get $k rgb] { color change rgb $id {*}$rgb }
    foreach {item name} [dict get $k colours] { color Display $item $name }
    display backgroundgradient [dict get $k backgroundgradient]
    if {[dict get $k mode] ne ""} { display backgroundmode [dict get $k mode] }
    display depthcue [dict get $k depthcue]
    display projection [dict get $k projection]
    Clip [dict get $k nearclip] [dict get $k farclip]
    axes location [dict get $k axes]
    return ""
}

# (a near plane behind the far one there is would be refused: the near one out of
# the way first)
proc ::virusassembler::look::Clip {near far} {
    display nearclip set 0.01
    display farclip set $far
    display nearclip set $near
}

package provide virusassembler::look 0.1.0
