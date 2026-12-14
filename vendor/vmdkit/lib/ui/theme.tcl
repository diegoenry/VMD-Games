# vmdkit::theme — a plugin's look, without touching VMD's. ttk themes are
# global to VMD, so a plugin never switches VMD's theme, nor changes an
# unprefixed style (TButton, Treeview …). It has styles of its own instead,
# one set per look, named with its prefix: <P>H.* (VMD's own theme: fonts
# only), <P>N.* (macOS native: the aqua theme's elements and settings,
# borrowed while VMD 2 runs clam), <P>F.* (flat: clam's configurable
# elements in the kit's colours, with image check boxes, in any theme) and
# <P>D.* (dark: the flat look in the kit's dark colours, since 0.8.0).
# Widgets keep logical style names (TButton, Muted.TLabel …); style_tree
# gives each the active look's. VMD 2's own settings are undone where they
# would show: its option-database font, its grey fields, its ttk padding.
# From the first VMDFlow's theme.tcl (itself Molywood Studio's and
# DihedralView's), made per plugin. docs/modules/theme.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::ui 1.9
package require vmdkit::fonts 1.9
package require vmdkit::icons 1.9

namespace eval ::vmdkit::theme {
    # per prefix: choice, mode, applied (the ttk theme it was built for),
    # tops (its windows), bgs (classic widgets whose background follows),
    # listbox (the colours of drop-down lists), listener (fonts)
    variable S
    array set S {}
    # "prefix,ttktheme,mode" already defined
    variable defined {}
    variable names {auto "Automatic" native "macOS native" flat "Flat" dark "Dark" host "VMD's own"}
    variable native_themes {aqua vista xpnative winnative}
    # aqua's element that paints nested backgrounds
    variable bg_element fill
    # the flat look's colours
    variable P
    array set P {
        bg #f4f5f7 surface #ffffff border #d3d8df border2 #bcc3cd ink #262b33
        muted #5f6673 read #374151 disabled #a0a6b0 accent #2f6fdb soft #dbe7fb
        hover #eaeef3 pressed #dde2e9 heading #eef0f3 tab #e4e8ee thumb #c7cdd5
        thumb2 #a9b1bc arrow #5b6472 selborder #a9c4f0 tip #333a45 tipink #ffffff problem #b3261e
    }
    # the levels' colours beside problem (error): a problems list's and a
    # log's warnings, notes and lines done (since 0.8.0; the first VMDFlow's)
    array set P {warning #9a6400 note #1f5fae done #2e7d32}
    # the dark look's: the same names, every text on its background at
    # least 4.5:1 (WCAG AA; tests/t0/ui.tcl computes them)
    variable PD
    array set PD {
        bg #1f2329 surface #2a2f37 border #3a414b border2 #4b535f ink #e6e9ee
        muted #a0a8b4 read #c9ced6 disabled #68707c accent #5b9bff soft #2c4670
        hover #333a44 pressed #3c4450 heading #272c33 tab #191c21 thumb #4a525d
        thumb2 #606a77 arrow #b4bcc8 selborder #4f7fc4 tip #454c58 tipink #f4f6f8 problem #ff8a80
    }
    array set PD {warning #e0a23a note #7fb2ff done #6cc070}
    variable classes {TButton Toolbutton TCheckbutton TRadiobutton TEntry TCombobox TSpinbox
        TMenubutton TLabel TFrame TLabelframe TLabelframe.Label TNotebook TNotebook.Tab
        Treeview Vertical.TScrollbar Horizontal.TScrollbar TSeparator TPanedwindow}
    # logical styles -> the class they are made from
    variable roles {Muted.TLabel TLabel Read.TLabel TLabel Title.TLabel TLabel Problem.TLabel TLabel
                    Section.TLabel TLabel Section.TLabelframe TLabelframe Holder.TFrame TFrame}
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Choices
#---------------------------------------------------------------------------

# The choices that make sense here, in a settings menu's order.
proc ::vmdkit::theme::available {} {
    variable native_themes
    ::vmdkit::ui::_need_tk "vmdkit theme available"
    set out auto
    if {[tk windowingsystem] eq "aqua" || [ttk::style theme use] in $native_themes} { lappend out native }
    lappend out flat dark host
}
# What a settings menu calls a choice.
proc ::vmdkit::theme::title {look} {
    variable names
    if {![dict exists $names $look]} { ::vmdkit::fail {THEME USAGE} "vmdkit theme title" "a look is auto, native, flat, dark or host, not \"$look\"" }
    if {$look eq "native" && [::vmdkit::ui::has_tk] && [tk windowingsystem] ne "aqua"} { return "Native (Windows)" }
    dict get $names $look
}
# What a choice is in this VMD: host, native, flat or dark. (auto is
# never dark: VMD's own windows do not follow the system's dark mode.)
proc ::vmdkit::theme::resolve {look} {
    set call "vmdkit theme resolve"
    variable native_themes
    ::vmdkit::ui::_need_tk $call
    switch -- $look {
        host { return host }
        flat { return flat }
        dark { return dark }
        auto - native {
            if {[ttk::style theme use] in $native_themes} { return host }
            if {[tk windowingsystem] eq "aqua" && "aqua" in [ttk::style theme names]} { return native }
            return flat
        }
    }
    ::vmdkit::fail {THEME USAGE} $call "a look is auto, native, flat, dark or host, not \"$look\""
}

#---------------------------------------------------------------------------
# A plugin's look
#---------------------------------------------------------------------------

# A plugin's look, made ready (its fonts too, when they are not: 12 pt).
# Returns the prefix.
proc ::vmdkit::theme::init {prefix args} {
    set call "vmdkit theme init"
    variable S
    ::vmdkit::ui::_prefix $call $prefix
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts THEME $call {-look auto} $args]
    resolve [dict get $o -look]
    if {$prefix ni [::vmdkit::fonts::prefixes]} { ::vmdkit::fonts::init $prefix }
    if {![info exists S($prefix,choice)]} {
        array set S [list $prefix,tops {} $prefix,bgs {} $prefix,mode "" $prefix,applied "" $prefix,listbox {}]
        set S($prefix,listener) [::vmdkit::fonts::listen [list ::vmdkit::theme::_fonts_changed]]
    }
    set S($prefix,choice) [dict get $o -look]
    return $prefix
}
proc ::vmdkit::theme::_of {call prefix} {
    variable S
    ::vmdkit::ui::_prefix $call $prefix
    if {![info exists S($prefix,choice)]} { ::vmdkit::fail {THEME STATE} $call "the look of $prefix is not made: vmdkit theme init $prefix" }
}
proc ::vmdkit::theme::_letter {mode} {
    dict get {host H native N flat F dark D} $mode
}

# Use a look (a choice: auto, native, flat, dark, host; by default the one
# chosen before) in every window of the plugin. Returns what it is here:
# host, native, flat or dark. (Not named apply: that would hide Tcl's apply in
# this namespace, T-NS2.)
proc ::vmdkit::theme::use {prefix args} {
    set call "vmdkit theme use"
    variable S
    _of $call $prefix
    if {[llength $args] > 1} { ::vmdkit::fail {THEME USAGE} $call "give a look, or none" }
    if {[llength $args]} {
        resolve [lindex $args 0]
        set S($prefix,choice) [lindex $args 0]
    }
    set m [resolve $S($prefix,choice)]
    if {[catch {_define $prefix $m} err]} {
        # (a look that cannot be made here, an unusual Tk: VMD's own)
        ::vmdkit::log warning "$prefix: the look \"$m\" cannot be made here ($err): VMD's own is used"
        set m host
        _define $prefix host
    }
    set S($prefix,mode) $m
    set S($prefix,applied) [ttk::style theme use]
    _fonts $prefix
    set keep {}
    foreach top $S($prefix,tops) {
        if {![winfo exists $top]} continue
        lappend keep $top
        _options $prefix $top
        style_tree $prefix $top
    }
    set S($prefix,tops) $keep
    set keep {}
    foreach wd $S($prefix,bgs) {
        if {[winfo exists $wd]} { catch {$wd configure -background [bg $prefix]}; lappend keep $wd }
    }
    set S($prefix,bgs) $keep
    return $m
}
# The choice made, and what the look is here.
proc ::vmdkit::theme::choice {prefix} {
    variable S
    _of "vmdkit theme choice" $prefix
    return $S($prefix,choice)
}
proc ::vmdkit::theme::mode {prefix} {
    variable S
    _of "vmdkit theme mode" $prefix
    return $S($prefix,mode)
}

# A window of the plugin: its widgets take the look now and at every
# apply, and when VMD's theme changes. Forgotten when it is destroyed.
proc ::vmdkit::theme::track {prefix top} {
    set call "vmdkit theme track"
    variable S
    _of $call $prefix
    if {![winfo exists $top]} { ::vmdkit::fail {THEME USAGE} $call "there is no window $top" }
    if {$S($prefix,mode) eq ""} { use $prefix }
    if {$top ni $S($prefix,tops)} {
        lappend S($prefix,tops) $top
        bind $top <<ThemeChanged>> +[list ::vmdkit::theme::_rethemed $prefix]
    }
    _options $prefix $top
    style_tree $prefix $top
    return $top
}
# A classic widget (a canvas, a text) whose background is the window's.
proc ::vmdkit::theme::follow {prefix w} {
    set call "vmdkit theme follow"
    variable S
    _of $call $prefix
    if {![winfo exists $w]} { ::vmdkit::fail {THEME USAGE} $call "there is no window $w" }
    if {$w ni $S($prefix,bgs)} { lappend S($prefix,bgs) $w }
    catch {$w configure -background [bg $prefix]}
    return $w
}
# The style a widget of a logical style is given in the active look
# (Muted.TLabel -> MpF.Muted.TLabel).
proc ::vmdkit::theme::style {prefix role} {
    variable S
    _of "vmdkit theme style" $prefix
    set m $S($prefix,mode)
    if {$m eq ""} { set m [resolve $S($prefix,choice)] }
    return $prefix[_letter $m].$role
}
# The window background of the active look.
proc ::vmdkit::theme::bg {prefix} {
    variable S
    _of "vmdkit theme bg" $prefix
    set m $S($prefix,mode)
    if {$m eq ""} { set m host }
    set p $prefix[_letter $m]
    set c [ttk::style lookup $p.TFrame -background]
    if {$c eq ""} { set c [ttk::style lookup TFrame -background] }
    if {$c eq ""} { set c #f4f5f7 }
    return $c
}
# A look's colours, by name (bg, surface, ink, muted, accent …): the flat
# look's (by default), or the dark look's. No Tk needed.
proc ::vmdkit::theme::tokens {{look flat}} {
    variable P; variable PD
    switch -- $look {
        flat { set a P }
        dark { set a PD }
        default { ::vmdkit::fail {THEME USAGE} "vmdkit theme tokens" "the kit's colours are the flat look's or the dark look's: flat or dark, not \"$look\"" }
    }
    set out [dict create]
    foreach k [lsort [array names $a]] { dict set out $k [set ${a}($k)] }
    return $out
}
# Is the plugin's look light or dark (dark only for the dark look)? What
# the kit's drawings of its windows take (vmdkit plot table -scheme).
proc ::vmdkit::theme::scheme {prefix} {
    variable S
    _of "vmdkit theme scheme" $prefix
    if {$S($prefix,mode) eq "dark" || ($S($prefix,mode) eq "" && $S($prefix,choice) eq "dark")} { return dark }
    return light
}
# The colours of the plugin's look, by name: the dark look's when it is
# dark, else the flat look's (what a plugin draws on its canvases takes).
proc ::vmdkit::theme::colors {prefix} {
    _of "vmdkit theme colors" $prefix
    if {[scheme $prefix] eq "dark"} { return [tokens dark] }
    return [tokens flat]
}

#---------------------------------------------------------------------------
# Borrowing elements from another theme
#---------------------------------------------------------------------------

proc ::vmdkit::theme::_elements {theme} {
    variable elemcache
    if {![info exists elemcache($theme)]} {
        set elemcache($theme) [ttk::style theme settings $theme {ttk::style element names}]
    }
    return $elemcache($theme)
}
# The theme and element that implement name in theme: the longest dotted
# suffix it defines, else the one the default theme defines; "" when the
# element is generic.
proc ::vmdkit::theme::_impl {theme name} {
    set parts [split $name .]
    set ts [list $theme]
    if {$theme ne "default"} { lappend ts default }
    foreach t $ts {
        set el [_elements $t]
        for {set i 0} {$i < [llength $parts]} {incr i} {
            set cand [join [lrange $parts $i end] .]
            if {$cand in $el} { return [list $t $cand] }
        }
    }
    return ""
}
# A layout as {element {options}} pairs.
proc ::vmdkit::theme::_nodes {L} {
    set out {}
    set i 0; set n [llength $L]
    while {$i < $n} {
        set el [lindex $L $i]; incr i
        set opts {}
        while {$i < $n && [string match -* [lindex $L $i]]} {
            lappend opts [lindex $L $i] [lindex $L [expr {$i + 1}]]
            incr i 2
        }
        lappend out $el $opts
    }
    return $out
}
# A layout in which every theme-specific element is a clone (pre.name) of
# the one theme would use.
proc ::vmdkit::theme::_clone {pre theme L} {
    set out {}
    foreach {el opts} [_nodes $L] {
        set impl [_impl $theme $el]
        if {$impl ne ""} {
            set new $pre.$el
            if {$new ni [ttk::style element names]} { ttk::style element create $new from {*}$impl }
            set el $new
        }
        if {[dict exists $opts -children]} {
            dict set opts -children [_clone $pre $theme [dict get $opts -children]]
        }
        lappend out $el {*}$opts
    }
    return $out
}
# Layout of cls in theme, as style pre.as.
proc ::vmdkit::theme::_borrow {pre theme cls {as ""}} {
    if {$as eq ""} { set as $cls }
    set L [ttk::style theme settings $theme [list ttk::style layout $cls]]
    if {[llength $L]} { ttk::style layout $pre.$as [_clone $pre $theme $L] }
    return $L
}

#---------------------------------------------------------------------------
# The three looks
#---------------------------------------------------------------------------

proc ::vmdkit::theme::_define {prefix mode} {
    variable defined
    set key "$prefix,[ttk::style theme use],$mode"
    if {$key in $defined} return
    _define_$mode $prefix $prefix[_letter $mode]
    lappend defined $key
}

# VMD's own theme: styles inherit everything; fonts and a few colours.
proc ::vmdkit::theme::_define_host {prefix p} {
    variable S
    ttk::style configure $p.Muted.TLabel -foreground #5f6673
    ttk::style configure $p.Read.TLabel -foreground #374151
    ttk::style configure $p.Problem.TLabel -foreground #b3261e
    if {[ttk::style theme use] eq "aqua"} {
        # aqua pads notebook pages by 18 px on each side; the pages have their own
        ttk::style configure $p.TNotebook -padding {2 4 2 2}
        ttk::style configure $p.TNotebook.Tab -padding {5 2}
    }
    set S($prefix,listbox) {}
}

# macOS native while another theme is in use: aqua's elements and settings.
proc ::vmdkit::theme::_define_native {prefix p} {
    variable classes; variable bg_element; variable S
    set rcfg [ttk::style theme settings aqua {ttk::style configure .}]
    set rmap [ttk::style theme settings aqua {ttk::style map .}]
    foreach cls $classes {
        _borrow $p aqua $cls
        set cfg [dict merge $rcfg [ttk::style theme settings aqua [list ttk::style configure $cls]]]
        set mp  [dict merge $rmap [ttk::style theme settings aqua [list ttk::style map $cls]]]
        if {[llength $cfg]} { ttk::style configure $p.$cls {*}$cfg }
        if {[llength $mp]} { ttk::style map $p.$cls {*}$mp }
    }
    # Aqua shades a widget's background by how deeply it sits in group boxes
    # and notebooks; its "fill" element does that. Borrowed widgets draw it
    # first, or they would show flat boxes inside group boxes.
    set bgel $p.nestedfill
    if {$bgel ni [ttk::style element names]} { ttk::style element create $bgel from aqua $bg_element }
    foreach cls {TFrame TLabel TCheckbutton TRadiobutton TButton Toolbutton TMenubutton
                 TNotebook TEntry TCombobox TSpinbox TPanedwindow} {
        set L [ttk::style layout $p.$cls]
        if {[llength $L] && [lindex $L 0] ne $bgel} { ttk::style layout $p.$cls [concat [list $bgel -sticky nswe] $L] }
    }
    # table headings: a Treeview style's heading is <style>.Heading
    _borrow $p aqua Heading Treeview.Heading
    set hcfg [dict merge $rcfg [ttk::style theme settings aqua {ttk::style configure Heading}] \
                  [ttk::style theme settings aqua {ttk::style configure Treeview.Heading}]]
    ttk::style configure $p.Treeview.Heading {*}$hcfg
    ttk::style map $p.Treeview.Heading -background {} -foreground {}
    _roles $p
    ttk::style configure $p.TNotebook -padding {2 4 2 2}
    ttk::style configure $p.Muted.TLabel -foreground #5f6673
    ttk::style configure $p.Read.TLabel -foreground #374151
    ttk::style configure $p.Problem.TLabel -foreground #b3261e
    # aqua leaves the field colour to its default; VMD 2 sets a grey one
    foreach cls {TEntry TSpinbox TCombobox} {
        ttk::style configure $p.$cls -fieldbackground systemTextBackgroundColor
    }
    # aqua leaves -padding at the element's default (0); VMD 2's own (2 to
    # 5 px) would make every control larger than the native ones
    foreach cls {TButton Toolbutton TMenubutton TCheckbutton TRadiobutton TEntry TCombobox TSpinbox Treeview} {
        ttk::style configure $p.$cls -padding 0
    }
    ttk::style configure $p.TNotebook.Tab -padding {5 2}
    set S($prefix,listbox) {systemTextBackgroundColor systemTextColor systemSelectedTextBackgroundColor systemSelectedTextColor}
}

# Logical styles (Muted.TLabel …) as copies of their class in this look.
proc ::vmdkit::theme::_roles {p} {
    variable roles
    foreach {role base} $roles {
        set L [ttk::style layout $p.$base]
        if {[llength $L]} { ttk::style layout $p.$role $L }
        set cfg [ttk::style configure $p.$base]
        if {[llength $cfg]} { ttk::style configure $p.$role {*}$cfg }
        set mp [ttk::style map $p.$base]
        if {[llength $mp]} { ttk::style map $p.$role {*}$mp }
    }
    set L [ttk::style layout $p.TLabelframe.Label]
    if {[llength $L]} { ttk::style layout $p.Section.TLabelframe.Label $L }
    set cfg [ttk::style configure $p.TLabelframe.Label]
    if {[llength $cfg]} { ttk::style configure $p.Section.TLabelframe.Label {*}$cfg }
}

# The image element of the flat check box or radio button, at the size the
# text asks for (16, 20 or 24 px); 0 when the kit's images are not there.
# set: ui_ (the flat look's images) or ui_dark_ (the dark look's).
proc ::vmdkit::theme::_indicator {prefix p kind {set ui_}} {
    if {$kind eq "check"} { set el $p.Checkbutton.indicator } else { set el $p.Radiobutton.indicator }
    if {$el in [ttk::style element names]} { return 1 }
    set fs [::vmdkit::fonts::size $prefix]
    if {$fs <= 13} { set sz 16 } elseif {$fs <= 17} { set sz 20 } else { set sz 24 }
    foreach v {off on off_hover on_hover off_disabled on_disabled} {
        set img($v) [::vmdkit::icons::get vmdkit ${set}${kind}_$v $sz]
        if {$img($v) eq ""} { return 0 }
    }
    ttk::style element create $el image [list $img(off) \
        {disabled selected} $img(on_disabled) disabled $img(off_disabled) \
        {active selected} $img(on_hover) selected $img(on) active $img(off_hover)] \
        -sticky {} -padding {0 0 5 0}
    return 1
}

# Flat: clam's elements (colour options for everything) in the kit's
# colours, image check boxes and slim scrollbars, in any host theme.
proc ::vmdkit::theme::_define_flat {prefix p} {
    variable P
    _flat $prefix $p [array get P] ui_
}
# Dark: the flat look in the kit's dark colours, with its own check boxes.
proc ::vmdkit::theme::_define_dark {prefix p} {
    variable PD
    _flat $prefix $p [array get PD] ui_dark_
}
# The flat look's styles in a set of colours (name -> colour) and its
# check box images (icons named <images>check_on …).
proc ::vmdkit::theme::_flat {prefix p colours images} {
    variable classes; variable S
    array set c $colours
    set ok [expr {[_indicator $prefix $p check $images] && [_indicator $prefix $p radio $images]}]
    foreach cls $classes {
        if {[string match *.TScrollbar $cls]} continue
        _borrow $p clam $cls
    }
    # slim scrollbars: trough and thumb, no arrows
    foreach o {Vertical Horizontal} {
        set tr [lindex [_clone $p clam [list $o.Scrollbar.trough]] 0]
        set th [lindex [_clone $p clam [list $o.Scrollbar.thumb]] 0]
        if {$o eq "Vertical"} { set st ns } else { set st we }
        ttk::style layout $p.$o.TScrollbar [list $tr -sticky $st -children [list $th -expand 1 -sticky nswe]]
    }
    # Every state map below ends with a {} entry (all states), so that VMD's
    # own maps for the parent styles never apply.
    ttk::style configure $p.TFrame -background $c(bg)
    ttk::style configure $p.TLabel -background $c(bg) -foreground $c(ink)
    ttk::style map $p.TLabel -foreground [list disabled $c(disabled) {} $c(ink)] -background [list {} $c(bg)]
    foreach {cls pad} {TButton {10 3} TMenubutton {10 3}} {
        ttk::style configure $p.$cls -background $c(surface) -foreground $c(ink) -bordercolor $c(border2) \
            -lightcolor $c(surface) -darkcolor $c(surface) -relief raised -padding $pad -anchor center \
            -arrowcolor $c(arrow) -focuscolor $c(soft)
        ttk::style map $p.$cls \
            -background [list disabled $c(bg) pressed $c(pressed) active $c(hover) {} $c(surface)] \
            -lightcolor [list disabled $c(bg) pressed $c(pressed) active $c(hover) {} $c(surface)] \
            -darkcolor  [list disabled $c(bg) pressed $c(pressed) active $c(hover) {} $c(surface)] \
            -bordercolor [list disabled $c(border) focus $c(accent) {} $c(border2)] \
            -foreground [list disabled $c(disabled) {} $c(ink)] -relief [list {} raised]
    }
    ttk::style configure $p.TButton -width -8
    # (its text the look's ink: left out, it was the system's label colour,
    # black on macOS in light mode, unreadable on the dark look; until 0.10.0)
    ttk::style configure $p.Toolbutton -background $c(bg) -bordercolor $c(bg) -lightcolor $c(bg) \
        -darkcolor $c(bg) -relief flat -padding 2 -anchor center -focuscolor $c(bg) -foreground $c(ink)
    ttk::style map $p.Toolbutton \
        -foreground [list disabled $c(disabled) {} $c(ink)] \
        -background [list disabled $c(bg) selected $c(soft) pressed $c(pressed) active $c(hover) {} $c(bg)] \
        -lightcolor [list disabled $c(bg) selected $c(soft) pressed $c(pressed) active $c(hover) {} $c(bg)] \
        -darkcolor  [list disabled $c(bg) selected $c(soft) pressed $c(pressed) active $c(hover) {} $c(bg)] \
        -bordercolor [list disabled $c(bg) selected $c(selborder) pressed $c(border2) active $c(border) {} $c(bg)] \
        -relief [list disabled flat selected raised pressed raised active raised {} flat]
    foreach cls {TCheckbutton TRadiobutton} {
        ttk::style configure $p.$cls -background $c(bg) -foreground $c(ink) -padding {1 1} -focuscolor $c(bg)
        ttk::style map $p.$cls -background [list {} $c(bg)] -foreground [list disabled $c(disabled) {} $c(ink)]
        if {!$ok} { ttk::style configure $p.$cls -indicatorbackground $c(surface) -indicatorforeground $c(accent) }
    }
    foreach cls {TEntry TCombobox TSpinbox} {
        ttk::style configure $p.$cls -fieldbackground $c(surface) -background $c(surface) -foreground $c(ink) \
            -bordercolor $c(border2) -lightcolor $c(surface) -darkcolor $c(surface) -arrowcolor $c(arrow) \
            -insertcolor $c(ink) -selectbackground $c(soft) -selectforeground $c(ink) -padding {4 2}
        ttk::style map $p.$cls \
            -bordercolor [list focus $c(accent) {} $c(border2)] \
            -lightcolor [list focus $c(soft) {} $c(surface)] \
            -background [list pressed $c(pressed) active $c(hover) {} $c(surface)] \
            -fieldbackground [list disabled $c(bg) {} $c(surface)] \
            -foreground [list disabled $c(disabled) {} $c(ink)] \
            -arrowcolor [list disabled $c(disabled) {} $c(arrow)] \
            -selectbackground [list {} $c(soft)] -selectforeground [list {} $c(ink)]
    }
    ttk::style configure $p.TCombobox -arrowsize 11 -selectbackground $c(surface)
    ttk::style map $p.TCombobox -selectbackground [list {} $c(surface)]
    ttk::style configure $p.TSpinbox -arrowsize 9
    # a "raised" clam border in the background's colours would not show:
    # solid draws a 1 px line in the border colour
    ttk::style configure $p.TLabelframe -background $c(bg) -bordercolor $c(border) -lightcolor $c(bg) \
        -darkcolor $c(bg) -relief solid -borderwidth 1 -labeloutside 1 -labelmargins {0 0 0 4}
    ttk::style configure $p.TLabelframe.Label -background $c(bg) -foreground $c(ink)
    ttk::style configure $p.TNotebook -background $c(bg) -bordercolor $c(border) -lightcolor $c(bg) \
        -darkcolor $c(bg) -padding {2 4 2 2} -tabmargins {2 2 2 0}
    ttk::style configure $p.TNotebook.Tab -background $c(tab) -foreground $c(muted) -bordercolor $c(border) \
        -lightcolor $c(tab) -darkcolor $c(tab) -padding {8 3}
    ttk::style map $p.TNotebook.Tab \
        -background [list selected $c(bg) active $c(hover) {} $c(tab)] \
        -lightcolor [list selected $c(bg) active $c(hover) {} $c(tab)] \
        -foreground [list selected $c(ink) active $c(ink) {} $c(muted)] \
        -padding [list {} {8 3}]
    ttk::style configure $p.Treeview -background $c(surface) -fieldbackground $c(surface) -foreground $c(ink) \
        -bordercolor $c(border) -lightcolor $c(surface) -padding 0
    ttk::style map $p.Treeview -background [list selected $c(soft) {} $c(surface)] \
        -foreground [list selected $c(ink) disabled $c(disabled) {} $c(ink)] -bordercolor [list {} $c(border)]
    _borrow $p clam Heading Treeview.Heading
    ttk::style configure $p.Treeview.Heading -background $c(heading) -foreground $c(ink) -relief flat \
        -bordercolor $c(border) -lightcolor $c(heading) -darkcolor $c(heading) -padding {4 3}
    ttk::style map $p.Treeview.Heading -background [list pressed $c(pressed) active $c(hover) {} $c(heading)] \
        -foreground [list {} $c(ink)] -relief [list {} flat]
    foreach o {Vertical Horizontal} {
        ttk::style configure $p.$o.TScrollbar -troughcolor $c(surface) -background $c(thumb) \
            -bordercolor $c(thumb) -lightcolor $c(thumb) -darkcolor $c(thumb) -arrowsize 9 -gripcount 0
        ttk::style map $p.$o.TScrollbar \
            -background [list pressed $c(thumb2) active $c(thumb2) {} $c(thumb)] \
            -lightcolor [list pressed $c(thumb2) active $c(thumb2) {} $c(thumb)] \
            -darkcolor [list pressed $c(thumb2) active $c(thumb2) {} $c(thumb)] \
            -bordercolor [list pressed $c(thumb2) active $c(thumb2) {} $c(thumb)]
    }
    ttk::style configure $p.TSeparator -background $c(border)
    ttk::style configure $p.TPanedwindow -background $c(bg)
    # clam's layouts do not paint their background everywhere; under aqua
    # the window's own nested shade would show through. Every flat widget
    # paints the kit's first. (Not in TLabelframe.Label: the element fills
    # the whole widget, and the label part is drawn after the group box's
    # border, which it would erase.)
    set fill $p.bgfill
    if {$fill ni [ttk::style element names]} { ttk::style element create $fill from default background }
    foreach cls {TFrame TLabel TLabelframe TNotebook TPanedwindow TCheckbutton
                 TRadiobutton TButton Toolbutton TMenubutton TEntry TCombobox TSpinbox} {
        set L [ttk::style layout $p.$cls]
        if {[lindex $L 0] ne $fill} { ttk::style layout $p.$cls [concat [list $fill -sticky nswe] $L] }
    }
    _roles $p
    ttk::style configure $p.Muted.TLabel -foreground $c(muted)
    ttk::style map $p.Muted.TLabel -foreground [list {} $c(muted)]
    ttk::style configure $p.Read.TLabel -foreground $c(read)
    ttk::style map $p.Read.TLabel -foreground [list {} $c(read)]
    ttk::style configure $p.Problem.TLabel -foreground $c(problem)
    ttk::style map $p.Problem.TLabel -foreground [list {} $c(problem)]
    set S($prefix,listbox) [list $c(surface) $c(ink) $c(soft) $c(ink)]
}

#---------------------------------------------------------------------------
# Applying a look
#---------------------------------------------------------------------------

# The fonts and row height of the active look (after a text size change too).
proc ::vmdkit::theme::_fonts {prefix} {
    variable S
    if {$S($prefix,mode) eq ""} return
    set p $prefix[_letter $S($prefix,mode)]
    set f ${prefix}UI
    foreach cls {TButton TCheckbutton TRadiobutton TLabel TMenubutton TEntry TCombobox TSpinbox Toolbutton TNotebook.Tab} {
        ttk::style configure $p.$cls -font $f
    }
    ttk::style configure $p.TLabelframe.Label -font ${prefix}UIBold
    ttk::style configure $p.Section.TLabelframe.Label -font ${prefix}UIBold
    ttk::style configure $p.Treeview -font $f -rowheight [expr {[font metrics $f -linespace] + 6}]
    ttk::style configure $p.Treeview.Heading -font $f
    ttk::style configure $p.Title.TLabel -font ${prefix}UIHead
    ttk::style configure $p.Section.TLabel -font ${prefix}UIBold -padding {4 0 0 3}
    # frames that only hold other widgets and draw nothing themselves
    ttk::style layout $p.Holder.TFrame {null -sticky nswe}
    ttk::style configure $p.Muted.TLabel -font ${prefix}UISmall
    ttk::style configure $p.Read.TLabel -font ${prefix}UISmall
    ttk::style configure $p.Problem.TLabel -font ${prefix}UISmall
}
proc ::vmdkit::theme::_fonts_changed {prefix} {
    variable S
    if {![info exists S($prefix,choice)] || $S($prefix,mode) eq ""} return
    _fonts $prefix
}

# The option database for the plugin's windows: the drop-down lists of its
# comboboxes (Tk listboxes) in its colours and font.
proc ::vmdkit::theme::_options {prefix top} {
    variable S
    set name [lindex [split [string trimleft $top .] .] end]
    if {$name eq ""} return
    option add *$name*Listbox.font ${prefix}UI
    if {[llength $S($prefix,listbox)] != 4} return
    foreach opt {background foreground selectBackground selectForeground} v $S($prefix,listbox) {
        option add *$name*TCombobox*Listbox.$opt $v
    }
}

# <<ThemeChanged>> reaches every widget whenever any style setting changes,
# the plugin's own included: the look is made again only when the ttk theme
# itself was switched (by VMD or another plugin), or this would never stop.
proc ::vmdkit::theme::_rethemed {prefix} {
    variable S
    if {![info exists S($prefix,applied)] || [ttk::style theme use] eq $S($prefix,applied)} return
    after cancel [list ::vmdkit::theme::use $prefix]
    after idle [list ::vmdkit::theme::use $prefix]
}

# The logical style of a widget, whatever look it was given before.
proc ::vmdkit::theme::_role {prefix c cls} {
    set st [$c cget -style]
    regsub "^${prefix}\[HNFD\]\\." $st "" st
    if {$st ne ""} { return $st }
    switch -- $cls {
        TScrollbar {
            if {[$c cget -orient] eq "horizontal"} { return Horizontal.TScrollbar }
            return Vertical.TScrollbar
        }
        TProgressbar {
            if {[$c cget -orient] eq "vertical"} { return Vertical.TProgressbar }
            return Horizontal.TProgressbar
        }
        default { return $cls }
    }
}

# Give every widget under (and with) w the plugin's look and fonts.
proc ::vmdkit::theme::style_tree {prefix w} {
    set call "vmdkit theme style_tree"
    variable S
    _of $call $prefix
    if {![winfo exists $w]} { ::vmdkit::fail {THEME USAGE} $call "there is no window $w" }
    if {$S($prefix,mode) eq ""} { use $prefix }
    _tree $prefix $prefix[_letter $S($prefix,mode)] $w
    return $w
}
proc ::vmdkit::theme::_tree {prefix p w} {
    if {[winfo class $w] eq "Toplevel"} { catch {$w configure -background [bg $prefix]} }
    foreach c [winfo children $w] {
        set cls [winfo class $c]
        switch -- $cls {
            TLabel {
                # A ttk::label takes a -font from the option database when VMD
                # sets one (VMD 2 does), and that would override the style's.
                $c configure -style $p.[_role $prefix $c $cls] -font ""
            }
            TButton - TCheckbutton - TRadiobutton - TMenubutton - TLabelframe - TNotebook -
            TFrame - Treeview - TScrollbar - TSeparator - TPanedwindow - TProgressbar {
                $c configure -style $p.[_role $prefix $c $cls]
            }
            TEntry - TCombobox - TSpinbox {
                $c configure -style $p.[_role $prefix $c $cls] -font ${prefix}UI
            }
            Text - Listbox - Label - Button - Checkbutton - Radiobutton {
                set f [$c cget -font]
                if {[string match ${prefix}UI* $f] || $f eq "TkFixedFont"} {
                    # (fixed-width texts stay so: a script, a log)
                } elseif {[string match ${prefix}* $f]} {
                    $c configure -font [string map [list ${prefix}Small ${prefix}UISmall ${prefix}Text ${prefix}UI \
                        ${prefix}Bold ${prefix}UIBold ${prefix}Title ${prefix}UIHead] $f]
                } else {
                    $c configure -font ${prefix}UI
                }
            }
            Menu { if {[tk windowingsystem] ne "aqua"} { $c configure -font ${prefix}UI } }
            Toplevel { continue }
        }
        _tree $prefix $p $c
    }
}

package provide vmdkit::theme 1.9.0
