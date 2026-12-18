# vmdkit::problems — a list of problems, each {level where message} (the
# kit's form, docs/conventions.md 10): a mark and a colour for its level
# (error, warning, note), where it is (in the plugin's words: -where), and
# what is wrong. A click on one, or Return on it, gives its where to the
# plugin (-command), which shows the place: a node, a parameter. An empty
# list says so. From the first VMDFlow's Problems view (gui_center.tcl) and
# Molywood Studio's. docs/modules/problems.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::ui 1.9
package require vmdkit::theme 1.9

namespace eval ::vmdkit::problems {
    # per list w: tree, prefix, command, where (a command prefix, or ""),
    # empty (the text of an empty list), items, recolour (after id)
    variable S
    array set S {}
    # the levels with a mark of their own; any other is shown as a note
    variable marks {error ● warning ▲ note ○}
    namespace export {[a-z]*}
    namespace ensemble create
}

# A problems list w (a new frame). -command: a command prefix given an
# item's where when the user clicks it or presses Return on it; -where: a
# command prefix given a where, returning its words (by default the where
# as it is); -empty: what an empty list says; -height: rows high; -prefix:
# the plugin whose look gives the colours. Returns w.
proc ::vmdkit::problems::make {w args} {
    set call "vmdkit problems make"
    variable S
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts PROBLEMS $call {-prefix "" -command "" -where "" -empty "No problems." -height 6} $args]
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    foreach k {-command -where} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {PROBLEMS USAGE} $call "$k is a command prefix" }
    }
    if {[catch {::vmdkit::num::whole [dict get $o -height] -min 1} h]} {
        ::vmdkit::fail {PROBLEMS USAGE} $call "-height is a whole number of 1 or more, not \"[dict get $o -height]\""
    }
    if {[winfo exists $w]} { ::vmdkit::fail {PROBLEMS USAGE} $call "$w is there already: a problems list is a new window" }
    ttk::frame $w
    set t [ttk::treeview $w.t -columns {mark where message} -displaycolumns {mark where message} -show headings \
        -selectmode browse -height $h]
    $t heading mark -text ""
    $t heading where -text "Where" -anchor w
    $t heading message -text "Problem" -anchor w
    $t column mark -width 28 -minwidth 28 -stretch 0 -anchor center
    $t column where -width 180 -stretch 0 -anchor w
    $t column message -width 380 -stretch 1 -anchor w
    ttk::scrollbar $w.v -orient vertical -command [list $t yview]
    $t configure -yscrollcommand [list $w.v set]
    pack $w.v -side right -fill y
    pack $t -side left -fill both -expand 1
    array set S [list $w,tree $t $w,prefix [dict get $o -prefix] $w,command [dict get $o -command] \
        $w,where [dict get $o -where] $w,empty [dict get $o -empty] $w,items {} $w,recolour ""]
    # (the user's acts, heard after the class has moved the selection, T-TK2)
    bindtags $t [list $t Treeview VmdkitProblems [winfo toplevel $t] all]
    bind VmdkitProblems <ButtonPress-1> {::vmdkit::problems::_clicked %W %x %y}
    bind VmdkitProblems <KeyPress-Return> {::vmdkit::problems::_chosen %W [%W focus]}
    bind VmdkitProblems <KeyPress-KP_Enter> {::vmdkit::problems::_chosen %W [%W focus]}
    bind $t <<ThemeChanged>> [list ::vmdkit::problems::_later $w]
    bind $w <Destroy> [list ::vmdkit::problems::_gone $w %W]
    _colour $w
    _fill $w
    return $w
}
proc ::vmdkit::problems::_of {call w} {
    variable S
    if {![info exists S($w,tree)]} { ::vmdkit::fail {PROBLEMS USAGE} $call "$w is not a problems list (vmdkit problems make)" }
}
proc ::vmdkit::problems::_gone {w W} {
    variable S
    if {$W ne $w} return
    if {[info exists S($w,recolour)]} { after cancel $S($w,recolour) }
    array unset S $w,*
}
# The levels' colours, from the plugin's look (read again when it changes).
proc ::vmdkit::problems::_later {w} {
    variable S
    if {![info exists S($w,tree)]} return
    after cancel $S($w,recolour)
    set S($w,recolour) [after idle [list ::vmdkit::problems::_colour $w]]
}
proc ::vmdkit::problems::_colour {w} {
    variable S
    if {![info exists S($w,tree)]} return
    set S($w,recolour) ""
    set t $S($w,tree)
    set c [::vmdkit::ui::_colours $S($w,prefix)]
    foreach {tag k} {error error warning warning note note empty muted} {
        if {[dict exists $c $k] && [$t tag configure $tag -foreground] ne [dict get $c $k]} {
            $t tag configure $tag -foreground [dict get $c $k]
        }
    }
}

# Show these problems, each {level where message}, in this order. Returns
# how many there are.
proc ::vmdkit::problems::show {w items} {
    set call "vmdkit problems show"
    variable S
    _of $call $w
    if {[catch {llength $items}]} { ::vmdkit::fail {PROBLEMS VALUE} $call "the problems are a list of {level where message}" }
    foreach it $items {
        if {[catch {llength $it} n] || $n != 3} {
            ::vmdkit::fail {PROBLEMS VALUE} $call "a problem is {level where message}, not \"$it\""
        }
    }
    set S($w,items) $items
    _fill $w
    llength $items
}
proc ::vmdkit::problems::_fill {w} {
    variable S; variable marks
    set t $S($w,tree)
    $t delete [$t children {}]
    set i 0
    foreach it $S($w,items) {
        lassign $it level where message
        set tag $level
        if {![dict exists $marks $level]} { set tag note }
        $t insert {} end -id p$i -values [list [dict get $marks $tag] [_where_text $w $where] $message] -tags $tag
        incr i
    }
    if {!$i} { $t insert {} end -id empty -values [list "" "" $S($w,empty)] -tags empty }
}
proc ::vmdkit::problems::_where_text {w where} {
    variable S
    if {![llength $S($w,where)]} { return $where }
    if {[catch {uplevel #0 [list {*}$S($w,where) $where]} text]} {
        ::vmdkit::log error "vmdkit problems: -where failed: $text"
        return $where
    }
    return $text
}
# The problems shown, as given.
proc ::vmdkit::problems::items {w} {
    variable S
    _of "vmdkit problems items" $w
    return $S($w,items)
}
# How many problems there are (of one level: error, warning, note …).
proc ::vmdkit::problems::count {w {level ""}} {
    variable S
    _of "vmdkit problems count" $w
    if {$level eq ""} { return [llength $S($w,items)] }
    set n 0
    foreach it $S($w,items) { if {[lindex $it 0] eq $level} { incr n } }
    return $n
}

# A problem chosen as a click or Return chooses it, for tests and scripts
# (since 0.9.0): its row chosen and shown, the command hearing its where.
# index: its place among the problems shown, from 0. Returns its where.
proc ::vmdkit::problems::choose {w index} {
    set call "vmdkit problems choose"
    variable S
    _of $call $w
    set n [llength $S($w,items)]
    if {![string is integer -strict $index] || $index < 0 || $index >= $n} {
        if {$n == 0} { set has "there are none" } else { set has "0 to [expr {$n - 1}]" }
        ::vmdkit::fail {PROBLEMS VALUE} $call "no problem $index ($has)"
    }
    set t $S($w,tree)
    $t selection set p$index
    $t focus p$index
    $t see p$index
    _chosen $t p$index
    lindex $S($w,items) $index 1
}
# A click on a problem (after the class chose it), or Return on one: the
# command hears its where.
proc ::vmdkit::problems::_clicked {t x y} {
    if {[$t identify region $x $y] ni {cell tree}} return
    _chosen $t [$t identify item $x $y]
}
proc ::vmdkit::problems::_chosen {t it} {
    variable S
    set w [winfo parent $t]
    if {![info exists S($w,tree)] || ![string match p* $it]} return
    set i [string range $it 1 end]
    if {![string is integer -strict $i] || $i >= [llength $S($w,items)]} return
    ::vmdkit::ui::_callback "vmdkit problems" $S($w,command) [lindex $S($w,items) $i 1]
}

package provide vmdkit::problems 1.9.0
