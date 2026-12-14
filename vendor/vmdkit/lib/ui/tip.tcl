# vmdkit::tip — tooltips: a short text shown under a widget when the
# pointer rests on it (600 ms), hidden when it leaves or clicks. Its
# colours are the theme's (tip, tipink: the plugin's look's, -prefix), its
# font the plugin's small one. A widget's tip goes with it when it is destroyed: a window
# made again gets new tips. From the first VMDFlow's tooltip.tcl (itself
# DihedralView's, copied in 25 plugins). docs/modules/tip.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::ui 1.9

namespace eval ::vmdkit::tip {
    # widget -> {text prefix}
    variable tips {}
    variable after ""
    variable delay 600
    variable shown ""
    namespace export {[a-z]*}
    namespace ensemble create
}

# A tip for a widget (one; given again, it replaces the one before).
# -prefix: the plugin whose small font it takes.
proc ::vmdkit::tip::add {w text args} {
    set call "vmdkit tip add"
    variable tips
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts TIP $call {-prefix ""} $args]
    if {![winfo exists $w]} { ::vmdkit::fail {TIP USAGE} $call "there is no window $w" }
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    dict set tips $w [list $text [dict get $o -prefix]]
    if {[string first ::vmdkit::tip:: [bind $w <Enter>]] < 0} {
        bind $w <Enter> +[list ::vmdkit::tip::_arm $w]
        bind $w <Leave> +::vmdkit::tip::hide
        bind $w <ButtonPress> +::vmdkit::tip::hide
        bind $w <Destroy> +[list ::vmdkit::tip::_forget $w %W]
    }
    return $w
}
# The tip of a widget ("" when it has none).
proc ::vmdkit::tip::text_of {w} {
    variable tips
    if {![dict exists $tips $w]} { return "" }
    lindex [dict get $tips $w] 0
}
# Take a widget's tip away.
proc ::vmdkit::tip::remove {w} {
    variable tips
    dict unset tips $w
    hide
    return
}
proc ::vmdkit::tip::_forget {w W} {
    variable tips
    if {$W eq $w} { dict unset tips $w }
}
proc ::vmdkit::tip::_arm {w} {
    variable after; variable delay
    after cancel $after
    set after [after $delay [list ::vmdkit::tip::show $w]]
}

# Show a widget's tip now (as the pointer resting on it would); returns
# the tip's window, "" when the widget has no tip.
proc ::vmdkit::tip::show {w} {
    variable tips; variable shown
    if {![winfo exists $w] || ![dict exists $tips $w]} { return "" }
    lassign [dict get $tips $w] text prefix
    set t .vmdkit_tip
    catch {destroy $t}
    set bg #333a45; set fg #ffffff
    if {[namespace exists ::vmdkit::theme]} {
        # (the colours of the plugin's look: its dark look's when dark,
        # since 0.8.0; with no plugin, or one whose look is not made, the
        # flat look's)
        if {$prefix eq "" || [catch {::vmdkit::theme::colors $prefix} tk]} { set tk [::vmdkit::theme::tokens] }
        set bg [dict get $tk tip]; set fg [dict get $tk tipink]
    }
    set f TkTooltipFont
    if {$prefix ne "" && "${prefix}UISmall" in [font names]} { set f ${prefix}UISmall }
    if {$f ni [font names]} { set f TkDefaultFont }
    toplevel $t -background $bg
    wm overrideredirect $t 1
    catch {wm attributes $t -topmost 1}
    ::label $t.l -text $text -background $bg -foreground $fg -justify left -font $f -padx 8 -pady 5 -wraplength 360
    pack $t.l
    set x [expr {[winfo rootx $w] + 8}]
    set y [expr {[winfo rooty $w] + [winfo height $w] + 4}]
    wm geometry $t +$x+$y
    set shown $w
    return $t
}
# Hide the tip shown, and one about to show.
proc ::vmdkit::tip::hide {} {
    variable after; variable shown
    after cancel $after
    catch {destroy .vmdkit_tip}
    set shown ""
    return
}
# The widget whose tip is shown ("" when none is).
proc ::vmdkit::tip::shown {} {
    variable shown
    if {$shown ne "" && ![winfo exists .vmdkit_tip]} { set shown "" }
    return $shown
}

package provide vmdkit::tip 1.9.0
