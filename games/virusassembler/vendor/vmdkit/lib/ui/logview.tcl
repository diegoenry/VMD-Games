# vmdkit::logview — a log in a window: lines added with a level (info,
# note, warning, error, done) and the time, coloured from the plugin's
# look, the oldest dropped past a bound (-lines). Lines added are shown
# together when the window is idle: a run that says thousands of things
# draws the window once, not for each. The view stays at the end unless the
# user scrolled up to read; its text can be chosen and copied, not changed.
# (vmdkit log is the base package's command: messages to VMD's console.)
# From the first VMDFlow's Log view (gui_center.tcl). docs/modules/logview.md
# describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::ui 1.9
package require vmdkit::theme 1.9

namespace eval ::vmdkit::logview {
    # per log w: text, prefix, max (lines kept), time (1: a time before
    # each line), queue ({time level line} not shown yet), kept ({time
    # level line} shown), flush (after id), recolour (after id), follow (1:
    # the view kept at the end)
    variable S
    array set S {}
    variable levels {info note warning error done}
    namespace export {[a-z]*}
    namespace ensemble create
}

# A log w (a new frame). -lines: the lines kept at most (the oldest go);
# -height: lines high; -time 1: the time before each line; -prefix: the
# plugin whose look gives the colours. Returns w.
proc ::vmdkit::logview::make {w args} {
    set call "vmdkit logview make"
    variable S
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts LOGVIEW $call {-prefix "" -lines 5000 -height 8 -time 1} $args]
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    foreach k {-lines -height} {
        if {[catch {::vmdkit::num::whole [dict get $o $k] -min 1} v]} {
            ::vmdkit::fail {LOGVIEW USAGE} $call "$k is a whole number of 1 or more, not \"[dict get $o $k]\""
        }
        dict set o $k $v
    }
    if {![string is boolean -strict [dict get $o -time]]} { ::vmdkit::fail {LOGVIEW USAGE} $call "-time is 1 or 0" }
    if {[winfo exists $w]} { ::vmdkit::fail {LOGVIEW USAGE} $call "$w is there already: a log is a new window" }
    ttk::frame $w
    # (a fixed-width text: style_tree keeps TkFixedFont)
    set t [::text $w.t -wrap word -height [dict get $o -height] -width 60 -relief flat -borderwidth 0 -highlightthickness 0 \
        -font TkFixedFont -padx 8 -pady 6 -undo 0 -state disabled]
    ttk::scrollbar $w.v -orient vertical -command [list $t yview]
    $t configure -yscrollcommand [list $w.v set]
    pack $w.v -side right -fill y
    pack $t -side left -fill both -expand 1
    foreach tag {time info note warning error done} { $t tag configure $tag }
    array set S [list $w,text $t $w,prefix [dict get $o -prefix] $w,max [dict get $o -lines] \
        $w,time [string is true [dict get $o -time]] $w,queue {} $w,kept {} $w,flush "" $w,recolour "" $w,follow 1]
    # (read-only, but chosen and copied: a click gives it the focus, which
    # a disabled text does not take by itself)
    bind $t <ButtonPress-1> +[list focus $t]
    bind $t <<ThemeChanged>> [list ::vmdkit::logview::_later $w]
    # (shown, or resized: the end in view while it follows it)
    bind $t <Configure> [list ::vmdkit::logview::_follow $w]
    bind $w <Destroy> [list ::vmdkit::logview::_gone $w %W]
    _colour $w
    return $w
}
proc ::vmdkit::logview::_of {call w} {
    variable S
    if {![info exists S($w,text)]} { ::vmdkit::fail {LOGVIEW USAGE} $call "$w is not a log (vmdkit logview make)" }
}
proc ::vmdkit::logview::_gone {w W} {
    variable S
    if {$W ne $w} return
    foreach k {flush recolour} { if {[info exists S($w,$k)]} { after cancel $S($w,$k) } }
    array unset S $w,*
}
proc ::vmdkit::logview::_later {w} {
    variable S
    if {![info exists S($w,text)]} return
    after cancel $S($w,recolour)
    set S($w,recolour) [after idle [list ::vmdkit::logview::_colour $w]]
}
# The text's colours and the levels', from the plugin's look.
proc ::vmdkit::logview::_colour {w} {
    variable S
    if {![info exists S($w,text)]} return
    set S($w,recolour) ""
    set t $S($w,text)
    set c [::vmdkit::ui::_colours $S($w,prefix)]
    foreach {opt k} {-background field -foreground ink -insertbackground ink} {
        if {[dict exists $c $k] && [$t cget $opt] ne [dict get $c $k]} { $t configure $opt [dict get $c $k] }
    }
    foreach {tag k} {time muted note note warning warning error error done done} {
        if {[dict exists $c $k] && [$t tag cget $tag -foreground] ne [dict get $c $k]} {
            $t tag configure $tag -foreground [dict get $c $k]
        }
    }
}

# Add a line (or several, one a line of the text) at a level: info, note,
# warning, error or done. It is shown when the window is next idle
# (refresh: now).
proc ::vmdkit::logview::add {w line args} {
    set call "vmdkit logview add"
    variable S; variable levels
    _of $call $w
    set o [::vmdkit::opts LOGVIEW $call {-level info} $args]
    set level [dict get $o -level]
    if {$level ni $levels} { ::vmdkit::fail {LOGVIEW USAGE} $call "-level is [::join $levels {, }], not \"$level\"" }
    set time ""
    if {$S($w,time)} { set time [clock format [clock seconds] -format %H:%M:%S] }
    foreach l [split $line \n] { lappend S($w,queue) [list $time $level $l] }
    # (more waiting than are kept: only the last can be shown)
    if {[llength $S($w,queue)] > $S($w,max)} { set S($w,queue) [lrange $S($w,queue) end-[expr {$S($w,max) - 1}] end] }
    if {$S($w,flush) eq ""} { set S($w,flush) [after idle [list ::vmdkit::logview::_flush $w]] }
    return
}
# Show the lines waiting, now (not named flush: Tcl's, T-NS2). Returns
# how many lines are kept.
proc ::vmdkit::logview::refresh {w} {
    variable S
    _of "vmdkit logview refresh" $w
    _flush $w
    llength $S($w,kept)
}
proc ::vmdkit::logview::_flush {w} {
    variable S
    if {![info exists S($w,text)]} return
    after cancel $S($w,flush)
    set S($w,flush) ""
    set q $S($w,queue)
    if {![llength $q]} return
    set S($w,queue) {}
    set t $S($w,text)
    # (at the end: kept there; scrolled up by the user: left where it is.
    # Not on the screen yet, it has no view to read: as it was, the end at
    # first, T-TK4)
    if {[winfo ismapped $t]} { set S($w,follow) [expr {[lindex [$t yview] 1] >= 1.0}] }
    set parts {}
    foreach e $q {
        lassign $e time level line
        if {$time ne ""} { lappend parts "$time " time }
        lappend parts "$line\n" $level
    }
    $t configure -state normal
    $t insert end {*}$parts
    set kept [concat $S($w,kept) $q]
    set over [expr {[llength $kept] - $S($w,max)}]
    if {$over > 0} {
        $t delete 1.0 [expr {$over + 1}].0
        set kept [lrange $kept $over end]
    }
    $t configure -state disabled
    set S($w,kept) $kept
    if {$S($w,follow)} { $t see end }
}
proc ::vmdkit::logview::_follow {w} {
    variable S
    if {[info exists S($w,follow)] && $S($w,follow)} { $S($w,text) see end }
}
# Take every line away, those waiting too.
proc ::vmdkit::logview::clear {w} {
    variable S
    _of "vmdkit logview clear" $w
    after cancel $S($w,flush)
    set S($w,flush) ""
    set S($w,queue) {}
    set S($w,kept) {}
    $S($w,text) configure -state normal
    $S($w,text) delete 1.0 end
    $S($w,text) configure -state disabled
    return
}
# The log's text as shown (the lines waiting shown first), a line each
# (not named text: Tk's, T-NS2).
proc ::vmdkit::logview::contents {w} {
    variable S
    _of "vmdkit logview contents" $w
    _flush $w
    set out [$S($w,text) get 1.0 {end - 1 chars}]
    if {[string index $out end] eq "\n"} { set out [string range $out 0 end-1] }
    return $out
}
# The lines kept (the lines waiting shown first), each {time level line};
# with -level, those of one level.
proc ::vmdkit::logview::lines {w args} {
    set call "vmdkit logview lines"
    variable S; variable levels
    _of $call $w
    set o [::vmdkit::opts LOGVIEW $call {-level ""} $args]
    set level [dict get $o -level]
    if {$level ne "" && $level ni $levels} { ::vmdkit::fail {LOGVIEW USAGE} $call "-level is [::join $levels {, }], not \"$level\"" }
    _flush $w
    if {$level eq ""} { return $S($w,kept) }
    lmap e $S($w,kept) { if {[lindex $e 1] ne $level} continue; set e }
}

package provide vmdkit::logview 1.9.0
