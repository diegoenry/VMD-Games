# vmdkit::maps — maps on a grid: OpenDX files read, their sites found. A
# map is a value per cell of a regular grid, as VMD's volmap writes it: the
# counts nx ny nz, the origin (the first cell's centre), a spacing along
# each axis, then the values with z changing fastest and x slowest. Only
# the cells at or above a level are kept (a map has millions of cells, its
# sites a few hundred); a site is a set of such cells joined by their
# faces. Files are read as data, line by line, never evaluated.
# From the first VMDFlow (Grid in grid.tcl), unchanged in its arithmetic.
# docs/modules/maps.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::maps {
    # cells at or above the level kept, at most
    variable most_cells 2000000
    namespace export {[a-z]*}
    namespace ensemble create
}

# Read an OpenDX map. -level: the cells kept are those at or above it (and
# above 0); "" (the default): half the largest value. -single: the cell
# size of an axis one cell across (VMD writes its spacing as 0 then). A
# dict: counts origin delta (one spacing per axis), name, cells (the
# number read), max, total (the sum of every value), level (the one used)
# and kept (cell index -> value, the index (ix * ny + iy) * nz + iz).
proc ::vmdkit::maps::read_dx {f args} {
    set call "vmdkit maps read_dx"
    variable most_cells
    set o [::vmdkit::opts MAPS $call {-level "" -single ""} $args]
    set level [dict get $o -level]; set single [dict get $o -single]
    foreach {k v} [list -level $level -single $single] {
        if {$v ne "" && ![::vmdkit::num::isnum $v]} { ::vmdkit::fail {MAPS USAGE} $call "$k is a number, not \"$v\"" }
    }
    if {$single ne ""} { set single [::vmdkit::num::dec $single] }
    set t [::vmdkit::files::target $f]
    if {[catch {open $t r} fh]} {
        if {![file exists $t]} { ::vmdkit::fail {MAPS IO} $call "there is no file $t" }
        ::vmdkit::fail {MAPS IO} $call "cannot read $t: $fh"
    }
    set name [file tail $t]
    try {
        set counts ""; set origin ""; set deltas {}; set items ""; set mapname ""
        # the header, to the data
        while {[gets $fh line] >= 0} {
            set line [string trim $line]
            if {$line eq "" || [string index $line 0] eq "#"} continue
            if {[regexp {^object\s+\S+\s+class\s+gridpositions\s+counts\s+(\d+)\s+(\d+)\s+(\d+)} $line -> a b c]} {
                set counts [list [_int $a] [_int $b] [_int $c]]
            } elseif {[regexp {^origin\s+(\S+)\s+(\S+)\s+(\S+)} $line -> a b c]} {
                set origin [_nums $call $name origin $a $b $c]
            } elseif {[regexp {^delta\s+(\S+)\s+(\S+)\s+(\S+)} $line -> a b c]} {
                lappend deltas [_nums $call $name delta $a $b $c]
            } elseif {[regexp {^object\s+\S+\s+class\s+array\s.*\sitems\s+(\d+)\s.*data follows} $line -> n]} {
                set items [_int $n]
                break
            }
        }
        if {$counts eq "" || $origin eq "" || [llength $deltas] != 3 || $items eq ""} {
            ::vmdkit::fail {MAPS VALUE} $call "$name is not an OpenDX map (no counts, origin, three deltas and data)"
        }
        lassign $counts nx ny nz
        set n [expr {$nx * $ny * $nz}]
        if {$n == 0 || $items != $n} { ::vmdkit::fail {MAPS VALUE} $call "$name: the grid has $nx × $ny × $nz cells but $items values" }
        # one spacing per axis: the grid's axes are x, y and z
        set delta {}
        foreach d $deltas axis {0 1 2} {
            foreach k {0 1 2} {
                if {$k != $axis && [lindex $d $k] != 0} { ::vmdkit::fail {MAPS VALUE} $call "$name: the grid's axes are not along x, y and z (a delta of [join $d { }])" }
            }
            set sp [lindex $d $axis]
            # (a grid one cell across: VMD writes its spacing as the side over
            # n − 1 cells, 0; -single, when given, is its cell size)
            if {$sp <= 0 && [lindex $counts $axis] == 1 && $single ne ""} { set sp $single }
            if {$sp <= 0} { ::vmdkit::fail {MAPS VALUE} $call "$name: a spacing of $sp along an axis" }
            lappend delta $sp
        }
        # the values: the cells at or above the level kept (with no level
        # yet, those at or above half the largest so far, thinned as it grows)
        set auto [expr {$level eq ""}]
        if {$auto} { set lvl 0.0 } else { set lvl [expr {double([::vmdkit::num::dec $level])}] }
        set kept [dict create]
        set i 0; set max ""; set total 0.0; set thin 1024
        while {$i < $n && [gets $fh line] >= 0} {
            # (the data end at the next statement; a value nan or inf is no end)
            if {[regexp {^\s*(attribute|object|component)\M} $line]} break
            # (a line of values is a list: a stray brace or quote is no value)
            if {![string is list $line]} { ::vmdkit::fail {MAPS VALUE} $call "$name has a line of values that is not one ([string range $line 0 40])" }
            # (a value written with leading zeros, or in hex: made decimal, or refused)
            if {[regexp {(?:^|\s)[-+]?0[0-9]|[xXbBoO_]} $line]} {
                set line [lmap v $line {
                    if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {MAPS VALUE} $call "$name has a value that is not a number (\"$v\")" }
                    ::vmdkit::num::dec $v
                }]
            }
            if {[catch {
                foreach v $line {
                    set total [expr {$total + $v}]
                    if {$max eq "" || $v > $max} {
                        set max $v
                        if {$auto} { set lvl [expr {$max / 2.0}] }
                    }
                    if {$v >= $lvl && $v > 0} { dict set kept $i $v }
                    incr i
                }
            } err]} {
                foreach v $line { if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {MAPS VALUE} $call "$name has a value that is not a number (\"$v\")" } }
                ::vmdkit::fail {MAPS VALUE} $call "$name: $err"
            }
            if {[dict size $kept] > $thin} {
                if {$auto} { _thin kept $lvl }
                if {[dict size $kept] > $most_cells} {
                    ::vmdkit::fail {MAPS VALUE} $call "more than $most_cells cells are at or above the level ([::vmdkit::num::fmt $lvl]): take a higher level"
                }
                set thin [expr {max($thin, 2 * [dict size $kept])}]
            }
        }
        while {[gets $fh line] >= 0} {
            if {[regexp {^\s*object\s+"([^"]*)"\s+class\s+field} $line -> nm]} { set mapname $nm; break }
        }
    } finally {
        close $fh
    }
    if {$i != $n} { ::vmdkit::fail {MAPS VALUE} $call "$name is cut short: $i of its $n values" }
    # a value that is not a number (nan, inf) reads as text: refused
    dict for {k v} $kept { if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {MAPS VALUE} $call "$name has a value that is not a number (\"$v\")" } }
    if {![::vmdkit::num::isnum $total]} { ::vmdkit::fail {MAPS VALUE} $call "$name has a value that is not a number" }
    if {$auto} {
        set lvl [expr {$max / 2.0}]
        _thin kept $lvl
    }
    dict create counts $counts origin $origin delta $delta name $mapname cells $n \
        max [expr {double($max)}] total $total level $lvl kept $kept
}

proc ::vmdkit::maps::_thin {var lvl} {
    upvar 1 $var kept
    set kept [dict filter $kept script {k v} { expr {$v >= $lvl} }]
}
proc ::vmdkit::maps::_int {s} { scan $s %d }
proc ::vmdkit::maps::_nums {call name what args} {
    foreach a $args { if {![::vmdkit::num::isnum $a]} { ::vmdkit::fail {MAPS VALUE} $call "$name: its $what is not three numbers ($args)" } }
    lmap a $args { expr {double([::vmdkit::num::dec $a])} }
}

# The sites of a map read_dx read: the cells kept, joined by their faces. A
# table {site x y z peak cells volume integral}, the highest peak first: x y
# z the centre of the site's cells weighted by their values, volume the
# cells' (Å³), integral the sum of value × a cell's volume.
proc ::vmdkit::maps::sites {map} {
    set call "vmdkit maps sites"
    foreach k {counts origin delta kept} {
        if {[catch {dict get $map $k}]} { ::vmdkit::fail {MAPS VALUE} $call "the map has no $k: give a map read_dx read" }
    }
    lassign [dict get $map counts] nx ny nz
    lassign [dict get $map origin] ox oy oz
    lassign [dict get $map delta] dx dy dz
    set cv [expr {$dx * $dy * $dz}]
    set nyz [expr {$ny * $nz}]
    set kept [dict get $map kept]
    set left $kept
    set out {}
    foreach seed [lsort -integer [dict keys $kept]] {
        if {![dict exists $left $seed]} continue
        # the cells joined to it, face by face
        set todo [list $seed]; dict unset left $seed
        set sum 0.0; set sx 0.0; set sy 0.0; set sz 0.0; set peak ""
        for {set h 0} {$h < [llength $todo]} {incr h} {
            set c [lindex $todo $h]
            set v [dict get $kept $c]
            set iz [expr {$c % $nz}]
            set iy [expr {($c / $nz) % $ny}]
            set ix [expr {$c / $nyz}]
            set sum [expr {$sum + $v}]
            set sx [expr {$sx + $v * $ix}]; set sy [expr {$sy + $v * $iy}]; set sz [expr {$sz + $v * $iz}]
            if {$peak eq "" || $v > $peak} { set peak $v }
            set nbs {}
            if {$iz > 0} { lappend nbs [expr {$c - 1}] }
            if {$iz < $nz - 1} { lappend nbs [expr {$c + 1}] }
            if {$iy > 0} { lappend nbs [expr {$c - $nz}] }
            if {$iy < $ny - 1} { lappend nbs [expr {$c + $nz}] }
            if {$ix > 0} { lappend nbs [expr {$c - $nyz}] }
            if {$ix < $nx - 1} { lappend nbs [expr {$c + $nyz}] }
            foreach nb $nbs {
                if {[dict exists $left $nb]} { dict unset left $nb; lappend todo $nb }
            }
        }
        lappend out [list $seed [expr {double($peak)}] [llength $todo] $sum \
            [expr {$ox + $dx * $sx / $sum}] [expr {$oy + $dy * $sy / $sum}] [expr {$oz + $dz * $sz / $sum}]]
    }
    # the highest peak first; then the larger integral, then the first cell
    set out [lsort -command ::vmdkit::maps::_by_peak $out]
    set cols {site x y z peak cells volume integral}
    set data [lrepeat [llength $cols] {}]
    set k 0
    foreach s $out {
        lassign $s seed peak cells sum x y z
        set i 0
        foreach v [list [incr k] $x $y $z $peak $cells [expr {$cells * $cv}] [expr {$sum * $cv}]] { lset data $i end+1 $v; incr i }
    }
    dict create kind table cols $cols data $data
}
proc ::vmdkit::maps::_by_peak {a b} {
    foreach i {1 3} {
        set x [lindex $a $i]; set y [lindex $b $i]
        if {$x > $y} { return -1 }
        if {$x < $y} { return 1 }
    }
    if {[lindex $a 0] < [lindex $b 0]} { return -1 }
    return 1
}

package provide vmdkit::maps 1.9.0
