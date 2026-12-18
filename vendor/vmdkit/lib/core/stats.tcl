# vmdkit::stats — statistics of tables: summaries (n, mean, sd, min, max,
# quantiles as numpy's), a summary row per system, histograms, running
# means, the Shannon entropy of columns per group, free-energy surfaces
# and their basins. Every command takes a table (vmdkit::table) and makes
# a new one; numbers are read through vmdkit::num (010 is ten); empty
# cells are left out where a column of numbers may have gaps.
# From the first VMDFlow (Table::stats, summary_row, quantile, smooth,
# histogram, fes, fes_summary, entropy, basins in table.tcl).
# docs/modules/stats.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9

namespace eval ::vmdkit::stats {
    # kcal/(mol K): R, for kT of free energies
    variable R 0.0019872043
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Helpers
#---------------------------------------------------------------------------

proc ::vmdkit::stats::_table {call t {what "the table"}} {
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {STATS VALUE} $call "$what is not a table" }
}
proc ::vmdkit::stats::_col {call t name} {
    set i [lsearch -exact [dict get $t cols] $name]
    if {$i < 0} { ::vmdkit::fail {STATS VALUE} $call "the table has no column \"$name\" (it has: [join [dict get $t cols] {, }])" }
    lindex [dict get $t data] $i
}
proc ::vmdkit::stats::_has {t name} { expr {$name in [dict get $t cols]} }
# A column's values, every one a number (made decimal).
proc ::vmdkit::stats::_numbers {call t c} {
    lmap v [_col $call $t $c] {
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\" is not numeric (\"$v\")" }
        ::vmdkit::num::dec $v
    }
}
proc ::vmdkit::stats::_whole {call name v min {max ""}} {
    if {$max eq ""} { set max 2147483647 }
    if {[catch {::vmdkit::num::whole $v -min $min -max $max} w]} {
        ::vmdkit::fail {STATS USAGE} $call "$name is a whole number from $min to $max, not \"$v\""
    }
    return $w
}
proc ::vmdkit::stats::_number {call name v} {
    if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS USAGE} $call "$name is a number, not \"$v\"" }
    ::vmdkit::num::dec $v
}
# A low and high end: each a number or "" (the data's).
proc ::vmdkit::stats::_ends {call name r} {
    if {[catch {llength $r} n] || $n != 2} { ::vmdkit::fail {STATS USAGE} $call "$name is {low high}, each a number or {} for the data's" }
    lmap v $r { if {[::vmdkit::num::blank $v]} { set v "" } else { _number $call $name $v } }
}
# The columns to summarise when none are named: every column of numbers
# (empty cells allowed) that does not name rows.
proc ::vmdkit::stats::_value_columns {t {skip ""}} {
    set out {}
    foreach c [dict get $t cols] d [dict get $t data] {
        if {[::vmdkit::table::is_id $c] || $c eq $skip || ![::vmdkit::table::_numbers_or_empty $d]} continue
        lappend out $c
    }
    return $out
}
proc ::vmdkit::stats::_new {cols data} { dict create kind table cols $cols data $data }
proc ::vmdkit::stats::_from_rows {cols rows} {
    set data [lrepeat [llength $cols] {}]
    foreach r $rows {
        set i 0
        foreach v $r { lset data $i end+1 $v; incr i }
    }
    _new $cols $data
}
proc ::vmdkit::stats::_iota {n} { set out {}; for {set i 0} {$i < $n} {incr i} { lappend out $i }; return $out }

#---------------------------------------------------------------------------
# Summaries
#---------------------------------------------------------------------------

# The p-quantile of numbers, linear between the closest ranks (numpy's
# quantile, R's type 7): at (n − 1) p of them sorted. -sorted 1: they are
# sorted already (ascending).
proc ::vmdkit::stats::quantile {values p args} {
    set call "vmdkit stats quantile"
    set o [::vmdkit::opts STATS $call {-sorted 0} $args]
    set p [_number $call "p" $p]
    if {$p < 0 || $p > 1} { ::vmdkit::fail {STATS USAGE} $call "p is from 0 to 1, not $p" }
    set vals [lmap v $values {
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS VALUE} $call "\"$v\" is not a number" }
        ::vmdkit::num::dec $v
    }]
    if {![string is boolean -strict [dict get $o -sorted]] || ![dict get $o -sorted]} { set vals [lsort -real $vals] }
    _quantile $vals $p
}
proc ::vmdkit::stats::_quantile {sorted p} {
    set n [llength $sorted]
    if {!$n} { return "" }
    set h [expr {($n - 1) * $p}]
    set i [expr {int(floor($h))}]
    set lo [lindex $sorted $i]
    if {$i >= $n - 1} { return [expr {double($lo)}] }
    set hi [lindex $sorted [expr {$i + 1}]]
    set f [expr {$h - $i}]
    # (two values more than 1.8e308 apart: their difference is no number)
    if {abs(double($hi) - double($lo)) == Inf} { return [expr {$lo * (1.0 - $f) + $hi * $f}] }
    expr {$lo + $f * ($hi - $lo)}
}

# n, mean, standard deviation (n − 1), minimum, maximum, median and the
# quantiles 0.25, 0.75, 0.9, 0.95 of columns: a row per column. -columns:
# none, every column of numbers but those naming rows (frame, resid …);
# empty cells are not counted. -by: per group of rows, the group first.
proc ::vmdkit::stats::summary {t args} {
    set call "vmdkit stats summary"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-columns {} -by "" -progress ""} $args]
    set cols [dict get $o -columns]; set by [dict get $o -by]
    foreach c $cols { _col $call $t $c }
    if {$by ne ""} { _col $call $t $by }
    _summary $call $t $cols $by [dict get $o -progress]
}
proc ::vmdkit::stats::_summary {call t cols by progress} {
    set names {column n mean sd min max median q25 q75 q90 q95}
    if {![llength $cols]} {
        set cols [_value_columns $t]
        if {![llength $cols]} { ::vmdkit::fail {STATS VALUE} $call "the table has no numeric column to summarise" }
    }
    if {$by ne ""} {
        set parts {}; set labels {}
        foreach {g idx} [::vmdkit::table::_groups $t $by] {
            lappend labels $g
            lappend parts [_summary $call [::vmdkit::table::_take $t $idx] $cols "" ""]
        }
        if {![llength $parts]} { return [_from_rows [list $by {*}$names] {}] }
        return [::vmdkit::table::_stack $call $by $labels $parts]
    }
    set rows {}
    set ci 0
    foreach c $cols {
        ::vmdkit::tick $progress [incr ci] [llength $cols]
        set vals {}
        foreach v [lindex [dict get $t data] [lsearch -exact [dict get $t cols] $c]] {
            if {[::vmdkit::num::blank $v]} continue
            if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\" is not numeric (\"$v\")" }
            # (decimal before any sum: a cell 010 made by hand is ten, not octal eight)
            lappend vals [::vmdkit::num::dec $v]
        }
        set n [llength $vals]
        if {!$n} { lappend rows [list $c 0 "" "" "" "" "" "" "" "" ""]; continue }
        # (values beyond 1e150 in units of the largest: their sums stay finite)
        set lo [::tcl::mathfunc::min {*}$vals]; set hi [::tcl::mathfunc::max {*}$vals]
        set u [expr {max(abs(double($lo)), abs(double($hi)))}]
        if {$u < 1e150} { set u 1.0 }
        set sum 0.0
        foreach v $vals { set sum [expr {$sum + $v / $u}] }
        set mean [expr {$sum / $n}]
        set ss 0.0
        foreach v $vals { set ss [expr {$ss + ($v / $u - $mean) ** 2}] }
        if {$n > 1} { set sd [expr {sqrt($ss / ($n - 1))}] } else { set sd 0.0 }
        if {$sd * $u > 1.7976931348623157e308} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\": its values spread too wide to summarise" }
        set sorted [lsort -real $vals]
        lappend rows [list $c $n [expr {$mean * $u}] [expr {$sd * $u}] $lo $hi \
            [_quantile $sorted 0.5] [_quantile $sorted 0.25] [_quantile $sorted 0.75] [_quantile $sorted 0.9] [_quantile $sorted 0.95]]
    }
    _from_rows $names $rows
}

# One row of statistics of a table (a row per system when the table has a
# column system), its columns put after those of -so_far (a summary made
# before). Returns a dict {table … note …}; the note says when the table
# has no system column but -so_far a row per system (the table pooled: its
# values on every row), else it is "".
#   -columns  the columns (none: every column of numbers but those naming rows)
#   -stats    any of rows (the rows counted), n (the values), mean, sd, min,
#             max, median, q25, q75, q90, q95, sum (default: mean)
#   -each     a column whose values each get their own columns
#   -prefix   the start of the new columns' names
# Names: prefix_column_stat (rows: prefix_rows); with -each, prefix_value,
# then _column when there are several columns, _stat when several
# statistics. A group with no values: rows, n and sum 0, the others empty.
proc ::vmdkit::stats::summary_row {t args} {
    set call "vmdkit stats summary_row"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-so_far "" -columns {} -stats mean -each "" -prefix ""} $args]
    set so_far [dict get $o -so_far]; set cols [dict get $o -columns]; set stats [dict get $o -stats]
    set each [dict get $o -each]; set prefix [dict get $o -prefix]
    if {$so_far ne ""} { _table $call $so_far "-so_far" }
    set known {rows n mean sd min max median q25 q75 q90 q95 sum}
    if {![llength $stats]} { ::vmdkit::fail {STATS USAGE} $call "no statistic asked (they are: [join $known {, }])" }
    foreach st $stats { if {$st ni $known} { ::vmdkit::fail {STATS USAGE} $call "\"$st\" is not a statistic (they are: [join $known {, }])" } }
    if {[llength [lsort -unique $stats]] != [llength $stats]} { ::vmdkit::fail {STATS USAGE} $call "a statistic is asked twice" }
    if {$each ne ""} { _col $call $t $each }
    foreach c $cols { _col $call $t $c }
    if {$each ne "" && $each in $cols} { ::vmdkit::fail {STATS USAGE} $call "\"$each\" is summarised and makes the groups (-each) too" }
    set percol [lmap st $stats { if {$st eq "rows"} continue; set st }]
    if {![llength $percol]} {
        set cols {}
    } elseif {![llength $cols]} {
        set cols [_value_columns $t $each]
        if {![llength $cols]} { ::vmdkit::fail {STATS VALUE} $call "the table has no numeric column to summarise (its rows are counted with the statistic rows)" }
    }
    # the groups: each value in the order it first comes (empty cells none)
    set values {}
    if {$each ne ""} {
        set seen [dict create]
        foreach v [_col $call $t $each] {
            if {[::vmdkit::num::blank $v] || [dict exists $seen $v]} continue
            dict set seen $v 1
            lappend values $v
        }
        if {![llength $values]} { ::vmdkit::fail {STATS VALUE} $call "\"$each\" has no values (every cell empty): nothing to make columns of" }
        set gs $values
    } else {
        set gs [list ""]
    }
    # the new columns: {name value column statistic}
    set new {}
    foreach g $gs {
        foreach st $stats {
            if {$st eq "rows"} { set cs [list ""] } else { set cs $cols }
            foreach c $cs {
                set parts {}
                if {$prefix ne ""} { lappend parts $prefix }
                if {$each ne ""} {
                    lappend parts $g
                    if {$c ne "" && [llength $cols] > 1} { lappend parts $c }
                    if {[llength $stats] > 1} { lappend parts $st }
                } else {
                    if {$c ne ""} { lappend parts $c }
                    lappend parts $st
                }
                lappend new [list [join $parts _] $g $c $st]
            }
        }
    }
    set names [lmap x $new { lindex $x 0 }]
    if {[llength [lsort -unique $names]] != [llength $names]} { ::vmdkit::fail {STATS VALUE} $call "two of the new columns would have one name: give the values other names (-prefix)" }
    set by ""
    if {[_has $t system]} { set by system }
    if {"system" in $names && ($by ne "" || ($so_far ne "" && [_has $so_far system]))} {
        ::vmdkit::fail {STATS VALUE} $call "a new column would be named system, the column of the systems: give the values other names (-prefix)"
    }
    set labels {}; set rows {}
    foreach {lab idx} [::vmdkit::table::_groups $t $by] {
        set ts [::vmdkit::table::_take $t $idx]
        set parts [dict create]
        foreach g $gs {
            set sub $ts
            if {$each ne ""} {
                set keep {}; set i 0
                foreach v [_col $call $ts $each] { if {$v eq $g} { lappend keep $i }; incr i }
                set sub [::vmdkit::table::_take $ts $keep]
            }
            # (the rows counted apart from the columns: a column may be named rows)
            set st [dict create count [::vmdkit::table::_nrows $sub] cols [dict create]]
            if {[llength $cols]} {
                foreach r [::vmdkit::table::_rows [_summary $call $sub $cols "" ""]] {
                    lassign $r c n mean sd min max median q25 q75 q90 q95
                    set sum 0
                    if {$n > 0} {
                        set sum 0.0
                        foreach v [_col $call $sub $c] { if {![::vmdkit::num::blank $v]} { set sum [expr {$sum + [::vmdkit::num::dec $v]}] } }
                    }
                    dict set st cols $c [dict create n $n mean $mean sd $sd min $min max $max median $median \
                        q25 $q25 q75 $q75 q90 $q90 q95 $q95 sum $sum]
                }
            }
            dict set parts $g $st
        }
        set row {}
        foreach x $new {
            lassign $x name g c stat
            if {$stat eq "rows"} {
                lappend row [dict get $parts $g count]
            } else {
                lappend row [dict get $parts $g cols $c $stat]
            }
        }
        lappend labels $lab
        lappend rows $row
    }
    if {$by ne ""} {
        set out [_from_rows [list system {*}$names] [lmap lab $labels r $rows { list $lab {*}$r }]]
    } else {
        set out [_from_rows $names $rows]
    }
    set note ""
    if {$so_far eq ""} { return [dict create table $out note $note] }
    # beside the summary so far: by system
    foreach c $names {
        if {[_has $so_far $c]} { ::vmdkit::fail {STATS VALUE} $call "the summary has a column \"$c\" already: start these names otherwise (-prefix)" }
    }
    if {[_has $so_far system]} {
        set sys [_col $call $so_far system]
        if {[llength [lsort -unique $sys]] != [llength $sys]} { ::vmdkit::fail {STATS VALUE} $call "the summary so far has two rows of one system: give a table summary_row made as -so_far" }
        if {$by eq ""} {
            # (a table pooled over the systems: its values on every row)
            set note "the table has no system column (made of every system's rows together): its values ([join $names {, }]) are on every row"
            set data [dict get $so_far data]
            foreach v [lindex $rows 0] { lappend data [lrepeat [llength $sys] $v] }
            return [dict create table [_new [concat [dict get $so_far cols] $names] $data] note $note]
        }
        # the systems of the summary so far, then any other of the table's
        set order $sys
        foreach lab $labels { if {$lab ni $order} { lappend order $lab } }
        set blank [lrepeat [expr {[llength [dict get $so_far cols]] - 1}] ""]
        set out_rows {}
        set had [::vmdkit::table::_rows $so_far]
        foreach lab $order {
            set i [lsearch -exact $sys $lab]
            if {$i < 0} { set left [concat [list $lab] $blank] } else { set left [lindex $had $i] }
            set j [lsearch -exact $labels $lab]
            if {$j >= 0} {
                set right [lindex $rows $j]
            } else {
                # (a system the table has no rows of: counts 0)
                set right [lmap x $new { if {[lindex $x 3] in {rows n sum}} { set z 0 } else { set z "" } }]
            }
            lappend out_rows [concat $left $right]
        }
        return [dict create table [_from_rows [concat [dict get $so_far cols] $names] $out_rows] note $note]
    }
    if {$by ne ""} { ::vmdkit::fail {STATS VALUE} $call "the summary so far is one row (no systems) and this table has a row per system: give summaries of the same systems" }
    if {[::vmdkit::table::_nrows $so_far] != 1} { ::vmdkit::fail {STATS VALUE} $call "the summary so far has [::vmdkit::table::_nrows $so_far] rows, not one: give a table summary_row made as -so_far" }
    dict create table [_new [concat [dict get $so_far cols] $names] [concat [dict get $so_far data] [lmap v [lindex $rows 0] { list $v }]]] note $note
}

#---------------------------------------------------------------------------
# Histograms and running means
#---------------------------------------------------------------------------

# Counts of the values of a column in -bins equal bins from -min to -max
# (the data's range when "", 30 bins by default): a table {bin count
# fraction}, bin the bin's centre, the top value in the last bin, values
# outside not counted. -by: per group of rows, on the same bins.
proc ::vmdkit::stats::histogram {t col args} {
    set call "vmdkit stats histogram"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-bins 30 -min "" -max "" -by ""} $args]
    set bins [_whole $call -bins [dict get $o -bins] 1 10000000]
    lassign [_ends $call "-min and -max" [list [dict get $o -min] [dict get $o -max]]] lo hi
    set vals [_numbers $call $t $col]
    if {![llength $vals]} { ::vmdkit::fail {STATS VALUE} $call "column \"$col\" has no values" }
    if {$lo eq ""} { set lo [::tcl::mathfunc::min {*}$vals] }
    if {$hi eq ""} { set hi [::tcl::mathfunc::max {*}$vals] }
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        set parts {}; set labels {}
        foreach {g idx} [::vmdkit::table::_groups $t $by] {
            lappend labels $g
            lappend parts [_histogram $call [lmap i $idx { lindex $vals $i }] $bins $lo $hi]
        }
        return [::vmdkit::table::_stack $call $by $labels $parts]
    }
    _histogram $call $vals $bins $lo $hi
}
proc ::vmdkit::stats::_histogram {call vals bins lo hi} {
    set lo [expr {double($lo)}]; set hi [expr {double($hi)}]
    if {$hi < $lo} { ::vmdkit::fail {STATS VALUE} $call "the histogram's high end ($hi) is below its low end ($lo)" }
    # (one value: a range of 1 centred on it)
    if {$hi == $lo} { set lo [expr {$lo - 0.5}]; set hi [expr {$lo + 1.0}] }
    set w [expr {($hi - $lo) / $bins}]
    if {$w == Inf || $w != $w} { ::vmdkit::fail {STATS VALUE} $call "the values span too wide a range to bin" }
    set counts [lrepeat $bins 0]
    foreach v $vals {
        if {$v < $lo || $v > $hi} continue
        set k [expr {min($bins - 1, int(($v - $lo) / $w))}]
        lset counts $k [expr {[lindex $counts $k] + 1}]
    }
    set n [llength $vals]
    set centres {}; set fr {}
    for {set k 0} {$k < $bins} {incr k} {
        lappend centres [expr {$lo + ($k + 0.5) * $w}]
        if {$n} { lappend fr [expr {double([lindex $counts $k]) / $n}] } else { lappend fr 0.0 }
    }
    _new {bin count fraction} [list $centres $counts $fr]
}

# A running mean of a column over a centred window of rows (-window, 11 by
# default; an even one made odd; at the ends, what there is), as a new
# column <col>_avg. -by: within each group (the window does not reach into
# another group's rows).
proc ::vmdkit::stats::smooth {t col args} {
    set call "vmdkit stats smooth"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-window 11 -by ""} $args]
    set window [_whole $call -window [dict get $o -window] 1]
    set vals [_numbers $call $t $col]
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        set out [lrepeat [llength $vals] 0.0]
        foreach {g idx} [::vmdkit::table::_groups $t $by] {
            set part [_smooth [lmap i $idx { lindex $vals $i }] $window]
            foreach i $idx v $part { lset out $i $v }
        }
    } else {
        set out [_smooth $vals $window]
    }
    ::vmdkit::table::_with_column $call $t ${col}_avg $out
}
proc ::vmdkit::stats::_smooth {vals window} {
    if {$window % 2 == 0} { incr window }
    set h [expr {$window / 2}]
    set n [llength $vals]
    # prefix sums of the values less their mean (large values stay
    # precise): each mean in constant time
    set m 0.0
    foreach v $vals { set m [expr {$m + $v}] }
    if {$n} { set m [expr {$m / $n}] }
    set pre [list 0.0]
    set s 0.0
    foreach v $vals { set s [expr {$s + ($v - $m)}]; lappend pre $s }
    set out {}
    for {set i 0} {$i < $n} {incr i} {
        set a [expr {max(0, $i - $h)}]; set b [expr {min($n - 1, $i + $h)}]
        lappend out [expr {$m + ([lindex $pre [expr {$b + 1}]] - [lindex $pre $a]) / ($b - $a + 1)}]
    }
    return $out
}

#---------------------------------------------------------------------------
# Entropy
#---------------------------------------------------------------------------

# The Shannon entropy (bits) of each column's values within each group of
# rows (-by: the column naming the groups, "" for the whole table; within
# each system too). The values go in -bins equal bins (36 by default):
# angles (degrees) around the circle, −180 to 180; other values over the
# column's range in the whole table, so that groups compare. 0 when every
# value falls in one bin, log2(bins) at most. Empty cells are left out (n
# counts the group's rows). -angles: auto (the columns named as angles:
# phi, psi, chi1 …), on (every column) or off. Columns: [system] by, the
# row-naming columns constant within every group (chain, resid …), n,
# <col>_entropy.
proc ::vmdkit::stats::entropy {t args} {
    set call "vmdkit stats entropy"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-columns {} -by "" -bins 36 -angles auto -progress ""} $args]
    set cols [dict get $o -columns]; set by [dict get $o -by]; set angles [dict get $o -angles]
    set progress [dict get $o -progress]
    set bins [_whole $call -bins [dict get $o -bins] 2]
    if {![::vmdkit::table::_nrows $t]} { ::vmdkit::fail {STATS VALUE} $call "the table has no rows" }
    if {$by ne ""} { _col $call $t $by }
    if {$angles ni {auto on off}} { ::vmdkit::fail {STATS USAGE} $call "-angles is auto, on or off, not \"$angles\"" }
    if {![llength $cols]} {
        set cols [_value_columns $t]
        if {![llength $cols]} { ::vmdkit::fail {STATS VALUE} $call "the table has no numeric column whose entropy to take" }
    }
    set data {}; set edges {}; set circ {}
    foreach c $cols {
        set vals [_col $call $t $c]
        foreach v $vals {
            if {![::vmdkit::num::isnum $v] && ![::vmdkit::num::blank $v]} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\" is not numeric (\"$v\")" }
        }
        set vals [lmap v $vals { if {[::vmdkit::num::blank $v]} { set v "" } else { expr {double([::vmdkit::num::dec $v])} } }]
        set nums [lmap v $vals { if {$v eq ""} continue; set v }]
        set ang [expr {$angles eq "on" || ($angles eq "auto" && [_is_angle $c])}]
        lappend data $vals; lappend circ $ang
        if {$ang} {
            foreach v $nums {
                if {$v < -360.0 || $v > 360.0} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\": [::vmdkit::num::fmt $v] is not an angle in degrees (−360 to 360): say -angles off" }
            }
            lappend edges {-180.0 360.0}
        } elseif {![llength $nums]} {
            lappend edges {0.0 1.0}
        } else {
            set lo [::tcl::mathfunc::min {*}$nums]; set hi [::tcl::mathfunc::max {*}$nums]
            set w [expr {$hi - $lo}]
            if {$w == Inf} { ::vmdkit::fail {STATS VALUE} $call "the values of \"$c\" span too wide a range to bin" }
            if {$w <= 0} { set w 1.0 }
            lappend edges [list $lo $w]
        }
    }
    # the groups, in the order they first appear
    set keycols {}
    if {[_has $t system]} { lappend keycols system }
    if {$by ne "" && $by ne "system"} { lappend keycols $by }
    set kv [lmap c $keycols { _col $call $t $c }]
    set groups [dict create]
    set n [::vmdkit::table::_nrows $t]
    for {set i 0} {$i < $n} {incr i} { dict lappend groups [lmap c $kv { lindex $c $i }] $i }
    # the row-naming columns that are one value in each group
    set carry {}
    foreach c [dict get $t cols] {
        if {$c in $keycols || $c in $cols || ![::vmdkit::table::is_id $c]} continue
        set v [_col $call $t $c]
        set one 1
        dict for {k idx} $groups {
            set a [lindex $v [lindex $idx 0]]
            foreach i $idx { if {[lindex $v $i] ne $a} { set one 0; break } }
            if {!$one} break
        }
        if {$one} { lappend carry $c }
    }
    set cv [lmap c $carry { _col $call $t $c }]
    set rows {}
    set gi 0; set ng [dict size $groups]
    dict for {k idx} $groups {
        if {[incr gi] % 50 == 0} { ::vmdkit::tick $progress $gi $ng }
        set row [concat $k [lmap c $cv { lindex $c [lindex $idx 0] }] [llength $idx]]
        foreach vals $data e $edges ang $circ {
            lassign $e lo w
            set cnt [dict create]
            set m 0
            foreach i $idx {
                set v [lindex $vals $i]
                if {$v eq ""} continue
                # (times bins, then divided: a value on a bin's edge in that bin, not the one below)
                set b [expr {int(floor(($v - $lo) * $bins / $w))}]
                if {$ang} { set b [expr {$b % $bins}] } else { set b [expr {min($bins - 1, max(0, $b))}] }
                dict incr cnt $b
                incr m
            }
            if {!$m} { lappend row ""; continue }
            set h 0.0
            dict for {b c} $cnt { set p [expr {double($c) / $m}]; set h [expr {$h - $p * log($p) / log(2.0)}] }
            lappend row $h
        }
        lappend rows $row
    }
    _from_rows [concat $keycols $carry n [lmap c $cols { set c ${c}_entropy }]] $rows
}

# Is a column, by its name, an angle in degrees? phi psi omega chi1 …
# dihedral angle, alone or as <name>_<suffix> or <prefix>_<name>.
proc ::vmdkit::stats::_is_angle {c} {
    regexp {^((.*_)?(phi|psi|omega|chi[1-9]|dihedral|angle)(_.*)?)$} $c
}

#---------------------------------------------------------------------------
# Free-energy surfaces
#---------------------------------------------------------------------------

# The free energy of the values of column x (and -y) from how often they
# occur: F = −kT ln(n / nmax) in kcal/mol at -temperature T (K, 300 by
# default), per bin of -bins equal bins on each axis (30 by default) over
# -xrange and -yrange ({low high}, each "" for the data's); bins never
# visited are left out. Columns: x [y] bin_x [bin_y] count probability
# free_energy, x and y named as the columns they come from (the bin's
# centre; a column named count, probability, free_energy, bin_x or bin_y
# gets _bin after it).
proc ::vmdkit::stats::fes {t x args} {
    set call "vmdkit stats fes"
    lindex [_fes $call $t $x $args 0] 0
}

# The rows of the table, each with the bin fes counts it in (bin_x, and
# bin_y with -y; empty outside the bins): the same options as fes. The
# table's own bin_x or bin_y, if any, is kept as bin_x_bin (bin_y_bin).
proc ::vmdkit::stats::fes_rows {t x args} {
    set call "vmdkit stats fes_rows"
    lindex [_fes $call $t $x $args 1] 1
}

proc ::vmdkit::stats::_fes {call t x argv rows} {
    variable R
    _table $call $t
    set o [::vmdkit::opts STATS $call {-y "" -bins 30 -temperature 300 -xrange {"" ""} -yrange {"" ""}} $argv]
    set y [dict get $o -y]
    set bins [_whole $call -bins [dict get $o -bins] 2 100000]
    set T [_number $call -temperature [dict get $o -temperature]]
    if {$T <= 0} { ::vmdkit::fail {STATS USAGE} $call "-temperature is above 0 K, not $T" }
    set kT [expr {$R * $T}]
    set axes [list $x [_ends $call -xrange [dict get $o -xrange]]]
    if {$y ne ""} { lappend axes $y [_ends $call -yrange [dict get $o -yrange]] }
    set cols {}; set edges {}
    foreach {c r} $axes {
        set vals [_numbers $call $t $c]
        if {![llength $vals]} { ::vmdkit::fail {STATS VALUE} $call "the table has no rows" }
        lassign $r lo hi
        if {$lo eq ""} { set lo [::tcl::mathfunc::min {*}$vals] }
        if {$hi eq ""} { set hi [::tcl::mathfunc::max {*}$vals] }
        set lo [expr {double($lo)}]; set hi [expr {double($hi)}]
        if {$hi < $lo} { ::vmdkit::fail {STATS VALUE} $call "the bins of \"$c\" end ($hi) below where they start ($lo)" }
        if {$hi == $lo} { set lo [expr {$lo - 0.5}]; set hi [expr {$lo + 1.0}] }
        set w [expr {($hi - $lo) / $bins}]
        if {$w == Inf || $w != $w} { ::vmdkit::fail {STATS VALUE} $call "the values of \"$c\" span too wide a range to bin" }
        lappend cols $vals; lappend edges [list $lo $hi $w]
    }
    set counts [dict create]
    set n [llength [lindex $cols 0]]
    set keys {}
    for {set i 0} {$i < $n} {incr i} {
        set key {}
        foreach vals $cols e $edges {
            lassign $e lo hi w
            set v [lindex $vals $i]
            if {$v < $lo || $v > $hi} { set key ""; break }
            lappend key [expr {min($bins - 1, int(($v - $lo) / $w))}]
        }
        if {$key ne ""} { dict incr counts $key }
        lappend keys $key
    }
    if {![dict size $counts]} { ::vmdkit::fail {STATS VALUE} $call "no value lies within the bins" }
    set cmax [::tcl::mathfunc::max {*}[dict values $counts]]
    set out {}
    foreach key [lsort -index 0 -integer [lsort -index end -integer [dict keys $counts]]] {
        set c [dict get $counts $key]
        set r {}
        foreach k $key e $edges { lassign $e lo hi w; lappend r [expr {$lo + ($k + 0.5) * $w}] }
        lappend r {*}$key $c [expr {double($c) / $n}] [expr {0.0 - $kT * log(double($c) / $cmax) + 0.0}]
        lappend out $r
    }
    set names [list $x]
    if {$y ne ""} { lappend names $y }
    set names [lmap c $names { if {$c in {count probability free_energy bin_x bin_y}} { set c ${c}_bin } else { set c } }]
    if {[llength $names] == 2 && [lindex $names 0] eq [lindex $names 1]} { lset names 1 [lindex $names 1]_2 }
    set ids [lrange {bin_x bin_y} 0 [expr {[llength $names] - 1}]]
    set binned ""
    if {$rows} {
        # (the input's own bin_x and bin_y, from an earlier surface or of its
        # own, kept: renamed with _bin, as the surface names its axes; since
        # 0.7.1, they were overwritten)
        set cols [dict get $t cols]
        foreach old {bin_x bin_y} {
            set i [lsearch -exact $cols $old]
            if {$i < 0} continue
            set new ${old}_bin
            set k 2
            while {$new in $cols} { set new ${old}_bin_$k; incr k }
            lset cols $i $new
        }
        set binned [dict replace $t cols $cols]
        foreach id $ids j {0 1} {
            if {$id eq ""} continue
            set binned [::vmdkit::table::_with_column $call $binned $id [lmap k $keys { if {$k eq ""} { set k "" } else { lindex $k $j } }]]
        }
    }
    list [_from_rows [concat $names $ids count probability free_energy] $out] $binned
}

# A free-energy surface's spread over its bins: a table {quantity value
# unit}: the entropy of the bins' populations, H = −Σ p log2 p over the
# bins visited (p the share of the rows binned), in bits; the bins visited;
# and 2^H, the number of equally populated bins with that entropy.
proc ::vmdkit::stats::fes_summary {surface} {
    set call "vmdkit stats fes_summary"
    _table $call $surface "the surface"
    set cs [_numbers $call $surface count]
    set tot 0.0
    foreach c $cs { set tot [expr {$tot + $c}] }
    if {$tot <= 0} { ::vmdkit::fail {STATS VALUE} $call "the surface counts no rows" }
    set h 0.0
    foreach c $cs {
        if {$c <= 0} continue
        set p [expr {$c / $tot}]
        set h [expr {$h - $p * log($p) / log(2.0)}]
    }
    _from_rows {quantity value unit} [list [list entropy $h bits] [list visited [llength $cs] bins] \
        [list states [expr {2.0 ** $h}] bins]]
}

# The basins of a free-energy surface (fes's table), by persistence: the
# bins are taken from the lowest free energy up; a bin with no lower
# neighbour taken yet (the 8 around it on a map, 2 on a profile) starts a
# basin, any other joins the basin of its lowest neighbour; where a bin
# touches two basins, the one whose minimum is higher (younger) is merged
# into the other when it lies less than -depth (kcal/mol, 0.5 by default)
# below that bin (a shallow dip, noise), or not at all below it (a plateau).
# A bin never visited counts as half a row (F = −kT ln(0.5 / cmax)): after
# the visited bins, the empty ones are taken nearest first, so that regions
# apart join across them only when lower than that. kT is the surface's
# own (from its counts and free energies). Basins are numbered from the
# lowest minimum. -rows: fes_rows' table, given back with each row's basin
# (0: outside the bins). Returns a dict: basins (per basin its minimum's
# place and free energy, its bins, its population: its share of the rows
# binned, and ΔG = −kT ln(P / Pmax)), bins (the surface with each bin's
# basin), rows ("" without -rows) and notes (for the log).
proc ::vmdkit::stats::basins {f args} {
    set call "vmdkit stats basins"
    _table $call $f "the surface"
    set o [::vmdkit::opts STATS $call {-depth 0.5 -rows "" -progress ""} $args]
    set depth [_number $call -depth [dict get $o -depth]]
    set rows [dict get $o -rows]; set progress [dict get $o -progress]
    if {$rows ne ""} { _table $call $rows "-rows" }
    foreach c {count free_energy bin_x} {
        if {![_has $f $c]} { ::vmdkit::fail {STATS VALUE} $call "the table has no column \"$c\": give a free-energy surface (its columns count, free_energy and bin_x, and bin_y for a map)" }
    }
    # (a surface per system is not one surface: each system's basins on its own)
    if {[_has $f system]} { ::vmdkit::fail {STATS VALUE} $call "the surface has a column system (a surface per system): find each system's basins on its own surface" }
    set axes [lmap c [dict get $f cols] { if {$c in {count probability free_energy bin_x bin_y basin}} continue; set c }]
    if {[llength $axes] < 1 || [llength $axes] > 2} {
        ::vmdkit::fail {STATS VALUE} $call "a free-energy surface has one or two axis columns, this table [llength $axes] ([join $axes {, }])"
    }
    set ids [lrange {bin_x bin_y} 0 [expr {[llength $axes] - 1}]]
    foreach c $ids { if {![_has $f $c]} { ::vmdkit::fail {STATS VALUE} $call "the table has no column \"$c\": give a free-energy surface (its columns count, free_energy and bin_x, and bin_y for a map)" } }
    if {$depth < 0} { ::vmdkit::fail {STATS USAGE} $call "-depth cannot be below 0" }
    set n [::vmdkit::table::_nrows $f]
    if {!$n} { ::vmdkit::fail {STATS VALUE} $call "the surface has no bins" }
    set F [lmap v [_numbers $call $f free_energy] { expr {double($v)} }]
    set C [lmap v [_numbers $call $f count] { expr {double($v)} }]
    set K [lmap c $ids { lmap v [_numbers $call $f $c] { expr {int($v)} } }]
    set notes {}
    # kT as the surface has it: F = −kT ln(c / cmax)
    set cmax [::tcl::mathfunc::max {*}$C]
    set kts {}
    foreach c $C fv $F { if {$c > 0 && $c < $cmax} { lappend kts [expr {$fv / log($cmax / $c)}] } }
    if {[llength $kts]} {
        set kT [expr {[::tcl::mathfunc::max {*}$kts] / 2.0 + [::tcl::mathfunc::min {*}$kts] / 2.0}]
    } else {
        variable R
        set kT [expr {$R * 300}]
        lappend notes "every bin as populated: kT taken at 300 K"
    }
    set Fc [expr {$kT * log(2.0 * $cmax)}]
    # the grid: the box of the visited bins
    set lo {}; set hi {}
    foreach ks $K { lappend lo [::tcl::mathfunc::min {*}$ks]; lappend hi [::tcl::mathfunc::max {*}$ks] }
    set steps {-1 1}
    if {[llength $axes] == 2} { set steps {{-1 -1} {-1 0} {-1 1} {0 -1} {0 1} {1 -1} {1 0} {1 1}} }
    set cellF [dict create]; set cellR [dict create]
    for {set r 0} {$r < $n} {incr r} {
        set k [lmap ks $K { lindex $ks $r }]
        if {[dict exists $cellR $k]} { ::vmdkit::fail {STATS VALUE} $call "two rows of the surface for one bin ([join $k {, }])" }
        dict set cellR $k $r; dict set cellF $k [lindex $F $r]
    }
    # the order: visited bins by free energy (ties as listed), then the empty
    # ones of the box, nearest first
    set order [lmap e [lsort -real -index 1 [lmap k [dict keys $cellF] { list $k [dict get $cellF $k] }]] { lindex $e 0 }]
    set seen [dict create]
    foreach k $order { dict set seen $k 1 }
    set queue $order
    for {set qi 0} {$qi < [llength $queue]} {incr qi} {
        foreach d $steps {
            set k2 [lmap a [lindex $queue $qi] b $d { expr {$a + $b} }]
            set in 1
            foreach a $k2 l $lo h $hi { if {$a < $l || $a > $h} { set in 0; break } }
            if {!$in || [dict exists $seen $k2]} continue
            dict set seen $k2 1
            dict set cellF $k2 $Fc
            lappend queue $k2
        }
    }
    # union-find: parent, and each root's minimum and when it began
    set par [dict create]; set rmin [dict create]; set rage [dict create]
    set done [dict create]
    set age 0
    set qi 0; set nq [llength $queue]
    foreach k $queue {
        if {[incr qi] % 2000 == 0} { ::vmdkit::tick $progress $qi $nq }
        set fk [dict get $cellF $k]
        set taken {}
        foreach d $steps {
            set k2 [lmap a $k b $d { expr {$a + $b} }]
            if {[dict exists $done $k2]} { lappend taken $k2 }
        }
        dict set done $k 1
        if {![llength $taken]} {
            dict set par $k $k; dict set rmin $k $fk; dict set rage $k [incr age]
            continue
        }
        set low ""
        foreach k2 $taken { if {$low eq "" || [dict get $cellF $k2] < [dict get $cellF $low]} { set low $k2 } }
        dict set par $k [_uf_find par $low]
        foreach k2 $taken {
            set a [_uf_find par $k]; set b [_uf_find par $k2]
            if {$a eq $b} continue
            # (the younger: the higher minimum; of two as low, the later)
            if {[dict get $rmin $a] < [dict get $rmin $b] ||
                ([dict get $rmin $a] == [dict get $rmin $b] && [dict get $rage $a] < [dict get $rage $b])} {
                set old $a; set young $b
            } else {
                set old $b; set young $a
            }
            set pers [expr {$fk - [dict get $rmin $young]}]
            if {$pers < $depth || $pers <= 1e-12 * max(1.0, abs($fk))} { dict set par $young $old }
        }
    }
    # each visited bin's basin, numbered from the lowest minimum
    set lab [lmap r [_iota $n] { _uf_find par [lmap ks $K { lindex $ks $r }] }]
    set roots [lsort -unique $lab]
    # (by minimum; of two as low, the earlier: lsort keeps the order of ties)
    set rorder [lsort -real -index 1 [lsort -integer -index 2 [lmap x $roots { list $x [dict get $rmin $x] [dict get $rage $x] }]]]
    set num [dict create]
    set i 0
    foreach e $rorder { dict set num [lindex $e 0] [incr i] }
    set tot 0.0
    foreach c $C { set tot [expr {$tot + $c}] }
    set pop [dict create]; set nbin [dict create]
    foreach r [_iota $n] l $lab {
        set b [dict get $num $l]
        if {[dict exists $pop $b]} { dict set pop $b [expr {[dict get $pop $b] + [lindex $C $r]}] } else { dict set pop $b [lindex $C $r] }
        dict incr nbin $b
    }
    set pmax [::tcl::mathfunc::max {*}[dict values $pop]]
    set brows {}
    set ones 0
    foreach e $rorder {
        set root [lindex $e 0]
        set b [dict get $num $root]
        set r [dict get $cellR $root]
        set row [list $b]
        foreach a $axes { lappend row [lindex [_col $call $f $a] $r] }
        set p [dict get $pop $b]
        lappend row [lindex $F $r] [dict get $nbin $b] [expr {$p / $tot}] [expr {0.0 - $kT * log($p / $pmax) + 0.0}]
        lappend brows $row
        if {[dict get $nbin $b] == 1} { incr ones }
    }
    if {$ones && [llength $rorder] > 1} {
        lappend notes "$ones of the basins are one bin each: a greater depth, or fewer bins, merges them"
    }
    set bins [::vmdkit::table::_with_column $call $f basin [lmap l $lab { dict get $num $l }]]
    set out [dict create basins [_from_rows [concat basin $axes free_energy bins population dg] $brows] bins $bins rows "" notes $notes]
    if {$rows ne ""} {
        foreach c $ids {
            if {![_has $rows $c]} { ::vmdkit::fail {STATS VALUE} $call "the rows have no column \"$c\": give the rows with the bin each was counted in (bin_x, and bin_y for a map)" }
        }
        set rv [lmap c $ids { _col $call $rows $c }]
        set m [::vmdkit::table::_nrows $rows]
        set rb {}
        for {set i 0} {$i < $m} {incr i} {
            set k {}
            foreach vals $rv {
                set v [lindex $vals $i]
                if {![::vmdkit::num::isnum $v]} { set k ""; break }
                lappend k [expr {int([::vmdkit::num::dec $v])}]
            }
            if {$k ne "" && [dict exists $cellR $k]} {
                lappend rb [dict get $num [lindex $lab [dict get $cellR $k]]]
            } else {
                lappend rb 0
            }
        }
        dict set out rows [::vmdkit::table::_with_column $call $rows basin $rb]
    }
    return $out
}
# The root of k's set (union-find), the path made short as it goes.
proc ::vmdkit::stats::_uf_find {parvar k} {
    upvar 1 $parvar par
    set r $k
    while {[dict get $par $r] ne $r} { set r [dict get $par $r] }
    while {[dict get $par $k] ne $r} { set nx [dict get $par $k]; dict set par $k $r; set k $nx }
    return $r
}

#---------------------------------------------------------------------------
# Kernel densities (since 1.2.0)
#---------------------------------------------------------------------------

# The kernel density of two columns on a grid, as scipy.stats.gaussian_kde
# gives it: a Gaussian kernel at each point, its covariance the points'
# (weighted, as numpy's cov with aweights) times the bandwidth factor
# squared, the full covariance (the kernel follows a correlation of the two
# columns); the density integrates to 1 over the plane. -bandwidth scott or
# silverman (scipy's factors; in two dimensions both are n_eff^(-1/6)) or
# the factor itself. -grid n points along each axis, from the low end to the
# high (numpy's linspace); -xrange, -yrange {lo hi}, each a number or {}:
# the data's range widened by 3 of the kernel's standard deviations along
# that axis (the widest of the groups'). -by: a density per group (each with
# its own bandwidth), on one grid. -weights: a column of weights (0 or
# more). A row with an empty cell is left out. -method exact sums every
# point's kernel where it is above exp(−32) of its peak (8 standard
# deviations: scipy's sum to 1e-13); binned spreads the points over the
# grid's nodes first (linear binning) and sums the nodes' kernels: its
# error is that of the binning (0.4 % of the peak at the default grid), and
# its time does not grow with the points; auto: binned when there are more
# than twice as many points as the nodes they fall on, exact otherwise
# (each group by its own count). Returns a
# table {x y density} (the columns named as given; with -by, its column
# first), a row per node, x then y.
proc ::vmdkit::stats::kde2d {t x y args} {
    set call "vmdkit stats kde2d"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-grid 100 -bandwidth scott -xrange {"" ""} -yrange {"" ""} -by "" -weights "" -method auto} $args]
    set G [_whole $call -grid [dict get $o -grid] 2 1000]
    set bw [dict get $o -bandwidth]
    if {$bw ni {scott silverman}} {
        if {![::vmdkit::num::isnum $bw] || [::vmdkit::num::dec $bw] <= 0} {
            ::vmdkit::fail {STATS USAGE} $call "-bandwidth is scott, silverman or a factor above 0, not \"$bw\""
        }
        set bw [::vmdkit::num::dec $bw]
    }
    set method [dict get $o -method]
    if {$method ni {auto exact binned}} { ::vmdkit::fail {STATS USAGE} $call "-method is auto, exact or binned, not \"$method\"" }
    set xr [_ends $call -xrange [dict get $o -xrange]]
    set yr [_ends $call -yrange [dict get $o -yrange]]
    set xc [_col $call $t $x]
    set yc [_col $call $t $y]
    if {$x eq $y} { ::vmdkit::fail {STATS VALUE} $call "a density of \"$x\" against itself has one dimension, not two: name two columns" }
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        if {$by eq $x || $by eq $y} { ::vmdkit::fail {STATS USAGE} $call "-by names a column other than the two the density is of" }
    }
    set wcol [dict get $o -weights]
    set wc {}
    if {$wcol ne ""} { set wc [_col $call $t $wcol] }
    # the rows used: x and y numbers, and the weight (a row with an empty cell left out)
    set use [dict create]
    set i 0
    foreach xv $xc yv $yc {
        set wv 1.0
        if {$wcol ne ""} { set wv [lindex $wc $i] }
        if {[::vmdkit::num::blank $xv] || [::vmdkit::num::blank $yv] || [::vmdkit::num::blank $wv]} { incr i; continue }
        foreach c [list $x $y $wcol] v [list $xv $yv $wv] {
            if {$c ne "" && ![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\" is not numeric (\"$v\")" }
        }
        set wv [::vmdkit::num::dec $wv]
        if {$wv < 0} { ::vmdkit::fail {STATS VALUE} $call "a weight is 0 or more, not $wv (column \"$wcol\")" }
        dict set use $i [list [::vmdkit::num::dec $xv] [::vmdkit::num::dec $yv] $wv]
        incr i
    }
    if {![dict size $use]} { ::vmdkit::fail {STATS VALUE} $call "no row has numbers in both \"$x\" and \"$y\"" }
    # the groups, each its points and its kernel
    set groups {}
    foreach {g idx} [::vmdkit::table::_groups $t $by] {
        set xs {}; set ys {}; set ws {}
        foreach r $idx {
            if {![dict exists $use $r]} continue
            lassign [dict get $use $r] xv yv wv
            lappend xs $xv; lappend ys $yv; lappend ws $wv
        }
        if {![llength $xs]} continue
        set what "the points"
        if {$by ne ""} { set what "the points of $by $g" }
        lappend groups $g [list $xs $ys $ws [_kde_kernel $call $xs $ys $ws $bw $what]]
    }
    # the grid: the data's range widened by 3 kernel standard deviations
    set ends {}
    foreach r [list $xr $yr] axis {0 1} key {h11 h22} name [list $x $y] {
        lassign $r lo hi
        set pad 0.0; set vmin Inf; set vmax -Inf
        foreach {g p} $groups {
            set vs [lindex $p $axis]
            set vmin [expr {min($vmin, [::tcl::mathfunc::min {*}$vs])}]
            set vmax [expr {max($vmax, [::tcl::mathfunc::max {*}$vs])}]
            set pad [expr {max($pad, 3.0 * sqrt([dict get [lindex $p 3] $key]))}]
        }
        if {$lo eq ""} { set lo [expr {$vmin - $pad}] }
        if {$hi eq ""} { set hi [expr {$vmax + $pad}] }
        set lo [expr {double($lo)}]; set hi [expr {double($hi)}]
        if {!($hi > $lo)} { ::vmdkit::fail {STATS VALUE} $call "the grid of \"$name\" ends ($hi) where it starts or below ($lo)" }
        lappend ends [list $lo $hi [expr {($hi - $lo) / ($G - 1)}]]
    }
    lassign $ends ex ey
    set parts {}; set labels {}
    foreach {g p} $groups {
        lassign $p xs ys ws k
        lappend labels $g
        lappend parts [_kde_grid $xs $ys $ws $k $ex $ey $G $method]
    }
    # the table: a row per node, x then y
    set xn $x; set yn $y
    if {$xn eq "density"} { set xn density_2 }
    if {$yn eq "density"} { set yn density_2 }
    if {$xn eq $yn} { set yn ${yn}_2 }
    set gx [_kde_nodes {*}$ex $G]; set gy [_kde_nodes {*}$ey $G]
    set colx {}; set coly {}
    foreach xv $gx { foreach yv $gy { lappend colx $xv; lappend coly $yv } }
    # (list, not concat: concat gives a number a text form, as large again)
    set tables [lmap d $parts {
        set flat {}
        foreach row $d { lappend flat {*}$row }
        _new [list $xn $yn density] [list $colx $coly $flat]
    }]
    if {$by eq ""} { return [lindex $tables 0] }
    set bn $by
    if {$bn in [list $xn $yn density]} { set bn ${by}_2 }
    ::vmdkit::table::_stack $call $bn $labels $tables
}

# A grid's nodes along one axis: numpy's linspace (the last node the high
# end itself).
proc ::vmdkit::stats::_kde_nodes {lo hi h G} {
    set out {}
    for {set j 0} {$j < $G - 1} {incr j} { lappend out [expr {$lo + $j * $h}] }
    lappend out $hi
}

# The kernel of points (weights ws): scipy's covariance and factor. A dict
# {h11 h12 h22 i11 i12 i22 norm}: the kernel's covariance, its inverse, and
# 1 / (2π √det) over the weights' sum.
proc ::vmdkit::stats::_kde_kernel {call xs ys ws bw what} {
    set sw 0.0
    foreach w $ws { set sw [expr {$sw + $w}] }
    if {!($sw > 0)} { ::vmdkit::fail {STATS VALUE} $call "$what weigh nothing (their weights sum to 0)" }
    set mx 0.0; set my 0.0; set s2 0.0
    foreach xv $xs yv $ys w $ws {
        set u [expr {$w / $sw}]
        set mx [expr {$mx + $u * $xv}]; set my [expr {$my + $u * $yv}]; set s2 [expr {$s2 + $u * $u}]
    }
    set sxx 0.0; set sxy 0.0; set syy 0.0
    foreach xv $xs yv $ys w $ws {
        set u [expr {$w / $sw}]
        set dx [expr {$xv - $mx}]; set dy [expr {$yv - $my}]
        set sxx [expr {$sxx + $u * $dx * $dx}]; set sxy [expr {$sxy + $u * $dx * $dy}]; set syy [expr {$syy + $u * $dy * $dy}]
    }
    # (numpy's cov with aweights: over 1 − Σu², u the weights summing to 1)
    set den [expr {1.0 - $s2}]
    if {!($den > 0)} { ::vmdkit::fail {STATS VALUE} $call "$what are one point (or one point weighs all): no spread to make a kernel of" }
    set sxx [expr {$sxx / $den}]; set sxy [expr {$sxy / $den}]; set syy [expr {$syy / $den}]
    set neff [expr {1.0 / $s2}]
    if {$bw in {scott silverman}} {
        # (scipy: scott n_eff^(-1/(d+4)); silverman (n_eff (d+2)/4)^(-1/(d+4)): the same for d = 2)
        set f [expr {pow($neff, -1.0 / 6.0)}]
    } else {
        set f $bw
    }
    set f2 [expr {$f * $f}]
    set h11 [expr {$f2 * $sxx}]; set h12 [expr {$f2 * $sxy}]; set h22 [expr {$f2 * $syy}]
    set det [expr {$h11 * $h22 - $h12 * $h12}]
    if {!($det > 1e-12 * $h11 * $h22) || !($h11 > 0) || !($h22 > 0)} {
        ::vmdkit::fail {STATS VALUE} $call "$what lie on a line (or are one point): no density in two dimensions"
    }
    dict create h11 $h11 h12 $h12 h22 $h22 i11 [expr {$h22 / $det}] i12 [expr {-$h12 / $det}] i22 [expr {$h11 / $det}] \
        norm [expr {1.0 / (2.0 * 3.141592653589793 * sqrt($det) * $sw)}]
}

# The density on a G × G grid (ex, ey: {lo hi step}): a list of G rows (x),
# each G values (y). exact: every point's kernel; binned: the points spread
# over the nodes (linear binning: a point's weight to the four nodes round
# it, by its distance), the nodes' kernels; points beyond the grid are
# summed as they are. auto: binned when there are more than twice as many
# points as the nodes (and points beyond) they come to.
proc ::vmdkit::stats::_kde_grid {xs ys ws k ex ey G method} {
    lassign $ex x0 x1 hx
    lassign $ey y0 y1 hy
    set px [lmap v $xs { expr {$v - $x0} }]; set py [lmap v $ys { expr {$v - $y0} }]; set pw $ws
    if {$method ne "exact"} {
        lassign [_kde_bin $px $py $pw $G $hx $hy] bx by bw
        if {$method eq "binned" || [llength $px] > 2 * [llength $bx]} { set px $bx; set py $by; set pw $bw }
    }
    set grid [_kde_scatter $px $py $pw $k $G $hx $hy]
    set norm [dict get $k norm]
    lmap row $grid { lmap v $row { expr {$v * $norm} } }
}

# Points (from the grid's corner) spread over the grid's nodes: {px py pw},
# a node with weight each, then each point beyond the grid as it is.
proc ::vmdkit::stats::_kde_bin {px py pw G hx hy} {
    set acc [lrepeat [expr {$G * $G}] 0.0]
    set ox {}; set oy {}; set ow {}
    foreach xv $px yv $py w $pw {
        set fx [expr {$xv / $hx}]; set fy [expr {$yv / $hy}]
        if {$fx < 0 || $fy < 0 || $fx > $G - 1 || $fy > $G - 1} {
            lappend ox $xv; lappend oy $yv; lappend ow $w
            continue
        }
        set j [expr {min($G - 2, int($fx))}]; set l [expr {min($G - 2, int($fy))}]
        set tx [expr {$fx - $j}]; set ty [expr {$fy - $l}]
        set i [expr {$j * $G + $l}]
        lset acc $i [expr {[lindex $acc $i] + $w * (1.0 - $tx) * (1.0 - $ty)}]
        incr i
        lset acc $i [expr {[lindex $acc $i] + $w * (1.0 - $tx) * $ty}]
        incr i [expr {$G - 1}]
        lset acc $i [expr {[lindex $acc $i] + $w * $tx * (1.0 - $ty)}]
        incr i
        lset acc $i [expr {[lindex $acc $i] + $w * $tx * $ty}]
    }
    set bx {}; set by {}; set bw {}
    set i 0
    for {set j 0} {$j < $G} {incr j} {
        for {set l 0} {$l < $G} {incr l} {
            set w [lindex $acc $i]
            if {$w > 0} { lappend bx [expr {$j * $hx}]; lappend by [expr {$l * $hy}]; lappend bw $w }
            incr i
        }
    }
    list [list {*}$bx {*}$ox] [list {*}$by {*}$oy] [list {*}$bw {*}$ow]
}

# Each point's kernel added to the nodes where it is above exp(−32) of its
# peak (8 standard deviations), the points' positions from the grid's
# corner; along each row of nodes the kernel by a recurrence (its next value
# the last times a ratio, the ratio times a constant: two products a node,
# not an exp; within 1e-14 of exp's).
proc ::vmdkit::stats::_kde_scatter {px py pw k G hx hy} {
    set a [dict get $k i11]; set b [dict get $k i12]; set c [dict get $k i22]
    set r2 64.0
    set grid [lrepeat $G [lrepeat $G 0.0]]
    set rx [expr {sqrt($r2 * [dict get $k h11])}]
    set s [expr {exp(-$c * $hy * $hy)}]
    foreach x $px y $py w $pw {
        set j0 [expr {max(0, int(ceil(($x - $rx) / $hx)))}]
        set j1 [expr {min($G - 1, int(floor(($x + $rx) / $hx)))}]
        for {set j $j0} {$j <= $j1} {incr j} {
            set dx [expr {$j * $hx - $x}]
            # the nodes of this row within the kernel's 8 standard deviations: c dy² + 2 b dx dy + a dx² < r2
            set D [expr {$b * $b * $dx * $dx - $c * ($a * $dx * $dx - $r2)}]
            if {$D <= 0} continue
            set sq [expr {sqrt($D)}]
            set k0 [expr {max(0, int(ceil(($y + (-$b * $dx - $sq) / $c) / $hy)))}]
            set k1 [expr {min($G - 1, int(floor(($y + (-$b * $dx + $sq) / $c) / $hy)))}]
            if {$k0 > $k1} continue
            set d [expr {$k0 * $hy - $y}]
            set e [expr {$w * exp(-0.5 * ($a * $dx * $dx + 2.0 * $b * $dx * $d + $c * $d * $d))}]
            set r [expr {exp(-0.5 * (2.0 * $b * $dx * $hy + $c * (2.0 * $d * $hy + $hy * $hy)))}]
            set row [lindex $grid $j]
            set new [lmap v [lrange $row $k0 $k1] {
                set out [expr {$v + $e}]
                set e [expr {$e * $r}]
                set r [expr {$r * $s}]
                set out
            }]
            lset grid $j [lreplace $row $k0 $k1 {*}$new]
        }
    }
    return $grid
}

#---------------------------------------------------------------------------
# Series: correlation, the error of a mean, blocks, compressibility (since 1.3.0)
#---------------------------------------------------------------------------
# From the user's MembraneView (lib/results.tcl: acf_of, block_se, the K_A
# of membrane), the arithmetic kept. The statistical inefficiency is that
# of Chodera, Swope, Pitera, Seok and Dill, J. Chem. Theory Comput. 3(1),
# 26-41 (2007), doi:10.1021/ct0502864, summed up to the first lag where the
# autocorrelation is no longer positive.

# A column's numbers, empty cells left out (a series with gaps: the values
# there are taken as equally spaced).
proc ::vmdkit::stats::_series {call t c} {
    set out {}
    foreach v [_col $call $t $c] {
        if {[::vmdkit::num::blank $v]} continue
        if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {STATS VALUE} $call "column \"$c\" is not numeric (\"$v\")" }
        lappend out [::vmdkit::num::dec $v]
    }
    return $out
}
proc ::vmdkit::stats::_mean {l} {
    set n [llength $l]
    if {!$n} { return "" }
    set s 0.0
    foreach v $l { set s [expr {$s + $v}] }
    expr {$s / $n}
}
# The standard deviation over n − ddof (0.0 for fewer than ddof + 1 values).
proc ::vmdkit::stats::_sd {l {ddof 1}} {
    set n [llength $l]
    if {$n <= $ddof} { return 0.0 }
    set m [_mean $l]
    set s 0.0
    foreach v $l { set s [expr {$s + ($v - $m) * ($v - $m)}] }
    expr {sqrt($s / ($n - $ddof))}
}
# The lags an autocorrelation is computed at: every one up to maxlag, or
# (thin) every one up to 200, then each about 3 % beyond the last.
proc ::vmdkit::stats::_lags {maxlag thin} {
    set lags {0}
    set k 1
    while {$k <= $maxlag} {
        lappend lags $k
        if {$thin && $k >= 200} { set k [expr {int(ceil($k * 1.03))}] } else { incr k }
    }
    return $lags
}
# The normalised autocorrelation of values v and what follows for their
# mean: a dict lags c g tau neff n mean sd se, or an error's words in why
# (fewer than 8 values; a constant series). curve 0: the lags only up to
# the first where C is no longer positive (what g needs).
proc ::vmdkit::stats::_acf {v maxlag thin curve} {
    set n [llength $v]
    if {$n < 8} { return [dict create why "an autocorrelation needs at least 8 values (this series has $n)" n $n] }
    set m [_mean $v]
    set d {}
    set var 0.0
    foreach x $v { set y [expr {$x - $m}]; lappend d $y; set var [expr {$var + $y * $y}] }
    set var [expr {$var / $n}]
    if {$var <= 1e-24 * max(1e-300, $m * $m) || $var <= 0} { return [dict create why "the series is constant: it has no autocorrelation" n $n mean $m] }
    if {$maxlag eq ""} { set maxlag [expr {$n / 2}] }
    set maxlag [expr {max(1, min($maxlag, $n - 2))}]
    set lags [_lags $maxlag $thin]
    set c {1.0}
    set used {0}
    foreach k [lrange $lags 1 end] {
        set ck [_lag_product $d $k]
        set ck [expr {$ck / (($n - $k) * $var)}]
        lappend c $ck; lappend used $k
        if {!$curve && $ck <= 0} break
    }
    # the sum over every lag, by trapezoids where the lags are apart (C taken
    # linear between two lags computed)
    set g 1.0
    set pk 0; set pw 1.0
    foreach k [lrange $used 1 end] ck [lrange $c 1 end] {
        if {$ck <= 0} break
        set w [expr {$ck * (1.0 - double($k) / $n)}]
        if {$k - $pk == 1} {
            set g [expr {$g + 2.0 * $w}]
        } else {
            set g [expr {$g + 2.0 * ($k - $pk) * 0.5 * ($w + $pw) - 2.0 * 0.5 * ($pw - $w)}]
        }
        set pk $k; set pw $w
    }
    set neff [expr {$n / $g}]
    set sdv [expr {sqrt($var * $n / ($n - 1.0))}]
    dict create why "" lags $used c $c g $g tau [expr {0.5 * ($g - 1.0)}] neff $neff n $n mean $m sd $sdv se [expr {$sdv / sqrt($neff)}]
}
# The sum of d[i] d[i + k] (a procedure of its own: T-PERF1).
proc ::vmdkit::stats::_lag_product {d k} {
    set s 0.0
    foreach a [lrange $d 0 end-$k] b [lrange $d $k end] { set s [expr {$s + $a * $b}] }
    return $s
}
# The standard error of a mean from nb blocks' means (a correlated series):
# their sd over sqrt(nb); a series of fewer than 2 nb values: its sd over
# sqrt(n) (0.0 for one value).
proc ::vmdkit::stats::_block_se {l nb} {
    set n [llength $l]
    if {$n < 2 * $nb} {
        if {$n > 1} { return [expr {[_sd $l] / sqrt($n)}] }
        return 0.0
    }
    set means {}
    foreach part [_block_parts $l $nb] { lappend means [_mean $part] }
    expr {[_sd $means] / sqrt($nb)}
}
# The nb parts of a list: part b from b n / nb to (b + 1) n / nb − 1
# (whole numbers), as MembraneView cuts them.
proc ::vmdkit::stats::_block_parts {l nb} {
    set n [llength $l]
    set out {}
    for {set b 0} {$b < $nb} {incr b} {
        lappend out [lrange $l [expr {$b * $n / $nb}] [expr {($b + 1) * $n / $nb - 1}]]
    }
    return $out
}
proc ::vmdkit::stats::_maxlag {call v} {
    if {$v eq ""} { return "" }
    _whole $call -maxlag $v 1
}
proc ::vmdkit::stats::_bool {call name v} {
    if {![string is boolean -strict $v]} { ::vmdkit::fail {STATS USAGE} $call "$name is 1 or 0, not \"$v\"" }
    expr {$v ? 1 : 0}
}
# -dt: "" or a number above 0 (the time between two rows).
proc ::vmdkit::stats::_dt {call v} {
    if {$v eq ""} { return "" }
    set v [_number $call -dt $v]
    if {$v <= 0} { ::vmdkit::fail {STATS USAGE} $call "-dt is a time above 0, not $v" }
    return $v
}
# Per group of rows (-by), the tables a command makes stacked, the group
# first: cmd is {proc call ...}, each group's rows put in as its second
# word (the table).
proc ::vmdkit::stats::_per_group {call t by cmd} {
    set parts {}; set labels {}
    foreach {g idx} [::vmdkit::table::_groups $t $by] {
        lappend labels $g
        lappend parts [{*}[linsert $cmd 2 [::vmdkit::table::_take $t $idx]]]
    }
    ::vmdkit::table::_stack $call $by $labels $parts
}

# The normalised autocorrelation C(k) of a column of equally spaced values
# (empty cells left out), at lags 0, 1, 2 … up to -maxlag (default half the
# series; at most n − 2), every lag up to 200 and then each about 3 % beyond
# the last (-thin 1, as MembraneView), or every lag (-thin 0). C(k) is the
# sum of the products of the deviations from the mean k rows apart over
# (n − k) times their variance (over n). Columns: lag acf, then time (lag ×
# -dt) when -dt is given; -by: per group, the group first. Errors: fewer
# than 8 values, a constant series (VALUE).
proc ::vmdkit::stats::acf {t col args} {
    set call "vmdkit stats acf"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-maxlag "" -thin 1 -dt "" -by ""} $args]
    set maxlag [_maxlag $call [dict get $o -maxlag]]
    set thin [_bool $call -thin [dict get $o -thin]]
    set dt [_dt $call [dict get $o -dt]]
    _col $call $t $col
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        return [_per_group $call $t $by [list ::vmdkit::stats::_acf_table $call $col $maxlag $thin $dt]]
    }
    _acf_table $call $t $col $maxlag $thin $dt
}
proc ::vmdkit::stats::_acf_table {call t col maxlag thin dt} {
    set r [_acf [_series $call $t $col] $maxlag $thin 1]
    if {[dict get $r why] ne ""} { ::vmdkit::fail {STATS VALUE} $call "column \"$col\": [dict get $r why]" }
    set cols {lag acf}
    set data [list [dict get $r lags] [dict get $r c]]
    if {$dt ne ""} { lappend cols time; lappend data [lmap k [dict get $r lags] { expr {$k * $dt} }] }
    _new $cols $data
}

# The error of each column's mean, its values correlated (empty cells left
# out): a row per column with n, mean, sd (n − 1), g (the statistical
# inefficiency: 1 + 2 Σ (1 − k/n) C(k) up to the first lag where C is no
# longer positive), tau ((g − 1)/2, in rows), neff (n/g), se (sd/√neff),
# blocks (-blocks, 5 by default) and se_blocks (the sd of the blocks' means
# over √blocks; sd/√n for fewer than 2 × blocks values), then tau_time
# (tau × -dt) when -dt is given. A column of fewer than 8 values, or
# constant, has g, tau, neff and se empty (se 0.0 when constant). -columns:
# none, every column of numbers but those naming rows. -maxlag, -thin: as
# acf. -by: per group, the group first.
proc ::vmdkit::stats::errors {t args} {
    set call "vmdkit stats errors"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-columns {} -by "" -blocks 5 -maxlag "" -thin 1 -dt ""} $args]
    set nb [_whole $call -blocks [dict get $o -blocks] 2 100000]
    set maxlag [_maxlag $call [dict get $o -maxlag]]
    set thin [_bool $call -thin [dict get $o -thin]]
    set dt [_dt $call [dict get $o -dt]]
    set cols [dict get $o -columns]
    foreach c $cols { _col $call $t $c }
    set by [dict get $o -by]
    if {![llength $cols]} {
        set cols [_value_columns $t $by]
        if {![llength $cols]} { ::vmdkit::fail {STATS VALUE} $call "the table has no numeric column" }
    }
    if {$by ne ""} {
        _col $call $t $by
        return [_per_group $call $t $by [list ::vmdkit::stats::_errors $call $cols $nb $maxlag $thin $dt]]
    }
    _errors $call $t $cols $nb $maxlag $thin $dt
}
proc ::vmdkit::stats::_errors {call t cols nb maxlag thin dt} {
    set names {column n mean sd g tau neff se blocks se_blocks}
    if {$dt ne ""} { lappend names tau_time }
    set rows {}
    foreach c $cols {
        set v [_series $call $t $c]
        set n [llength $v]
        set mean [_mean $v]
        set sd [_sd $v]
        if {!$n} { set sd "" }
        set seb ""
        if {$n} { set seb [_block_se $v $nb] }
        set r [_acf $v $maxlag $thin 0]
        if {[dict get $r why] eq ""} {
            set row [list $c $n $mean $sd [dict get $r g] [dict get $r tau] [dict get $r neff] [dict get $r se] $nb $seb]
            if {$dt ne ""} { lappend row [expr {[dict get $r tau] * $dt}] }
        } else {
            set se ""
            if {$n >= 8} { set se 0.0 }
            set row [list $c $n $mean $sd "" "" "" $se $nb $seb]
            if {$dt ne ""} { lappend row "" }
        }
        lappend rows $row
    }
    _from_rows $names $rows
}

# The means of a column's values (empty cells left out) in -blocks equal
# parts (5 by default), in order: part b holds values b n / blocks to
# (b + 1) n / blocks − 1 (whole numbers). Columns: block (1, 2 …), first and
# last (the values' places, from 0, among the column's numbers), n, mean;
# -by: per group, the group first. Errors: fewer values than blocks (VALUE).
proc ::vmdkit::stats::blocks {t col args} {
    set call "vmdkit stats blocks"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-blocks 5 -by ""} $args]
    set nb [_whole $call -blocks [dict get $o -blocks] 1 100000]
    _col $call $t $col
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        return [_per_group $call $t $by [list ::vmdkit::stats::_blocks $call $col $nb]]
    }
    _blocks $call $t $col $nb
}
proc ::vmdkit::stats::_blocks {call t col nb} {
    set v [_series $call $t $col]
    set n [llength $v]
    if {$n < $nb} { ::vmdkit::fail {STATS VALUE} $call "column \"$col\": $n values cannot make $nb blocks" }
    set rows {}
    for {set b 0} {$b < $nb} {incr b} {
        set a [expr {$b * $n / $nb}]; set e [expr {($b + 1) * $n / $nb - 1}]
        set part [lrange $v $a $e]
        lappend rows [list [expr {$b + 1}] $a $e [llength $part] [_mean $part]]
    }
    _from_rows {block first last n mean} $rows
}

# The area compressibility modulus of a membrane from its area's
# fluctuations: K_A = kB T ⟨A⟩ / σ²(A), the area a column in Å² (the box's
# in the membrane's plane), K_A in mN/m (kB 1.380649e-23 J/K exactly, the
# SI's; 1 J/Å² is 1e20 N/m). σ² over n − -ddof values (1 by default, as
# MembraneView; 0: the mean square deviation). Its error: the sd of the
# K_A of -blocks parts (5) over √(the parts with an area that varies).
# Columns: n mean sd ka ka_se. Fewer than 10 values, or an area that varies
# by less than 1e-6 of its mean (a box of constant area): ka and ka_se
# empty. -temperature in K (300). -by: per group, the group first.
proc ::vmdkit::stats::compressibility {t col args} {
    set call "vmdkit stats compressibility"
    _table $call $t
    set o [::vmdkit::opts STATS $call {-temperature 300 -ddof 1 -blocks 5 -by ""} $args]
    set T [_number $call -temperature [dict get $o -temperature]]
    if {$T <= 0} { ::vmdkit::fail {STATS USAGE} $call "-temperature is in K, above 0, not $T" }
    set ddof [_whole $call -ddof [dict get $o -ddof] 0 1]
    set nb [_whole $call -blocks [dict get $o -blocks] 2 100000]
    _col $call $t $col
    set by [dict get $o -by]
    if {$by ne ""} {
        _col $call $t $by
        return [_per_group $call $t $by [list ::vmdkit::stats::_compressibility $call $col $T $ddof $nb]]
    }
    _compressibility $call $t $col $T $ddof $nb
}
proc ::vmdkit::stats::_compressibility {call t col T ddof nb} {
    set kB 1.380649e-23
    set A [_series $call $t $col]
    set n [llength $A]
    set m [_mean $A]
    set s ""
    if {$n} { set s [_sd $A $ddof] }
    set ka ""; set kase ""
    if {$n >= 10 && $s > 1e-6 * abs($m)} {
        set ka [expr {$kB * $T * $m / ($s * $s) * 1e20 * 1000}]
        set ks {}
        foreach part [_block_parts $A $nb] {
            set sp [_sd $part $ddof]
            if {$sp > 0} { lappend ks [expr {$kB * $T * [_mean $part] / ($sp * $sp) * 1e20 * 1000}] }
        }
        if {[llength $ks] > 1} { set kase [expr {[_sd $ks] / sqrt([llength $ks])}] }
    }
    _from_rows {n mean sd ka ka_se} [list [list $n $m $s $ka $kase]]
}

package provide vmdkit::stats 1.9.0
