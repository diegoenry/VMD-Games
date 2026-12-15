# vmdkit::fonts — one family and one text size for a plugin's windows and
# plots. A plugin's fonts are named fonts with its prefix (MpUI, MpUIBold,
# MpUISmall, MpUIHead for the interface; MpSmall, MpText, MpBold, MpTitle,
# MpBig for plots and canvases), each a size away from the plugin's text
# size: one size, set once, resizes every widget that uses them. The
# styles made by vmdkit::theme use them, and follow a change. From the
# first VMDFlow's fonts.tcl (itself DihedralView's and Molywood Studio's).
# docs/modules/fonts.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::ui 1.9

namespace eval ::vmdkit::fonts {
    # the fonts' roles: role -> {offset from the text size, weight}
    variable roles {
        UI {0 normal} UIBold {0 bold} UISmall {-2 normal} UIHead {1 bold}
        Small {-2 normal} Text {-1 normal} Bold {-1 bold} Title {0 bold} Big {4 bold}
    }
    # prefix -> {family F size S}
    variable sets {}
    # listeners: token -> command prefix, given the prefix whose fonts changed
    variable listeners {}
    variable next 0
    set roles [dict create {*}$roles]
    namespace export {[a-z]*}
    namespace ensemble create
}

# Make a plugin's fonts (those already there are set again). -size is the
# text size in points, 8 to 24. Returns the fonts' names.
proc ::vmdkit::fonts::init {prefix args} {
    set call "vmdkit fonts init"
    variable sets; variable roles
    ::vmdkit::ui::_prefix $call $prefix
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FONTS $call {-family Helvetica -size 12} $args]
    set size [_size $call [dict get $o -size]]
    if {[string trim [dict get $o -family]] eq ""} { ::vmdkit::fail {FONTS USAGE} $call "-family is a font family, not empty" }
    foreach r [dict keys $roles] {
        if {"$prefix$r" ni [font names]} { font create $prefix$r }
    }
    dict set sets $prefix [dict create family [dict get $o -family] size $size]
    _set $prefix
    names $prefix
}
proc ::vmdkit::fonts::_size {call v} {
    if {[catch {::vmdkit::num::whole $v -min 8} n] || $n > 24} {
        ::vmdkit::fail {FONTS VALUE} $call "the text size is a whole number of points, 8 to 24, not \"$v\""
    }
    return $n
}
proc ::vmdkit::fonts::_set {prefix} {
    variable sets; variable roles
    set f [dict get $sets $prefix family]
    set s [dict get $sets $prefix size]
    dict for {r spec} $roles {
        lassign $spec off weight
        font configure $prefix$r -family $f -size [expr {max(7, $s + $off)}] -weight $weight
    }
}
proc ::vmdkit::fonts::_set_of {call prefix} {
    variable sets
    ::vmdkit::ui::_prefix $call $prefix
    if {![dict exists $sets $prefix]} { ::vmdkit::fail {FONTS STATE} $call "the fonts of $prefix are not made: vmdkit fonts init $prefix" }
    dict get $sets $prefix
}

# The text size of a plugin's fonts; given a size, set it: every font of
# the plugin follows, and so do the styles made with them (listeners hear
# it). Returns the size.
proc ::vmdkit::fonts::size {prefix args} {
    set call "vmdkit fonts size"
    variable sets
    set s [_set_of $call $prefix]
    if {[llength $args] > 1} { ::vmdkit::fail {FONTS USAGE} $call "give a size, or none" }
    if {![llength $args]} { return [dict get $s size] }
    set n [_size $call [lindex $args 0]]
    if {$n != [dict get $s size]} {
        dict set sets $prefix size $n
        _set $prefix
        _tell $prefix
    }
    return $n
}
# The family of a plugin's fonts; given one, set it.
proc ::vmdkit::fonts::family {prefix args} {
    set call "vmdkit fonts family"
    variable sets
    set s [_set_of $call $prefix]
    if {[llength $args] > 1} { ::vmdkit::fail {FONTS USAGE} $call "give a family, or none" }
    if {![llength $args]} { return [dict get $s family] }
    set f [lindex $args 0]
    if {[string trim $f] eq ""} { ::vmdkit::fail {FONTS USAGE} $call "a family is not empty" }
    if {$f ne [dict get $s family]} {
        dict set sets $prefix family $f
        _set $prefix
        _tell $prefix
    }
    return $f
}

# The name of a plugin's font of a role (UI, UIBold, UISmall, UIHead,
# Small, Text, Bold, Title, Big).
proc ::vmdkit::fonts::name {prefix role} {
    set call "vmdkit fonts name"
    variable roles
    _set_of $call $prefix
    if {![dict exists $roles $role]} { ::vmdkit::fail {FONTS USAGE} $call "a role is one of [join [dict keys $roles] {, }], not \"$role\"" }
    return $prefix$role
}
# Every font of a plugin, in the roles' order.
proc ::vmdkit::fonts::names {prefix} {
    variable roles
    _set_of "vmdkit fonts names" $prefix
    lmap r [dict keys $roles] { string cat $prefix $r }
}
# The roles: role -> {offset from the text size, weight}.
proc ::vmdkit::fonts::roles {} { variable roles; return $roles }
# The prefixes whose fonts are made.
proc ::vmdkit::fonts::prefixes {} { variable sets; lsort [dict keys $sets] }

# Listeners: a command prefix called with the prefix whose fonts changed.
proc ::vmdkit::fonts::listen {cmd} {
    variable listeners; variable next
    if {$cmd eq ""} { ::vmdkit::fail {FONTS USAGE} "vmdkit fonts listen" "give a command prefix" }
    set token fonts#[incr next]
    dict set listeners $token $cmd
    return $token
}
proc ::vmdkit::fonts::unlisten {token} {
    variable listeners
    dict unset listeners $token
    return
}
proc ::vmdkit::fonts::_tell {prefix} {
    variable listeners
    dict for {token cmd} $listeners {
        if {[catch {{*}$cmd $prefix} err]} { ::vmdkit::log warning "a listener of vmdkit fonts failed: $err" }
    }
}

package provide vmdkit::fonts 1.9.0
