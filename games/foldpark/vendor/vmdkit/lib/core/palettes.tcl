# vmdkit::palettes — colour palettes for values: sequential (low to high),
# diverging (around a middle), cyclic (the ends meet: angles) and
# qualitative (distinct colours: series, states). A value from 0 to 1 takes
# its colour (at), a list of them is made at once (ramp), the k-th of n
# categories takes one (pick), an angle one around a cyclic palette
# (angle); a name ending in _r is the palette reversed. The palettes are
# DihedralView's 28 (its colormaps.tcl) and the kit's two series palettes.
# Those that are matplotlib's are its whole colour tables, so that a value
# takes the colour matplotlib gives it; the others as their sources have
# them (lib/core/palettes.txt, made by tests/tools/make_palettes.py, read
# as data when first needed). Plain Tcl: plots, the table view and VMD's
# colour scale use them alike. docs/modules/palettes.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9

namespace eval ::vmdkit::palettes {
    variable here [file dirname [file normalize [info script]]]
    # name -> {category title source kind colours}, in the file's order
    # (read when first needed)
    variable P {}
    variable order {}
    variable categories {sequential diverging cyclic qualitative}
    namespace export {[a-z]*}
    namespace ensemble create
}

# The palettes, read from lib/core/palettes.txt once: one a line, a list of
# six words (name category title source kind colours), never run.
proc ::vmdkit::palettes::_load {} {
    variable P; variable order; variable here; variable categories
    if {[llength $order]} return
    set f [file join $here palettes.txt]
    if {[catch {open $f r} ch]} { ::vmdkit::fail {PALETTES IO} "vmdkit palettes" "the kit's palettes cannot be read: $ch" }
    fconfigure $ch -encoding utf-8
    set text [read $ch]
    close $ch
    set n 0
    set got {}; set names {}
    foreach line [split $text \n] {
        incr n
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        if {![string is list $line] || [llength $line] != 6} {
            ::vmdkit::fail {PALETTES VALUE} "vmdkit palettes" "palettes.txt line $n is not a palette (name category title source kind colours)"
        }
        lassign $line name cat title source kind cols
        if {![regexp {^[a-z][a-z0-9]*$} $name] || $cat ni $categories || $kind ni {lut anchors} || [llength $cols] < 2} {
            ::vmdkit::fail {PALETTES VALUE} "vmdkit palettes" "palettes.txt line $n: \"$name\" is not a palette the kit can use"
        }
        foreach c $cols {
            if {![regexp {^#[0-9a-f]{6}$} $c]} { ::vmdkit::fail {PALETTES VALUE} "vmdkit palettes" "palettes.txt line $n: \"$c\" is not a colour #rrggbb" }
        }
        dict set got $name [list $cat $title $source $kind $cols]
        lappend names $name
    }
    set P $got
    set order $names
}
# {base reversed} of a name; an error naming the palettes for one the kit
# has not.
proc ::vmdkit::palettes::_resolve {call name} {
    variable P
    _load
    set rev 0
    set base $name
    if {[string match *_r $name]} { set rev 1; set base [string range $name 0 end-2] }
    if {![dict exists $P $base]} {
        ::vmdkit::fail {PALETTES USAGE} $call "there is no palette \"$name\" (vmdkit palettes names lists them; _r reverses one)"
    }
    list $base $rev
}
proc ::vmdkit::palettes::_colours {base rev} {
    variable P
    set c [lindex [dict get $P $base] 4]
    if {$rev} { return [lreverse $c] }
    return $c
}
proc ::vmdkit::palettes::_hex {r g b} { format #%02x%02x%02x $r $g $b }
proc ::vmdkit::palettes::_rgb {c} { scan $c #%2x%2x%2x r g b; list $r $g $b }

# The palettes' names (none reversed), in the kit's order; of one category.
proc ::vmdkit::palettes::names {{category ""}} {
    variable P; variable order; variable categories
    _load
    if {$category ne "" && $category ni $categories} {
        ::vmdkit::fail {PALETTES USAGE} "vmdkit palettes names" "a category is [join $categories {, }], not \"$category\""
    }
    lmap n $order { if {$category ne "" && [lindex [dict get $P $n] 0] ne $category} continue; set n }
}
# The categories, in their order.
proc ::vmdkit::palettes::categories {} {
    variable categories
    return $categories
}
# 1 when a name is a palette the kit has (reversed or not).
proc ::vmdkit::palettes::exists {name} {
    variable P
    _load
    if {[string match *_r $name]} { set name [string range $name 0 end-2] }
    dict exists $P $name
}
# What a palette is: {name base reversed category title source kind count}.
proc ::vmdkit::palettes::about {name} {
    variable P
    lassign [_resolve "vmdkit palettes about" $name] base rev
    lassign [dict get $P $base] cat title source kind cols
    if {$rev} { set title "$title, reversed" }
    dict create name $name base $base reversed $rev category $cat title $title source $source kind $kind count [llength $cols]
}
# A palette's colours, as the kit keeps them: a matplotlib palette's whole
# table, the others' own colours; reversed for _r.
proc ::vmdkit::palettes::colors {name} {
    lassign [_resolve "vmdkit palettes colors" $name] base rev
    _colours $base $rev
}

# The colour of a value t from 0 to 1 (below 0: the first colour; above 1:
# the last). A table (lut): the colour int(t * N), the last for t = 1, as
# matplotlib gives it; anchors: the colours on either side interpolated.
proc ::vmdkit::palettes::at {name t} {
    set call "vmdkit palettes at"
    lassign [_resolve $call $name] base rev
    if {![::vmdkit::num::isnum $t]} { ::vmdkit::fail {PALETTES VALUE} $call "t is a number from 0 to 1, not \"$t\"" }
    _at $base $rev [::vmdkit::num::dec $t]
}
proc ::vmdkit::palettes::_at {base rev t} {
    variable P
    set cols [_colours $base $rev]
    set n [llength $cols]
    if {[lindex [dict get $P $base] 3] eq "lut"} {
        # (matplotlib: x * N, N itself the last, clipped; truncated)
        set x [expr {$t * $n}]
        if {$x >= $n} { set x [expr {$n - 1}] }
        if {$x < 0} { set x 0 }
        return [lindex $cols [expr {int($x)}]]
    }
    if {$t <= 0} { return [lindex $cols 0] }
    if {$t >= 1} { return [lindex $cols end] }
    set u [expr {$t * ($n - 1)}]
    set k [expr {min(int($u), $n - 2)}]
    set f [expr {$u - $k}]
    lassign [_rgb [lindex $cols $k]] r0 g0 b0
    lassign [_rgb [lindex $cols [expr {$k + 1}]]] r1 g1 b1
    _hex [expr {int(round($r0 + ($r1 - $r0) * $f))}] [expr {int(round($g0 + ($g1 - $g0) * $f))}] [expr {int(round($b0 + ($b1 - $b0) * $f))}]
}
# n colours evenly from the palette's start (t = 0) to its end (t = 1),
# as numpy's linspace places them (one: the start). For a colour scale, a
# colour bar, a table of colours looked up by index.
proc ::vmdkit::palettes::ramp {name n} {
    set call "vmdkit palettes ramp"
    lassign [_resolve $call $name] base rev
    if {![string is integer -strict $n] || $n < 1 || $n > 65536} { ::vmdkit::fail {PALETTES USAGE} $call "n is a whole number, 1 to 65536, not \"$n\"" }
    if {$n == 1} { return [list [_at $base $rev 0.0]] }
    set out {}
    for {set i 0} {$i < $n} {incr i} { lappend out [_at $base $rev [expr {double($i) / ($n - 1)}]] }
    return $out
}
# The colour of the k-th of n categories (k from 0): a qualitative
# palette's colours in turn, a cyclic one around the circle, the others
# taken between 0.1 and 0.9, so that no category is white or black.
proc ::vmdkit::palettes::pick {name k {n 10}} {
    variable P
    set call "vmdkit palettes pick"
    lassign [_resolve $call $name] base rev
    foreach {w v} [list k $k n $n] {
        if {![string is integer -strict $v] || $v < 0} { ::vmdkit::fail {PALETTES USAGE} $call "$w is a whole number, 0 or more, not \"$v\"" }
    }
    set cat [lindex [dict get $P $base] 0]
    if {$cat eq "qualitative"} {
        set c [_colours $base $rev]
        return [lindex $c [expr {$k % [llength $c]}]]
    }
    if {$cat eq "cyclic"} { return [_at $base $rev [expr {double($k % max(1, $n)) / max(1, $n)}]] }
    if {$n <= 1} { return [_at $base $rev 0.5] }
    _at $base $rev [expr {0.1 + 0.8 * double($k % $n) / ($n - 1)}]
}
# The colour of an angle in degrees around a palette: −180 at its start,
# 0 in its middle, 180 back at its start (a cyclic palette meets itself
# there).
proc ::vmdkit::palettes::angle {name degrees} {
    set call "vmdkit palettes angle"
    lassign [_resolve $call $name] base rev
    if {![::vmdkit::num::isnum $degrees]} { ::vmdkit::fail {PALETTES VALUE} $call "the angle is a number of degrees, not \"$degrees\"" }
    set w [expr {fmod([::vmdkit::num::dec $degrees] + 180.0, 360.0)}]
    if {$w < 0} { set w [expr {$w + 360.0}] }
    _at $base $rev [expr {$w / 360.0}]
}
# A colour made lighter: f of the way to white (0: as it is, 1: white).
proc ::vmdkit::palettes::tint {colour f} {
    set call "vmdkit palettes tint"
    if {![regexp {^#[0-9a-fA-F]{6}$} $colour]} { ::vmdkit::fail {PALETTES VALUE} $call "a colour is #rrggbb, not \"$colour\"" }
    if {![::vmdkit::num::isnum $f] || [::vmdkit::num::dec $f] < 0 || [::vmdkit::num::dec $f] > 1} {
        ::vmdkit::fail {PALETTES VALUE} $call "f is a number from 0 to 1, not \"$f\""
    }
    set f [::vmdkit::num::dec $f]
    lassign [_rgb [string tolower $colour]] r g b
    _hex [expr {int($r + (255 - $r) * $f)}] [expr {int($g + (255 - $g) * $f)}] [expr {int($b + (255 - $b) * $f)}]
}
# A colour's red, green and blue from 0 to 1 (VMD's colour definitions).
proc ::vmdkit::palettes::rgb {colour} {
    if {![regexp {^#[0-9a-fA-F]{6}$} $colour]} { ::vmdkit::fail {PALETTES VALUE} "vmdkit palettes rgb" "a colour is #rrggbb, not \"$colour\"" }
    lmap v [_rgb [string tolower $colour]] { expr {$v / 255.0} }
}

package provide vmdkit::palettes 1.9.0
