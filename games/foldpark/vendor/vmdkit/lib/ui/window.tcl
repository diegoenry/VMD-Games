# vmdkit::window — a plugin's window made from a layout: a toolbar above,
# panes side by side with sashes between them (one of them the main part,
# which takes the room the window gains), a status line below (a text on
# the left, a readout on the right). The plugin fills the parts; the window
# keeps them where nothing is cut off: never smaller than its widgets need
# (and never larger than the screen), every sash clamped so that no pane
# disappears, the status line as tall as its font. The plugin gives the
# size and sash places it remembered and gets them back (geometry, sashes;
# -onchange when they change): the kit writes no preferences of its own.
# Closing the window calls the plugin's -onclose; a window destroyed takes
# its timers and listeners with it, and one made again starts from
# nothing. From the first VMDFlow's and DihedralView's windows (show,
# _fit_screen, needed_size, _clamp_sash, _on_destroy), made from a layout.
# docs/modules/window.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::ui 1.9
package require vmdkit::fonts 1.9
package require vmdkit::theme 1.9

namespace eval ::vmdkit::window {
    # per window top: prefix, layout, panes (names in order), main, shown
    # (part -> 1 or 0), minmain {w h}, onclose ondestroy onchange,
    # geometry and sashes (the last known), given (the geometry and sashes
    # it was made with, used at its first fit), fitted, listener (fonts),
    # change and refont (after ids)
    variable W
    array set W {}
    # a sash's room, and the panes' margins (padx 6 on each side)
    variable sash 6
    variable change_ms 300
    namespace export {[a-z]*}
    namespace ensemble create
}

# Make a plugin's window top (a new toplevel) from a layout: toolbar and
# status (each at most once), and the panes, left to right, one of them
# main. -geometry and -sashes: as remembered (WxH or WxH+X+Y; the sashes'
# places), applied at the first fit; -minmain: the least room for the main
# part; -minwidths: {pane width …}, the least width of a pane in place of
# the width its contents ask for (a table, a log, a long line asks for its
# whole width, and the pane would take the window); -onclose: called with
# top when the window is closed (by default it
# is destroyed); -ondestroy: called with top once when it is destroyed;
# -onchange: called with top when its size or a sash changed. Returns top.
proc ::vmdkit::window::make {top args} {
    set call "vmdkit window make"
    variable W
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts WINDOW $call {-title "" -prefix "" -layout {toolbar main status} -geometry "" -sashes {}
        -minmain {320 240} -minwidths {} -onclose "" -ondestroy "" -onchange ""} $args]
    if {![regexp {^(\.[a-z][A-Za-z0-9_]*)+$} $top]} {
        ::vmdkit::fail {WINDOW USAGE} $call "a window's name is a Tk path such as .myplugin, not \"$top\""
    }
    if {[winfo exists $top]} { ::vmdkit::fail {WINDOW USAGE} $call "$top is there already: a plugin's window is a new one" }
    set parent [join [lrange [split $top .] 0 end-1] .]
    if {$parent ne "" && ![winfo exists $parent]} { ::vmdkit::fail {WINDOW USAGE} $call "there is no window $parent to make $top in" }
    set prefix [dict get $o -prefix]
    if {$prefix ne ""} {
        ::vmdkit::ui::_prefix $call $prefix
        if {[catch {::vmdkit::theme::choice $prefix}]} {
            ::vmdkit::fail {WINDOW STATE} $call "the look of $prefix is not made: vmdkit theme init $prefix first"
        }
    }
    set layout [dict get $o -layout]
    if {![string is list $layout] || ![llength $layout]} { ::vmdkit::fail {WINDOW USAGE} $call "-layout is a list of parts: toolbar, status, and panes (one of them main)" }
    set panes {}
    foreach p $layout {
        if {![regexp {^[a-z][a-z0-9_]{0,31}$} $p]} {
            ::vmdkit::fail {WINDOW USAGE} $call "a part's name is a word of lower-case letters, digits and _, not \"$p\""
        }
        if {[llength [lsearch -all -exact $layout $p]] > 1} { ::vmdkit::fail {WINDOW USAGE} $call "-layout names $p twice" }
        if {$p ni {toolbar status}} { lappend panes $p }
    }
    if {"main" ni $panes} { ::vmdkit::fail {WINDOW USAGE} $call "-layout has no main part (the pane that takes the room the window gains)" }
    set g [dict get $o -geometry]
    if {$g ne "" && ![regexp {^[0-9]+x[0-9]+([+-]-?[0-9]+[+-]-?[0-9]+)?$} $g]} {
        ::vmdkit::fail {WINDOW USAGE} $call "-geometry is WxH or WxH+X+Y, as wm geometry gives it, not \"$g\""
    }
    set given_sashes [dict get $o -sashes]
    if {![string is list $given_sashes]} { ::vmdkit::fail {WINDOW USAGE} $call "-sashes is a list of places in pixels" }
    foreach x $given_sashes {
        if {![string is integer -strict $x] || $x < 0} { ::vmdkit::fail {WINDOW USAGE} $call "-sashes is a list of places in pixels, 0 or more, not \"$x\"" }
    }
    set mm [dict get $o -minmain]
    if {![string is list $mm] || [llength $mm] != 2 || ![string is integer -strict [lindex $mm 0]] || ![string is integer -strict [lindex $mm 1]] ||
            [lindex $mm 0] < 0 || [lindex $mm 1] < 0} {
        ::vmdkit::fail {WINDOW USAGE} $call "-minmain is a width and a height in pixels, not \"$mm\""
    }
    set mw [dict get $o -minwidths]
    if {![string is list $mw] || [llength $mw] % 2} { ::vmdkit::fail {WINDOW USAGE} $call "-minwidths is {pane width …}, not \"$mw\"" }
    set minwidths [dict create]
    foreach {p x} $mw {
        if {$p ni $panes} { ::vmdkit::fail {WINDOW USAGE} $call "-minwidths: $p is not a pane of the layout (its panes: [join $panes {, }])" }
        # (read as decimal: 010 is ten pixels, in Tcl 8.6 too)
        if {![regexp {^[0-9]{1,6}$} $x]} { ::vmdkit::fail {WINDOW USAGE} $call "-minwidths: the width of $p is in pixels, 0 or more, not \"$x\"" }
        dict set minwidths $p [scan $x %d]
    }
    foreach k {-onclose -ondestroy -onchange} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {WINDOW USAGE} $call "$k is a command prefix" }
    }

    toplevel $top
    if {[dict get $o -title] ne ""} { wm title $top [dict get $o -title] }
    wm protocol $top WM_DELETE_WINDOW [list ::vmdkit::window::_closing $top]
    # (the window's own events, on a tag of its own: a plugin's bind $top
    # <Destroy> or <Configure> leaves them, and its children's never reach
    # it; bound at the first window, nothing being done on load)
    if {[bind VmdkitWindow <Destroy>] eq ""} {
        bind VmdkitWindow <Configure> {::vmdkit::window::_configured %W}
        bind VmdkitWindow <Destroy> {::vmdkit::window::_gone %W}
    }
    bindtags $top [linsert [bindtags $top] 0 VmdkitWindow]
    set shown [dict create]
    foreach p $layout { dict set shown $p 1 }
    array set W [list $top,prefix $prefix $top,layout $layout $top,panes $panes $top,shown $shown \
        $top,minmain [lmap x $mm { expr {$x * 1} }] $top,minwidths $minwidths $top,onclose [dict get $o -onclose] $top,ondestroy [dict get $o -ondestroy] \
        $top,onchange [dict get $o -onchange] $top,geometry "" $top,sashes {} $top,given [list $g $given_sashes] \
        $top,fitted 0 $top,listener "" $top,change "" $top,refont "" $top,status "" $top,readout ""]
    if {"toolbar" in $layout} { ttk::frame $top.toolbar }
    if {"status" in $layout} {
        ttk::frame $top.status -padding {8 0}
        ttk::label $top.status.text -text "" -style Muted.TLabel
        ttk::label $top.status.readout -text "" -style Muted.TLabel
        pack $top.status.readout -side right -fill y
        pack $top.status.text -side left -fill y
        # (a long text never widens the window)
        pack propagate $top.status 0
        $top.status configure -height [_status_height $top]
    }
    ttk::panedwindow $top.panes -orient horizontal
    foreach p $panes { ttk::frame $top.panes.$p }
    bind $top.panes <ButtonRelease-1> [list after idle [list ::vmdkit::window::_released $top]]
    _arrange $top
    _repack $top
    if {$prefix ne ""} {
        set W($top,listener) [::vmdkit::fonts::listen [list ::vmdkit::window::_fonts $top]]
        ::vmdkit::theme::track $prefix $top
    }
    return $top
}
proc ::vmdkit::window::_of {call top} {
    variable W
    if {![info exists W($top,layout)]} { ::vmdkit::fail {WINDOW USAGE} $call "$top is not a plugin's window (vmdkit window make)" }
}
proc ::vmdkit::window::_part {call top p} {
    variable W
    _of $call $top
    if {$p ni $W($top,layout)} { ::vmdkit::fail {WINDOW USAGE} $call "the window has no part $p (its parts: [join $W($top,layout) {, }])" }
}
proc ::vmdkit::window::_path {top p} {
    switch -- $p {
        toolbar { return $top.toolbar }
        status { return $top.status }
        default { return $top.panes.$p }
    }
}

# A part's frame, for the plugin to fill (the status line's is the line
# itself: status and readout set its texts).
proc ::vmdkit::window::part {top p} {
    _part "vmdkit window part" $top $p
    _path $top $p
}
# The window's parts, in its layout's order.
proc ::vmdkit::window::parts {top} {
    variable W
    _of "vmdkit window parts" $top
    return $W($top,layout)
}
# Is a part shown? Given 1 or 0, show it or hide it (the main part is
# always shown); a pane shown again goes back beside the others at the
# width it asks for. Returns whether it is shown.
proc ::vmdkit::window::visible {top p {on ""}} {
    set call "vmdkit window visible"
    variable W
    _part $call $top $p
    if {$on ne ""} {
        if {![string is boolean -strict $on]} { ::vmdkit::fail {WINDOW USAGE} $call "a part is shown (1) or hidden (0), not \"$on\"" }
        set on [string is true $on]
        if {$p eq "main" && !$on} { ::vmdkit::fail {WINDOW USAGE} $call "the main part is always shown" }
        if {[dict get $W($top,shown) $p] != $on} {
            dict set W($top,shown) $p $on
            if {$p in {toolbar status}} {
                _repack $top
            } else {
                _arrange $top
                if {$W($top,fitted)} {
                    _minsize $top
                    update idletasks
                    _layout $top
                }
            }
        }
    }
    dict get $W($top,shown) $p
}
# The status line's text (on the left). Given one, show it. Returns it.
proc ::vmdkit::window::status {top args} {
    set call "vmdkit window status"
    _texts $call $top status text $args
}
# The status line's readout (on the right: what the pointer is over).
proc ::vmdkit::window::readout {top args} {
    set call "vmdkit window readout"
    _texts $call $top readout readout $args
}
proc ::vmdkit::window::_texts {call top key label argv} {
    variable W
    _of $call $top
    if {"status" ni $W($top,layout)} { ::vmdkit::fail {WINDOW USAGE} $call "the window has no status line (its layout: [join $W($top,layout) {, }])" }
    if {[llength $argv] > 1} { ::vmdkit::fail {WINDOW USAGE} $call "give a text, or none" }
    if {[llength $argv]} {
        set t [lindex $argv 0]
        # (a widget is touched only when its text differs: on macOS any
        # touch draws the window again)
        if {$W($top,$key) ne $t} {
            set W($top,$key) $t
            $top.status.$label configure -text [string map {\n " "} $t]
        }
    }
    return $W($top,$key)
}

# The size at which every part gets the size it asks for: {width height}
# (the main part at least -minmain). A panedwindow asks for the size its
# panes were last given, so the panes are asked one by one.
proc ::vmdkit::window::needed {top} {
    variable W; variable sash
    _of "vmdkit window needed" $top
    set panes [$top.panes panes]
    set last {}
    for {set i 0} {$i < 6} {incr i} {
        update idletasks
        set now {}
        foreach p [concat [list $top.toolbar] $panes] { if {[winfo exists $p]} { lappend now [winfo reqwidth $p] [winfo reqheight $p] } }
        if {$now eq $last} break
        set last $now
    }
    lassign $W($top,minmain) mw mh
    set pw 0; set ph $mh
    foreach p $panes {
        lassign [_req $top $p] rw rh
        incr pw $rw
        set ph [expr {max($ph, $rh)}]
    }
    set width [expr {$pw + ($sash + 2) * max(0, [llength $panes] - 1) + 12}]
    set height [expr {$ph + 4}]
    if {[dict exists $W($top,shown) toolbar] && [dict get $W($top,shown) toolbar]} {
        set width [expr {max($width, [winfo reqwidth $top.toolbar])}]
        incr height [winfo reqheight $top.toolbar]
    }
    if {[dict exists $W($top,shown) status] && [dict get $W($top,shown) status]} { incr height [$top.status cget -height] }
    list $width $height
}
# What a pane asks for: its width given by -minwidths, else its contents';
# the main part at least -minmain.
proc ::vmdkit::window::_req {top p} {
    variable W
    set rw [winfo reqwidth $p]; set rh [winfo reqheight $p]
    set name [lindex [split $p .] end]
    if {[dict exists $W($top,minwidths) $name]} { set rw [dict get $W($top,minwidths) $name] }
    if {$p eq "$top.panes.main"} {
        lassign $W($top,minmain) mw mh
        set rw [expr {max($rw, $mw)}]; set rh [expr {max($rh, $mh)}]
    }
    list $rw $rh
}
# A size that fits on the screen (room for its menu bar, a dock or a task
# bar, and the window's frame); never less than 400 × 300.
proc ::vmdkit::window::_screen {top w h} {
    set sw [winfo screenwidth $top]; set sh [winfo screenheight $top]
    list [expr {min($w, max(400, $sw - 40))}] [expr {min($h, max(300, $sh - 100))}]
}
proc ::vmdkit::window::_minsize {top} {
    lassign [_screen $top {*}[needed $top]] w h
    lassign [wm minsize $top] ow oh
    if {$ow != $w || $oh != $h} { wm minsize $top $w $h }
    list $w $h
}

# Size the window to what its parts need, once they are filled (and again
# after a change of text size): never smaller than they ask for, nor than
# -size (by default the size it has, or at the first fit the -geometry it
# was made with), nor larger than the screen. The sashes go where the
# panes beside the main part get the width they ask for (at the first fit:
# the -sashes it was made with), clamped. The plugin's look reaches what
# it filled the parts with. Returns {width height}.
proc ::vmdkit::window::fit {top args} {
    set call "vmdkit window fit"
    variable W
    _of $call $top
    set o [::vmdkit::opts WINDOW $call {-size ""} $args]
    set size [dict get $o -size]
    if {$size ne "" && ([llength $size] != 2 || ![string is integer -strict [lindex $size 0]] || ![string is integer -strict [lindex $size 1]])} {
        ::vmdkit::fail {WINDOW USAGE} $call "-size is a width and a height in pixels, not \"$size\""
    }
    if {$W($top,prefix) ne ""} { catch {::vmdkit::theme::style_tree $W($top,prefix) $top} }
    lassign [_minsize $top] nw nh
    lassign $W($top,given) g given_sashes
    set pos ""
    if {$size eq ""} {
        if {!$W($top,fitted) && $g ne ""} {
            regexp {^([0-9]+)x([0-9]+)(.*)$} $g -> gw gh pos
            set size [list $gw $gh]
        } elseif {$W($top,fitted)} {
            set size [list [winfo width $top] [winfo height $top]]
        } else {
            set size [list 0 0]
        }
    }
    lassign [_screen $top [expr {max([lindex $size 0], $nw)}] [expr {max([lindex $size 1], $nh)}]] ww wh
    set geo ${ww}x$wh
    if {$pos ne "" && [regexp {^\+(-?[0-9]+)\+(-?[0-9]+)$} $pos -> x y]} {
        # (a place remembered on a screen no longer there: back on this one)
        set x [expr {max(0, min($x, [winfo screenwidth $top] - 120))}]
        set y [expr {max(0, min($y, [winfo screenheight $top] - 120))}]
        append geo +$x+$y
    }
    wm geometry $top $geo
    update idletasks
    if {!$W($top,fitted) && [llength $given_sashes]} {
        _put_sashes $top $given_sashes
    } else {
        _layout $top
    }
    set W($top,fitted) 1
    _record $top
    list $ww $wh
}
# The sashes where the panes before the main part, and those after it, get
# the width they ask for; then clamped.
proc ::vmdkit::window::_layout {top} {
    variable sash
    set panes [$top.panes panes]
    set n [llength $panes]
    if {$n < 2} return
    set reqs [lmap p $panes { lindex [_req $top $p] 0 }]
    set m [lsearch -exact $panes $top.panes.main]
    set width [winfo width $top.panes]
    for {set i 0} {$i < $m} {incr i} {
        catch {$top.panes sashpos $i [expr {[::tcl::mathop::+ {*}[lrange $reqs 0 $i]] + $i * $sash}]}
    }
    for {set i [expr {$n - 2}]} {$i >= $m} {incr i -1} {
        catch {$top.panes sashpos $i [expr {$width - [::tcl::mathop::+ 0 {*}[lrange $reqs [expr {$i + 1}] end]] - ($n - 2 - $i) * $sash - $sash}]}
    }
    _clamp $top
}
# Every sash where no pane gets less than it asks for (the main part
# -minmain); when the window is too narrow for that, the panes on the left
# keep theirs.
proc ::vmdkit::window::_clamp {top} {
    variable sash
    if {![winfo exists $top.panes]} return
    set panes [$top.panes panes]
    set n [llength $panes]
    if {$n < 2} return
    set width [winfo width $top.panes]
    set reqs [lmap p $panes { lindex [_req $top $p] 0 }]
    for {set i 0} {$i < $n - 1} {incr i} {
        set lo [expr {[::tcl::mathop::+ {*}[lrange $reqs 0 $i]] + $i * $sash}]
        set hi [expr {$width - [::tcl::mathop::+ 0 {*}[lrange $reqs [expr {$i + 1}] end]] - ($n - 1 - $i) * $sash}]
        set p [$top.panes sashpos $i]
        if {$hi < $lo} { set q $lo } else { set q [expr {min(max($p, $lo), $hi)}] }
        if {$q != $p} { $top.panes sashpos $i $q }
    }
}
proc ::vmdkit::window::_put_sashes {top xs} {
    set i 0
    foreach x $xs {
        if {$i >= [llength [$top.panes panes]] - 1} break
        catch {$top.panes sashpos $i $x}
        incr i
    }
    _clamp $top
}

# The window's size and place, as wm geometry gives it (WxH+X+Y): the last
# known, also while -ondestroy runs.
proc ::vmdkit::window::geometry {top} {
    variable W
    _of "vmdkit window geometry" $top
    if {[winfo exists $top]} { _record $top 0 }
    return $W($top,geometry)
}
# The sashes' places, left to right (the last known, also while
# -ondestroy runs). Given places (one for each sash shown), put them there,
# clamped. Returns the places.
proc ::vmdkit::window::sashes {top args} {
    set call "vmdkit window sashes"
    variable W
    _of $call $top
    if {[llength $args] > 1} { ::vmdkit::fail {WINDOW USAGE} $call "give the sashes' places, or none" }
    if {[llength $args]} {
        set xs [lindex $args 0]
        set n [expr {max(0, [llength [$top.panes panes]] - 1)}]
        if {![string is list $xs] || [llength $xs] != $n} {
            ::vmdkit::fail {WINDOW USAGE} $call "give a place for each sash shown: $n, not \"$xs\""
        }
        foreach x $xs {
            if {![string is integer -strict $x] || $x < 0} { ::vmdkit::fail {WINDOW USAGE} $call "a sash's place is in pixels, 0 or more, not \"$x\"" }
        }
        _put_sashes $top $xs
    }
    if {[winfo exists $top]} { _record $top }
    return $W($top,sashes)
}

# The panes shown, in the layout's order (the main part takes the room
# the window gains).
proc ::vmdkit::window::_arrange {top} {
    variable W
    set want {}
    foreach p $W($top,panes) {
        if {[dict get $W($top,shown) $p]} { lappend want $top.panes.$p }
    }
    set have [$top.panes panes]
    if {$have eq $want} return
    foreach p $have { $top.panes forget $p }
    foreach p $want {
        set wt 0
        if {$p eq "$top.panes.main"} { set wt 1 }
        $top.panes add $p -weight $wt
    }
}
# The toolbar above, the status line below, the panes between (packed in
# that order: a window made small keeps its toolbar and status line).
proc ::vmdkit::window::_repack {top} {
    variable W
    foreach p {toolbar status} { if {[winfo exists $top.$p]} { pack forget $top.$p } }
    pack forget $top.panes
    if {[winfo exists $top.toolbar] && [dict get $W($top,shown) toolbar]} { pack $top.toolbar -side top -fill x }
    if {[winfo exists $top.status] && [dict get $W($top,shown) status]} { pack $top.status -side bottom -fill x }
    pack $top.panes -side top -fill both -expand 1 -padx 6 -pady {2 2}
}
proc ::vmdkit::window::_status_height {top} {
    variable W
    set f TkDefaultFont
    if {$W($top,prefix) ne "" && "$W($top,prefix)UISmall" in [font names]} { set f $W($top,prefix)UISmall }
    expr {[font metrics $f -linespace] + 8}
}

# The size and sashes kept (the last known); -onchange told, a moment
# later, when they changed.
proc ::vmdkit::window::_record {top {tell 1}} {
    variable W; variable change_ms
    if {![info exists W($top,layout)] || ![winfo exists $top]} return
    set g [wm geometry $top]
    set xs {}
    if {[winfo exists $top.panes]} {
        set n [llength [$top.panes panes]]
        for {set i 0} {$i < $n - 1} {incr i} { lappend xs [$top.panes sashpos $i] }
    }
    if {$g eq $W($top,geometry) && $xs eq $W($top,sashes)} return
    set W($top,geometry) $g
    set W($top,sashes) $xs
    if {$tell && $W($top,onchange) ne ""} {
        after cancel $W($top,change)
        set W($top,change) [after $change_ms [list ::vmdkit::window::_tell $top]]
    }
}
proc ::vmdkit::window::_tell {top} {
    variable W
    if {![info exists W($top,change)]} return
    set W($top,change) ""
    if {[catch {{*}$W($top,onchange) $top} err]} { ::vmdkit::log warning "vmdkit window: the -onchange of $top failed: $err" }
}
proc ::vmdkit::window::_configured {top} {
    variable W
    if {![info exists W($top,layout)] || !$W($top,fitted)} return
    _record $top
}
proc ::vmdkit::window::_released {top} {
    variable W
    if {![info exists W($top,layout)] || ![winfo exists $top]} return
    _clamp $top
    _record $top
}
proc ::vmdkit::window::_fonts {top prefix} {
    variable W
    if {![info exists W($top,prefix)] || $prefix ne $W($top,prefix) || $W($top,refont) ne ""} return
    set W($top,refont) [after idle [list ::vmdkit::window::_refont $top]]
}
# A new text size: the status line as tall as its font, the window never
# smaller than its parts now ask for, the sashes clamped.
proc ::vmdkit::window::_refont {top} {
    variable W
    if {![info exists W($top,refont)] || ![winfo exists $top]} return
    set W($top,refont) ""
    if {[winfo exists $top.status]} {
        set h [_status_height $top]
        if {[$top.status cget -height] != $h} { $top.status configure -height $h }
    }
    if {$W($top,fitted)} {
        _minsize $top
        _clamp $top
        _record $top
    }
}
proc ::vmdkit::window::_closing {top} {
    variable W
    if {![info exists W($top,onclose)]} return
    if {$W($top,onclose) eq ""} { destroy $top; return }
    if {[catch {{*}$W($top,onclose) $top} err]} { ::vmdkit::log warning "vmdkit window: the -onclose of $top failed: $err" }
}
# Destroyed: its timers and listener go, -ondestroy is told (the last
# known size and sashes still given), then the window is forgotten.
proc ::vmdkit::window::_gone {top} {
    variable W
    if {![info exists W($top,layout)]} return
    foreach k {change refont} { after cancel $W($top,$k) }
    if {$W($top,listener) ne ""} { ::vmdkit::fonts::unlisten $W($top,listener) }
    set cmd $W($top,ondestroy)
    if {$cmd ne "" && [catch {{*}$cmd $top} err]} { ::vmdkit::log warning "vmdkit window: the -ondestroy of $top failed: $err" }
    array unset W $top,*
}

package provide vmdkit::window 1.9.0
