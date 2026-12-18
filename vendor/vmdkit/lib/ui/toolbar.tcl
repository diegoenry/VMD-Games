# vmdkit::toolbar — a plugin's toolbar: icon buttons (the text when there
# is no icon), toggles bound to a variable, choices of one value among
# several, buttons that drop a menu, separators, tips, states (a disabled
# button shows its dimmed icon), and a progress ring: an arc that fills
# for a share of the work done, or turns while the work has no share to
# give. The toolbar asks for the width all its items need; given less (a
# narrow screen, a large text size), the items that do not fit go into a
# menu at its end (»), in their order, and come back when there is room.
# From the first VMDFlow's and DihedralView's toolbars (_tb_button,
# _tb_toggle, _draw_progress), made per plugin. docs/modules/toolbar.md
# describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::ui 1.9
package require vmdkit::fonts 1.9
package require vmdkit::icons 1.9
package require vmdkit::theme 1.9
package require vmdkit::tip 1.9

namespace eval ::vmdkit::toolbar {
    # per toolbar w: prefix, icons, size, items (names in order), hidden
    # (names not shown for want of room), shown (what is packed now),
    # measure and fit (after ids), listener (fonts), value, busy and text
    # (the ring's), angle and turn (the busy ring's timer); per item
    # w,name,key:
    # kind, path, side, text, command, variable, value, fill
    variable T
    array set T {}
    # how far apart items are, by kind: padx, pady, fill
    variable gaps {button {1 0 none} toggle {1 0 none} choice {1 0 none} dropdown {1 0 none}
        separator {3 3 y} ring {{4 1} 0 none}}
    variable turn_ms 80
    namespace export {[a-z]*}
    namespace ensemble create
}

# Make a toolbar w (a new frame). -prefix: the plugin whose look and fonts
# it takes; -icons: the folder of icons its items name (vmdkit icons
# folder; by default the prefix's, when one is named so); -size: the
# icons' size in pixels. Returns w.
proc ::vmdkit::toolbar::make {w args} {
    set call "vmdkit toolbar make"
    variable T
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts TOOLBAR $call {-prefix "" -icons "" -size 24} $args]
    if {[winfo exists $w]} { ::vmdkit::fail {TOOLBAR USAGE} $call "$w is there already: a toolbar is a new window" }
    set prefix [dict get $o -prefix]
    if {$prefix ne ""} { ::vmdkit::ui::_prefix $call $prefix }
    set size [dict get $o -size]
    if {![string is integer -strict $size] || $size < 8 || $size > 256} {
        ::vmdkit::fail {TOOLBAR USAGE} $call "-size is the icons' size in pixels, 8 to 256, not \"$size\""
    }
    set icons [dict get $o -icons]
    if {$icons ne ""} {
        if {[catch {::vmdkit::icons::names $icons}]} {
            ::vmdkit::fail {TOOLBAR USAGE} $call "no folder of icons is named $icons (vmdkit icons folder $icons dir)"
        }
    } elseif {$prefix ne "" && ![catch {::vmdkit::icons::names $prefix}]} {
        set icons $prefix
    }
    ttk::frame $w -padding {6 4 6 2}
    # (the toolbar asks for the width every item needs, whatever is shown:
    # items moved into the menu at its end must not make it ask for less)
    pack propagate $w 0
    array set T [list $w,prefix $prefix $w,icons $icons $w,size [expr {$size * 1}] $w,items {} $w,hidden {} \
        $w,shown "" $w,measure "" $w,fit "" $w,listener "" $w,value "" $w,busy 0 $w,text "" $w,angle 90 $w,turn ""]
    ttk::menubutton $w.more -text "»" -style Toolbutton -takefocus 0 -menu $w.more.m
    menu $w.more.m -tearoff 0 -postcommand [list ::vmdkit::toolbar::_fill_more $w]
    ::vmdkit::tip::add $w.more "More: what does not fit here" -prefix $prefix
    bind $w <Configure> [list ::vmdkit::toolbar::_fit_later $w]
    # (a look or a text size changes what the items ask for)
    bind $w <<ThemeChanged>> +[list ::vmdkit::toolbar::_measure_later $w]
    bind $w <Destroy> [list ::vmdkit::toolbar::_gone $w %W]
    if {$prefix ne ""} { set T($w,listener) [::vmdkit::fonts::listen [list ::vmdkit::toolbar::_fonts $w]] }
    _styled $w
    _measure $w
    return $w
}
proc ::vmdkit::toolbar::_of {call w} {
    variable T
    if {![info exists T($w,items)]} { ::vmdkit::fail {TOOLBAR USAGE} $call "$w is not a toolbar (vmdkit toolbar make)" }
}
proc ::vmdkit::toolbar::_item {call w n} {
    variable T
    _of $call $w
    if {$n ni $T($w,items)} {
        if {[llength $T($w,items)]} { set has "it has [join $T($w,items) {, }]" } else { set has "it has none" }
        ::vmdkit::fail {TOOLBAR USAGE} $call "the toolbar has no item $n ($has)"
    }
}
# A new item's name and side, checked; options parsed.
proc ::vmdkit::toolbar::_new {call w n spec argv} {
    variable T
    ::vmdkit::ui::_need_tk $call
    _of $call $w
    if {![regexp {^[a-z][a-z0-9_]{0,31}$} $n] || $n eq "more"} {
        ::vmdkit::fail {TOOLBAR USAGE} $call "an item's name is a word of lower-case letters, digits and _ (not more), not \"$n\""
    }
    if {$n in $T($w,items)} { ::vmdkit::fail {TOOLBAR USAGE} $call "the toolbar has an item $n already" }
    set o [::vmdkit::opts TOOLBAR $call [dict merge $spec {-side left}] $argv]
    if {[dict get $o -side] ni {left right}} { ::vmdkit::fail {TOOLBAR USAGE} $call "-side is left or right, not \"[dict get $o -side]\"" }
    foreach k {-command -fill} {
        if {[dict exists $o $k] && ![string is list [dict get $o $k]]} { ::vmdkit::fail {TOOLBAR USAGE} $call "$k is a command prefix" }
    }
    return $o
}
# The image options of an item's icon ({} when it has none: its text then).
proc ::vmdkit::toolbar::_face {w n icon text} {
    variable T
    if {$icon ne "" && $T($w,icons) ne ""} {
        set img [::vmdkit::icons::get $T($w,icons) $icon $T($w,size)]
        if {$img ne ""} {
            set dim [::vmdkit::icons::dim $T($w,icons) $icon $T($w,size)]
            return [list -image [list $img disabled $dim]]
        }
    }
    if {$text eq ""} { set text $n }
    list -text $text
}
proc ::vmdkit::toolbar::_keep {w n kind o path} {
    variable T
    lappend T($w,items) $n
    set T($w,$n,kind) $kind
    set T($w,$n,path) $path
    set T($w,$n,side) [dict get $o -side]
    foreach k {text command variable value fill} {
        if {[dict exists $o -$k]} { set T($w,$n,$k) [dict get $o -$k] } else { set T($w,$n,$k) "" }
    }
    if {[dict exists $o -tip] && [dict get $o -tip] ne ""} { ::vmdkit::tip::add $path [dict get $o -tip] -prefix $T($w,prefix) }
    bind $path <Configure> +[list ::vmdkit::toolbar::_measure_later $w]
    _styled $w
    _measure_later $w
    return $path
}

# A button: its icon (-icon, from the toolbar's folder; its text when
# there is none), its tip, its command (called when pressed; an error it
# raises is logged).
proc ::vmdkit::toolbar::add {w n args} {
    set call "vmdkit toolbar add"
    set o [_new $call $w $n {-icon "" -text "" -tip "" -command ""} $args]
    set b [ttk::button $w.$n -style Toolbutton -takefocus 0 {*}[_face $w $n [dict get $o -icon] [dict get $o -text]] \
        -command [list ::vmdkit::toolbar::_run $w $n]]
    _keep $w $n button $o $b
}
# A toggle: pressed while the variable (a global or fully qualified name)
# is 1; the command is called after each press.
proc ::vmdkit::toolbar::toggle {w n args} {
    set call "vmdkit toolbar toggle"
    set o [_new $call $w $n {-variable "" -icon "" -text "" -tip "" -command ""} $args]
    if {[dict get $o -variable] eq ""} { ::vmdkit::fail {TOOLBAR USAGE} $call "a toggle needs -variable, the variable it sets to 1 or 0" }
    set b [ttk::checkbutton $w.$n -style Toolbutton -takefocus 0 -variable [dict get $o -variable] \
        {*}[_face $w $n [dict get $o -icon] [dict get $o -text]] -command [list ::vmdkit::toolbar::_run $w $n]]
    _keep $w $n toggle $o $b
}
# One of a choice: pressed while the variable holds its value (the tabs of
# a window: one value each).
proc ::vmdkit::toolbar::choice {w n args} {
    set call "vmdkit toolbar choice"
    set o [_new $call $w $n {-variable "" -value "" -icon "" -text "" -tip "" -command ""} $args]
    if {[dict get $o -variable] eq ""} { ::vmdkit::fail {TOOLBAR USAGE} $call "a choice needs -variable, the variable its -value goes to" }
    set b [ttk::radiobutton $w.$n -style Toolbutton -takefocus 0 -variable [dict get $o -variable] -value [dict get $o -value] \
        {*}[_face $w $n [dict get $o -icon] [dict get $o -text]] -command [list ::vmdkit::toolbar::_run $w $n]]
    _keep $w $n choice $o $b
}
# A button that drops a menu: -fill, a command prefix called with the menu
# (emptied) each time it is about to show, fills it.
proc ::vmdkit::toolbar::dropdown {w n args} {
    set call "vmdkit toolbar dropdown"
    set o [_new $call $w $n {-fill "" -icon "" -text "" -tip ""} $args]
    if {[dict get $o -fill] eq ""} { ::vmdkit::fail {TOOLBAR USAGE} $call "a dropdown needs -fill, the command that fills its menu" }
    set b [ttk::menubutton $w.$n -style Toolbutton -takefocus 0 -menu $w.$n.m {*}[_face $w $n [dict get $o -icon] [dict get $o -text]]]
    menu $w.$n.m -tearoff 0 -postcommand [list ::vmdkit::toolbar::_fill_drop $w $n $w.$n.m]
    _keep $w $n dropdown $o $b
}
# A line between groups of items. Returns its name (sep1, sep2 …).
proc ::vmdkit::toolbar::separator {w args} {
    set call "vmdkit toolbar separator"
    variable T
    _of $call $w
    set k 1
    while {"sep$k" in $T($w,items)} { incr k }
    set o [_new $call $w sep$k {} $args]
    ttk::separator $w.sep$k -orient vertical
    _keep $w sep$k separator $o $w.sep$k
    return sep$k
}
# The progress ring (one a toolbar), set with progress. Returns its window.
proc ::vmdkit::toolbar::ring {w args} {
    set call "vmdkit toolbar ring"
    variable T
    _of $call $w
    if {"ring" in $T($w,items)} { ::vmdkit::fail {TOOLBAR USAGE} $call "the toolbar has its ring already" }
    set o [_new $call $w ring {-tip ""} $args]
    set s [expr {max(12, $T($w,size) - 2)}]
    ttk::frame $w.ring
    canvas $w.ring.c -width $s -height $s -highlightthickness 0 -borderwidth 0
    ttk::label $w.ring.l -text "" -style Muted.TLabel
    pack $w.ring.c -side left
    pack $w.ring.l -side left -padx {2 0}
    if {$T($w,prefix) ne ""} {
        catch {::vmdkit::theme::follow $T($w,prefix) $w.ring.c}
        if {[dict get $o -tip] ne ""} { ::vmdkit::tip::add $w.ring.c [dict get $o -tip] -prefix $T($w,prefix) }
    } elseif {[dict get $o -tip] ne ""} {
        ::vmdkit::tip::add $w.ring.c [dict get $o -tip]
    }
    # (its colours are the look's: drawn again when a look is applied)
    bind $w.ring.c <<ThemeChanged>> [list after idle [list ::vmdkit::toolbar::_draw $w]]
    dict unset o -tip
    _keep $w ring ring $o $w.ring
    _draw $w
    return $w.ring
}

# Progress on the ring: a share of the work done (0 to 1: an arc that
# fills), busy (an arc that turns: work with no share to give), or "" (no
# work). -text: a short text beside the ring ("" for none). Returns the
# value shown; with no value, the one shown now.
proc ::vmdkit::toolbar::progress {w args} {
    set call "vmdkit toolbar progress"
    variable T
    _of $call $w
    if {"ring" ni $T($w,items)} { ::vmdkit::fail {TOOLBAR USAGE} $call "the toolbar has no ring (vmdkit toolbar ring)" }
    if {[llength $args] % 2} {
        set v [lindex $args 0]
        set o [::vmdkit::opts TOOLBAR $call {-text "\0"} [lrange $args 1 end]]
        # (a computed share is not asked as text: T-SHIM1)
        set busy 0
        if {[::vmdkit::num::isnum $v]} {
            set v [::vmdkit::num::dec $v]
            if {$v < 0} { set v 0.0 } elseif {$v > 1} { set v 1.0 }
        } elseif {$v eq "busy"} {
            set busy 1
        } elseif {$v ne ""} {
            ::vmdkit::fail {TOOLBAR USAGE} $call "the progress is a share of the work done (0 to 1), busy, or \"\", not \"$v\""
        }
        set T($w,value) $v
        set T($w,busy) $busy
        if {[dict get $o -text] ne "\0"} { _text $w [dict get $o -text] }
        if {$busy} {
            if {$T($w,turn) eq ""} { set T($w,turn) [after $::vmdkit::toolbar::turn_ms [list ::vmdkit::toolbar::_turn $w]] }
        } else {
            after cancel $T($w,turn)
            set T($w,turn) ""
        }
        _draw $w
    } else {
        set o [::vmdkit::opts TOOLBAR $call {-text "\0"} $args]
        if {[dict get $o -text] ne "\0"} { _text $w [dict get $o -text] }
    }
    return $T($w,value)
}
proc ::vmdkit::toolbar::_text {w t} {
    variable T
    if {$T($w,text) eq $t} return
    set T($w,text) $t
    $w.ring.l configure -text $t
    _measure_later $w
}
proc ::vmdkit::toolbar::_turn {w} {
    variable T; variable turn_ms
    if {![info exists T($w,turn)]} return
    set T($w,turn) ""
    if {!$T($w,busy) || ![winfo exists $w.ring.c]} return
    set T($w,angle) [expr {($T($w,angle) - 30) % 360}]
    _draw $w
    set T($w,turn) [after $turn_ms [list ::vmdkit::toolbar::_turn $w]]
}
# The ring drawn: its track, and an arc for a share or for work going on.
proc ::vmdkit::toolbar::_draw {w} {
    variable T
    if {![info exists T($w,value)] || ![winfo exists $w.ring.c]} return
    set c $w.ring.c
    set s [$c cget -width]
    set lw [expr {max(2, round($s / 8.0))}]
    set i [expr {$lw / 2 + 1}]
    set e [expr {$s - $i}]
    set track #d3d8df; set ink #2f6fdb
    # (the colours of the plugin's look: the dark look's when it is dark)
    if {![info exists T($w,prefix)] || $T($w,prefix) eq "" || [catch {::vmdkit::theme::colors $T($w,prefix)} tk]} {
        if {[catch {::vmdkit::theme::tokens} tk]} { set tk {} }
    }
    if {[llength $tk]} {
        if {[dict exists $tk border]} { set track [dict get $tk border] }
        if {[dict exists $tk accent]} { set ink [dict get $tk accent] }
    }
    $c delete all
    $c create oval $i $i $e $e -outline $track -width $lw -tags track
    set v $T($w,value)
    if {$T($w,busy)} {
        $c create arc $i $i $e $e -start $T($w,angle) -extent -80 -style arc -outline $ink -width $lw -tags arc
    } elseif {![::vmdkit::num::blank $v] && $v > 0} {
        $c create arc $i $i $e $e -start 90 -extent [expr {-min(359.9, 360.0 * $v)}] -style arc -outline $ink -width $lw -tags arc
    }
}

# An item's state: normal or disabled (a disabled button shows its dimmed
# icon). Given one, set it. Returns the state.
proc ::vmdkit::toolbar::state {w n {st ""}} {
    set call "vmdkit toolbar state"
    variable T
    _item $call $w $n
    if {$T($w,$n,kind) in {separator ring}} { ::vmdkit::fail {TOOLBAR USAGE} $call "a $T($w,$n,kind) has no state" }
    set b $T($w,$n,path)
    if {$st ne ""} {
        switch -- $st {
            normal { if {[$b instate disabled]} { $b state !disabled } }
            disabled { if {![$b instate disabled]} { $b state disabled } }
            default { ::vmdkit::fail {TOOLBAR USAGE} $call "a state is normal or disabled, not \"$st\"" }
        }
    }
    if {[$b instate disabled]} { return disabled }
    return normal
}
# The items' names, in their order.
proc ::vmdkit::toolbar::names {w} {
    variable T
    _of "vmdkit toolbar names" $w
    return $T($w,items)
}
# An item's window (for a tip, a key's binding, a test).
proc ::vmdkit::toolbar::item {w n} {
    variable T
    _item "vmdkit toolbar item" $w $n
    return $T($w,$n,path)
}
# The items not shown for want of room (in the menu at the toolbar's end).
proc ::vmdkit::toolbar::overflow {w} {
    variable T
    _of "vmdkit toolbar overflow" $w
    return $T($w,hidden)
}

# An item's command, called; its error logged (VMD has no background error
# handler: an error in a button's command would vanish).
proc ::vmdkit::toolbar::_run {w n} {
    variable T
    if {![info exists T($w,$n,command)] || $T($w,$n,command) eq ""} return
    if {[catch {{*}$T($w,$n,command)} err]} { ::vmdkit::log warning "vmdkit toolbar: the command of $n in $w failed: $err" }
    return
}
proc ::vmdkit::toolbar::_fill_drop {w n m} {
    variable T
    # (its entries and its submenus: the fill makes them again; since 0.9.0,
    # before only the entries, and a fill that made a submenu failed the
    # second time)
    $m delete 0 end
    foreach c [winfo children $m] { destroy $c }
    if {![info exists T($w,$n,fill)]} return
    if {[catch {{*}$T($w,$n,fill) $m} err]} { ::vmdkit::log warning "vmdkit toolbar: the menu of $n in $w could not be filled: $err" }
}
# The menu at the end: the items moved there, in their order.
proc ::vmdkit::toolbar::_fill_more {w} {
    variable T
    set m $w.more.m
    $m delete 0 end
    set sep 0
    foreach n $T($w,hidden) {
        set kind $T($w,$n,kind)
        if {$kind eq "separator"} { set sep 1; continue }
        if {$kind eq "ring"} continue
        # (an empty menu's last index: none in Tk 8.6, "" in Tk 9)
        if {$sep && [$m index end] ni {"" none}} { $m add separator }
        set sep 0
        set label $T($w,$n,text)
        if {$label eq ""} { set label [lindex [split [::vmdkit::tip::text_of $T($w,$n,path)] \n] 0] }
        if {$label eq ""} { set label $n }
        set st normal
        if {[$T($w,$n,path) instate disabled]} { set st disabled }
        switch -- $kind {
            button { $m add command -label $label -state $st -command [list ::vmdkit::toolbar::_run $w $n] }
            toggle { $m add checkbutton -label $label -state $st -variable $T($w,$n,variable) -command [list ::vmdkit::toolbar::_run $w $n] }
            choice {
                $m add radiobutton -label $label -state $st -variable $T($w,$n,variable) -value $T($w,$n,value) \
                    -command [list ::vmdkit::toolbar::_run $w $n]
            }
            dropdown {
                set sub $m.d_$n
                if {![winfo exists $sub]} { menu $sub -tearoff 0 -postcommand [list ::vmdkit::toolbar::_fill_drop $w $n $sub] }
                $m add cascade -label $label -state $st -menu $sub
            }
        }
    }
}

# What the items need, asked for whole; then laid out.
proc ::vmdkit::toolbar::_measure_later {w} {
    variable T
    if {![info exists T($w,measure)] || $T($w,measure) ne ""} return
    set T($w,measure) [after idle [list ::vmdkit::toolbar::_measure $w]]
}
proc ::vmdkit::toolbar::_measure {w} {
    variable T
    if {![info exists T($w,measure)] || ![winfo exists $w]} return
    set T($w,measure) ""
    set W [_width $w $T($w,items)]
    set H [winfo reqheight $w.more]
    foreach n $T($w,items) { set H [expr {max($H, [winfo reqheight $T($w,$n,path)])}] }
    lassign [_padding $w] l t r b
    incr W [expr {$l + $r}]
    incr H [expr {$t + $b}]
    if {[$w cget -width] != $W} { $w configure -width $W }
    if {[$w cget -height] != $H} { $w configure -height $H }
    _fit $w
}
proc ::vmdkit::toolbar::_padding {w} {
    set p [$w cget -padding]
    switch -- [llength $p] {
        0 { return {0 0 0 0} }
        1 { return [list $p $p $p $p] }
        2 { lassign $p x y; return [list $x $y $x $y] }
        3 { lassign $p l t r; return [list $l $t $r $t] }
        default { return [lrange $p 0 3] }
    }
}
# The width items take, their gaps included.
proc ::vmdkit::toolbar::_width {w names} {
    variable T; variable gaps
    set W 0
    foreach n $names {
        lassign [dict get $gaps $T($w,$n,kind)] px
        lassign $px a b
        if {$b eq ""} { set b $a }
        incr W [expr {[winfo reqwidth $T($w,$n,path)] + $a + $b}]
    }
    return $W
}
proc ::vmdkit::toolbar::_fit_later {w} {
    variable T
    if {![info exists T($w,fit)] || $T($w,fit) ne ""} return
    set T($w,fit) [after idle [list ::vmdkit::toolbar::_fit $w]]
}
# The items that fit in the width given, shown; the others in the menu at
# the end (the last of those on the left first; those on the right stay).
proc ::vmdkit::toolbar::_fit {w} {
    variable T
    if {![info exists T($w,fit)] || ![winfo exists $w]} return
    after cancel $T($w,fit)
    set T($w,fit) ""
    lassign [_padding $w] l t r b
    set avail [expr {[winfo width $w] - $l - $r}]
    set left {}; set right {}
    foreach n $T($w,items) {
        if {$T($w,$n,side) eq "right"} { lappend right $n } else { lappend left $n }
    }
    set hidden {}
    if {[winfo width $w] > 1 && [_width $w $T($w,items)] > $avail} {
        set room [expr {$avail - [_width $w $right] - [winfo reqwidth $w.more] - 2}]
        set used 0
        set cut [llength $left]
        set i 0
        foreach n $left {
            incr used [_width $w [list $n]]
            if {$used > $room} { set cut $i; break }
            incr i
        }
        # (a separator left at the end of what is shown goes too)
        while {$cut > 0 && $T($w,[lindex $left [expr {$cut - 1}]],kind) eq "separator"} { incr cut -1 }
        set hidden [lrange $left $cut end]
    }
    set shown [list [lmap n $T($w,items) { if {$n in $hidden} continue; set n }] [llength $hidden]]
    set T($w,hidden) $hidden
    if {$shown eq $T($w,shown)} return
    set T($w,shown) $shown
    _pack $w $left $right $hidden
}
proc ::vmdkit::toolbar::_pack {w left right hidden} {
    variable T; variable gaps
    foreach n $T($w,items) { pack forget $T($w,$n,path) }
    pack forget $w.more
    foreach n $right { _pack1 $w $n right }
    if {[llength $hidden]} { pack $w.more -side right -padx 1 }
    foreach n $left {
        if {$n ni $hidden} { _pack1 $w $n left }
    }
}
proc ::vmdkit::toolbar::_pack1 {w n side} {
    variable T; variable gaps
    lassign [dict get $gaps $T($w,$n,kind)] px py fill
    pack $T($w,$n,path) -side $side -padx $px -pady $py -fill $fill
}

# The plugin's look for items made after its window took it.
proc ::vmdkit::toolbar::_styled {w} {
    variable T
    if {$T($w,prefix) eq ""} return
    catch {::vmdkit::theme::style_tree $T($w,prefix) $w}
}
proc ::vmdkit::toolbar::_fonts {w prefix} {
    variable T
    if {![info exists T($w,prefix)] || $prefix ne $T($w,prefix)} return
    _measure_later $w
}
proc ::vmdkit::toolbar::_gone {w W} {
    variable T
    if {$W ne $w || ![info exists T($w,items)]} return
    foreach k {measure fit turn} { after cancel $T($w,$k) }
    if {$T($w,listener) ne ""} { ::vmdkit::fonts::unlisten $T($w,listener) }
    array unset T $w,*
}

package provide vmdkit::toolbar 1.9.0
