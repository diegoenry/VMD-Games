# vmdkit::table — tables, the common currency of the kit: a value
# {kind table cols {name ...} data {column ...}}, one list of values per
# column, all as long. Every operation makes a new table and leaves its
# input as it was. Values stay as they are (text, or numbers computed);
# numbers are read through vmdkit::num (010 is ten, 0x1F text). Files are
# read as data, never evaluated, and written through vmdkit::files (whole
# or not at all, never over a user's file).
# From the first VMDFlow (Table in table.tcl and features.tcl: new …
# pivot, CSV and TSV), where its 182 checks were found.
# docs/modules/table.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::files 1.9

namespace eval ::vmdkit::table {
    # the columns that name a row rather than hold a value (statistics and
    # plots leave them out of their values)
    variable ids [list frame frame_a frame_b residue resid insertion index system cluster basin bin bin_x bin_y chain segname resname ss pull]
    # the largest file read (a table is held whole)
    variable max_bytes [expr {256 * 1024 * 1024}]
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# The value
#---------------------------------------------------------------------------

proc ::vmdkit::table::new {cols data} {
    _new "vmdkit table new" $cols $data
}

# A count and its noun, for messages: "1 value", "2 values" (plural: the
# noun's plural, when it is not the noun and an s).
proc ::vmdkit::table::_n {n noun {plural ""}} {
    if {$plural eq ""} { set plural ${noun}s }
    if {$n == 1} { return "1 $noun" }
    return "$n $plural"
}

proc ::vmdkit::table::_new {call cols data} {
    if {[catch {llength $cols} nc] || [catch {llength $data} nd]} {
        ::vmdkit::fail {TABLE VALUE} $call "the column names and the columns are lists"
    }
    if {$nc != $nd} { ::vmdkit::fail {TABLE VALUE} $call "a table needs one list of values per column ([_n $nc name], [_n $nd column])" }
    if {[llength [lsort -unique $cols]] != $nc} {
        set twice [lsort -unique [lmap c $cols { if {[llength [lsearch -all -exact $cols $c]] < 2} continue; set c }]]
        ::vmdkit::fail {TABLE VALUE} $call "a table's column names must differ ([::join $twice {, }] twice)"
    }
    if {"" in $cols} { ::vmdkit::fail {TABLE VALUE} $call "a column's name cannot be empty" }
    set n ""
    foreach c $data {
        if {[catch {llength $c} len]} { ::vmdkit::fail {TABLE VALUE} $call "a column is not a list" }
        if {$n eq ""} { set n $len } elseif {$len != $n} { ::vmdkit::fail {TABLE VALUE} $call "the columns of a table must have the same length" }
    }
    dict create kind table cols $cols data $data
}

# From rows: lists with one value per column.
proc ::vmdkit::table::from_rows {cols rows} {
    _from_rows "vmdkit table from_rows" $cols $rows
}

proc ::vmdkit::table::_from_rows {call cols rows} {
    if {[catch {llength $cols} nc]} { ::vmdkit::fail {TABLE VALUE} $call "the column names are a list" }
    set data [lrepeat $nc {}]
    set k 0
    foreach r $rows {
        incr k
        if {[catch {llength $r} len] || $len != $nc} {
            ::vmdkit::fail {TABLE VALUE} $call "row $k has [_n [llength $r] value] for [_n $nc column]"
        }
        set i 0
        foreach v $r { lset data $i end+1 $v; incr i }
    }
    _new $call $cols $data
}

proc ::vmdkit::table::is {v} {
    expr {[catch {dict get $v kind} k] == 0 && $k eq "table" && [dict exists $v cols] && [dict exists $v data]}
}

# "" when v is a table whose columns are all there, all as long; else what
# is wrong.
proc ::vmdkit::table::check {v} {
    if {![is $v]} { return "it is not a table" }
    set cols [dict get $v cols]; set data [dict get $v data]
    if {![string is list $cols] || ![string is list $data]} { return "its columns are not lists" }
    if {[llength $cols] != [llength $data]} { return "it names [llength $cols] columns but has [llength $data]" }
    if {[llength [lsort -unique $cols]] != [llength $cols]} { return "two of its columns have one name" }
    set n ""
    foreach c $data {
        if {![string is list $c]} { return "a column is not a list" }
        if {$n eq ""} { set n [llength $c] } elseif {[llength $c] != $n} { return "its columns are not all as long" }
    }
    return ""
}

# A table given to a command: refused when it is not one.
proc ::vmdkit::table::_table {call t {what "the table"}} {
    if {![is $t]} { ::vmdkit::fail {TABLE VALUE} $call "$what is not a table" }
}

proc ::vmdkit::table::columns {t} { _table "vmdkit table columns" $t; dict get $t cols }
proc ::vmdkit::table::ncols {t} { _table "vmdkit table ncols" $t; llength [dict get $t cols] }
proc ::vmdkit::table::nrows {t} { _table "vmdkit table nrows" $t; _nrows $t }
proc ::vmdkit::table::_nrows {t} {
    set d [dict get $t data]
    if {![llength $d]} { return 0 }
    llength [lindex $d 0]
}
proc ::vmdkit::table::has {t name} { _table "vmdkit table has" $t; expr {$name in [dict get $t cols]} }

proc ::vmdkit::table::column {t name} {
    _table "vmdkit table column" $t
    _col "vmdkit table column" $t $name
}

# A column's values, or an error naming the call and the columns there are.
proc ::vmdkit::table::_col {call t name} {
    set i [lsearch -exact [dict get $t cols] $name]
    if {$i < 0} { ::vmdkit::fail {TABLE VALUE} $call "the table has no column \"$name\" (it has: [::join [dict get $t cols] {, }])" }
    lindex [dict get $t data] $i
}

proc ::vmdkit::table::row {t i} {
    set call "vmdkit table row"
    _table $call $t
    set n [_nrows $t]
    if {[catch {::vmdkit::num::whole $i -min 0} i2] || $i2 >= $n} {
        ::vmdkit::fail {TABLE VALUE} $call "there is no row \"$i\" (the rows are 0 to [expr {$n - 1}])"
    }
    lmap c [dict get $t data] { lindex $c $i2 }
}

proc ::vmdkit::table::rows {t} {
    _table "vmdkit table rows" $t
    _rows $t
}
proc ::vmdkit::table::_rows {t} {
    set out {}
    set n [_nrows $t]
    set data [dict get $t data]
    for {set i 0} {$i < $n} {incr i} { lappend out [lmap c $data { lindex $c $i }] }
    return $out
}

# "5 rows × 3 columns".
proc ::vmdkit::table::describe {t} {
    _table "vmdkit table describe" $t
    set r [_nrows $t]; set c [llength [dict get $t cols]]
    set rs rows; set cs columns
    if {$r == 1} { set rs row }
    if {$c == 1} { set cs column }
    return "$r $rs × $c $cs"
}

# A table with one more column, or a column replaced.
proc ::vmdkit::table::with_column {t name values} {
    set call "vmdkit table with_column"
    _table $call $t
    _with_column $call $t $name $values
}
proc ::vmdkit::table::_with_column {call t name values} {
    if {[llength [dict get $t cols]] && [llength $values] != [_nrows $t]} {
        ::vmdkit::fail {TABLE VALUE} $call "the new column has [_n [llength $values] value] for [_n [_nrows $t] row]"
    }
    if {$name eq ""} { ::vmdkit::fail {TABLE VALUE} $call "a column's name cannot be empty" }
    set cols [dict get $t cols]; set data [dict get $t data]
    set i [lsearch -exact $cols $name]
    if {$i < 0} { lappend cols $name; lappend data $values } else { lset data $i $values }
    dict create kind table cols $cols data $data
}

# The rows at these indices, in this order.
proc ::vmdkit::table::take {t idx} {
    set call "vmdkit table take"
    _table $call $t
    set n [_nrows $t]
    set clean {}
    foreach i $idx {
        if {[catch {::vmdkit::num::whole $i -min 0} i2] || $i2 >= $n} {
            ::vmdkit::fail {TABLE VALUE} $call "there is no row \"$i\" (the rows are 0 to [expr {$n - 1}])"
        }
        lappend clean $i2
    }
    _take $t $clean
}
proc ::vmdkit::table::_take {t idx} {
    set data [lmap c [dict get $t data] { lmap i $idx { lindex $c $i } }]
    dict create kind table cols [dict get $t cols] data $data
}

# The rows whose column col holds value (as text), without that column (a
# system's rows of a table of several systems).
proc ::vmdkit::table::only {t col value} {
    set call "vmdkit table only"
    _table $call $t
    set idx {}
    set i 0
    foreach v [_col $call $t $col] { if {$v eq $value} { lappend idx $i }; incr i }
    set t [_take $t $idx]
    set k [lsearch -exact [dict get $t cols] $col]
    dict create kind table cols [lreplace [dict get $t cols] $k $k] data [lreplace [dict get $t data] $k $k]
}

# Tables of the same columns one after the other, a first column col naming
# where each row comes from (a table of several systems). A column col the
# tables have is replaced.
proc ::vmdkit::table::stack {col labels tables} {
    _stack "vmdkit table stack" $col $labels $tables
}
proc ::vmdkit::table::_stack {call col labels tables} {
    if {[llength $labels] != [llength $tables]} { ::vmdkit::fail {TABLE VALUE} $call "give one label per table ([llength $labels] labels, [llength $tables] tables)" }
    if {![llength $tables]} { ::vmdkit::fail {TABLE VALUE} $call "there are no tables to stack" }
    set cols ""; set data {}
    set names {}
    foreach lab $labels t $tables {
        _table $call $t "the table of $lab"
        if {$col in [dict get $t cols]} {
            set k [lsearch -exact [dict get $t cols] $col]
            set t [dict create kind table cols [lreplace [dict get $t cols] $k $k] data [lreplace [dict get $t data] $k $k]]
        }
        if {$cols eq ""} {
            set cols [dict get $t cols]
            set data [lrepeat [llength $cols] {}]
        } elseif {[dict get $t cols] ne $cols} {
            ::vmdkit::fail {TABLE VALUE} $call "the tables of $lab and [lindex $labels 0] have different columns"
        }
        lappend names {*}[lrepeat [_nrows $t] $lab]
        set i 0
        # (list, not concat: concat gives a number a text form, as large again)
        foreach c [dict get $t data] { lset data $i [list {*}[lindex $data $i] {*}$c]; incr i }
    }
    _new $call [list $col {*}$cols] [list $names {*}$data]
}

# The groups of rows of equal values (as text) in column by, in the order
# they first appear: {value {row ...} ...}; one group of every row, named "",
# when by is "".
proc ::vmdkit::table::groups {t by} {
    set call "vmdkit table groups"
    _table $call $t
    if {$by ne ""} { _col $call $t $by }
    _groups $t $by
}
proc ::vmdkit::table::_groups {t by} {
    set n [_nrows $t]
    if {$by eq ""} {
        set all {}
        for {set i 0} {$i < $n} {incr i} { lappend all $i }
        return [list "" $all]
    }
    set out [dict create]
    set i 0
    foreach v [lindex [dict get $t data] [lsearch -exact [dict get $t cols] $by]] { dict lappend out $v $i; incr i }
    return $out
}

# Is every value of the column a number (and is there one)? -empty 1:
# empty cells allowed among the numbers (a glycine's C-beta).
proc ::vmdkit::table::numeric {t name args} {
    set call "vmdkit table numeric"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-empty 0} $args]
    _flag $call -empty [dict get $o -empty]
    set vals [_col $call $t $name]
    if {[dict get $o -empty]} { return [_numbers_or_empty $vals] }
    _numbers $vals
}
proc ::vmdkit::table::_numbers {vals} {
    if {![llength $vals]} { return 0 }
    foreach v $vals { if {![::vmdkit::num::isnum $v]} { return 0 } }
    return 1
}
proc ::vmdkit::table::_numbers_or_empty {vals} {
    set any 0
    foreach v $vals {
        if {[::vmdkit::num::isnum $v]} { set any 1 } elseif {![::vmdkit::num::blank $v]} { return 0 }
    }
    return $any
}

# The columns of numbers (-empty 1: some cells perhaps empty), in order.
proc ::vmdkit::table::numeric_columns {t args} {
    set call "vmdkit table numeric_columns"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-empty 0} $args]
    _flag $call -empty [dict get $o -empty]
    set out {}
    foreach c [dict get $t cols] d [dict get $t data] {
        if {[dict get $o -empty]} { set ok [_numbers_or_empty $d] } else { set ok [_numbers $d] }
        # (names as they are: never through expr, where 01 is 1 and nan an error)
        if {$ok} { lappend out $c }
    }
    return $out
}

# Does a column, by its name, name rows rather than hold a value (frame,
# resid, chain …; resid_a, chain_d … too)?
proc ::vmdkit::table::is_id {col} {
    variable ids
    if {$col in $ids} { return 1 }
    regexp {^(resid|residue|insertion|chain|segname|resname|index|frame)_[a-z]$} $col
}

proc ::vmdkit::table::_flag {call name v} {
    if {![string is boolean -strict $v]} { ::vmdkit::fail {TABLE USAGE} $call "$name is 0 or 1, not \"$v\"" }
}

proc ::vmdkit::table::_iota {n} { set out {}; for {set i 0} {$i < $n} {incr i} { lappend out $i }; return $out }

#---------------------------------------------------------------------------
# Operations
#---------------------------------------------------------------------------

# Rows where column col compares as op with value (> >= < <= == !=):
# numbers as numbers, other values as text; -against column: value names
# another column, compared row by row (frame_a < frame_b).
proc ::vmdkit::table::filter {t col op value args} {
    set call "vmdkit table filter"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-against value} $args]
    set vals [_col $call $t $col]
    if {$op ni {> >= < <= == !=}} { ::vmdkit::fail {TABLE USAGE} $call "the comparison is >, >=, <, <=, == or !=, not \"$op\"" }
    if {[dict get $o -against] ni {value column}} { ::vmdkit::fail {TABLE USAGE} $call "-against is value or column, not \"[dict get $o -against]\"" }
    if {[dict get $o -against] eq "column"} {
        set keep {}
        set i 0
        foreach v $vals w [_col $call $t $value] {
            if {[_meets $v $op $w]} { lappend keep $i }
            incr i
        }
        return [_take $t $keep]
    }
    set vnum [::vmdkit::num::isnum $value]
    if {$vnum} { set value [::vmdkit::num::dec $value] }
    set keep {}
    set i 0
    foreach v $vals {
        if {$vnum && [::vmdkit::num::isnum $v]} {
            set v [::vmdkit::num::dec $v]
            set ok [expr "\$v $op \$value"]
        } elseif {$vnum} {
            # (a cell that is not a number meets no comparison with one, but !=)
            set ok [expr {$op eq "!="}]
        } else {
            set ok [_compare [string compare $v $value] $op]
        }
        if {$ok} { lappend keep $i }
        incr i
    }
    _take $t $keep
}
# Does cell v compare as op with cell w of another column? The same both
# ways round: two numbers as numbers, two texts as text; a number against a
# text, or an empty cell against one that is not, meets != only.
proc ::vmdkit::table::_meets {v op w} {
    set vn [::vmdkit::num::isnum $v]; set wn [::vmdkit::num::isnum $w]
    if {$vn && $wn} {
        set v [::vmdkit::num::dec $v]; set w [::vmdkit::num::dec $w]
        return [expr "\$v $op \$w"]
    }
    if {$vn || $wn || [::vmdkit::num::blank $v] != [::vmdkit::num::blank $w]} { return [expr {$op eq "!="}] }
    _compare [string compare $v $w] $op
}
proc ::vmdkit::table::_compare {c op} {
    switch -- $op {
        >  { expr {$c > 0} }  >= { expr {$c >= 0} }
        <  { expr {$c < 0} }  <= { expr {$c <= 0} }
        == { expr {$c == 0} } != { expr {$c != 0} }
    }
}

# Rows sorted by a column: numbers as numbers, the other values after them
# (in dictionary order); rows with equal values keep their order. -order
# ascending (the default) or descending; -keep n: the first n rows only.
proc ::vmdkit::table::sort {t col args} {
    set call "vmdkit table sort"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-order ascending -keep 0} $args]
    set vals [_col $call $t $col]
    set order [dict get $o -order]
    if {$order ni {ascending descending}} { ::vmdkit::fail {TABLE USAGE} $call "-order is ascending or descending, not \"$order\"" }
    if {[catch {::vmdkit::num::whole [dict get $o -keep] -min 0} keep]} {
        ::vmdkit::fail {TABLE USAGE} $call "-keep is a whole number of 0 or more, not \"[dict get $o -keep]\""
    }
    set idx [_order $vals $order]
    if {$keep > 0} { set idx [lrange $idx 0 [expr {$keep - 1}]] }
    _take $t $idx
}
# The rows' numbers in the order sort puts them (a table view sorts what
# it shows by them, the table left as it is; since 0.8.0).
proc ::vmdkit::table::order {t col args} {
    set call "vmdkit table order"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-order ascending} $args]
    set vals [_col $call $t $col]
    set order [dict get $o -order]
    if {$order ni {ascending descending}} { ::vmdkit::fail {TABLE USAGE} $call "-order is ascending or descending, not \"$order\"" }
    _order $vals $order
}
proc ::vmdkit::table::_order {vals order} {
    set nums {}; set others {}
    set i 0
    foreach v $vals {
        if {[::vmdkit::num::isnum $v]} { lappend nums [list [::vmdkit::num::dec $v] $i] } else { lappend others [list $v $i] }
        incr i
    }
    if {$order eq "descending"} { set how -decreasing } else { set how -increasing }
    concat [lmap x [lsort -index 0 -real $how $nums] { lindex $x 1 }] \
        [lmap x [lsort -index 0 -dictionary $how $others] { lindex $x 1 }]
}

# Rows of a and b with equal keys (as text), side by side, in a's order (the
# first row of b with a key); a column of b with a name a has gets _b after
# it. key: a column, or several (all equal). (Not named join: that would hide
# Tcl's join in this namespace, T-NS2.)
proc ::vmdkit::table::merge {a b key} {
    set call "vmdkit table merge"
    _table $call $a "the first table"
    _table $call $b "the second table"
    if {![llength $key]} { ::vmdkit::fail {TABLE USAGE} $call "give the column (or columns) to join on" }
    set ka [lmap c $key { _col $call $a $c }]; set kb [lmap c $key { _col $call $b $c }]
    set where [dict create]
    set nb [_nrows $b]
    for {set i 0} {$i < $nb} {incr i} {
        set k [lmap c $kb { lindex $c $i }]
        if {![dict exists $where $k]} { dict set where $k $i }
    }
    set ia {}; set ib {}
    set na [_nrows $a]
    for {set i 0} {$i < $na} {incr i} {
        set k [lmap c $ka { lindex $c $i }]
        if {[dict exists $where $k]} { lappend ia $i; lappend ib [dict get $where $k] }
    }
    set A [_take $a $ia]; set B [_take $b $ib]
    set cols [dict get $A cols]; set data [dict get $A data]
    foreach c [dict get $B cols] d [dict get $B data] {
        if {$c in $key} continue
        set name $c
        while {$name in $cols} { append name _b }
        lappend cols $name; lappend data $d
    }
    _new $call $cols $data
}

# One row per group of rows with equal values in the columns by, in the
# order the groups first appear: those columns, n (the rows in the group)
# and, unless -how is count, <how>_<column> of -column (mean, sum, min,
# max, median, or sd with n − 1). Empty cells are left out.
proc ::vmdkit::table::group {t by args} {
    set call "vmdkit table group"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-how count -column ""} $args]
    set how [dict get $o -how]; set col [dict get $o -column]
    if {![llength $by]} { ::vmdkit::fail {TABLE USAGE} $call "group rows by at least one column" }
    if {$how ni {mean sum min max median sd count}} {
        ::vmdkit::fail {TABLE USAGE} $call "-how is mean, sum, min, max, median, sd or count, not \"$how\""
    }
    set keys [lmap c $by { _col $call $t $c }]
    if {$how ne "count"} {
        if {$col eq ""} { ::vmdkit::fail {TABLE USAGE} $call "which column to combine? (-column, the $how of it)" }
        set vals [_col $call $t $col]
        foreach v $vals {
            if {![::vmdkit::num::isnum $v] && ![::vmdkit::num::blank $v]} {
                ::vmdkit::fail {TABLE VALUE} $call "column \"$col\" is not numeric (\"$v\")"
            }
        }
    }
    set order {}
    set groups [dict create]
    set n [_nrows $t]
    for {set i 0} {$i < $n} {incr i} {
        set k [lmap c $keys { lindex $c $i }]
        if {![dict exists $groups $k]} { lappend order $k; dict set groups $k {} }
        if {$how eq "count"} { dict lappend groups $k 0 } else { dict lappend groups $k [lindex $vals $i] }
    }
    set rows {}
    foreach k $order {
        set g [dict get $groups $k]
        set r [concat $k [llength $g]]
        if {$how ne "count"} {
            # (decimal before any sum: a cell 010 made by hand is ten)
            set g [lmap v $g { if {[::vmdkit::num::blank $v]} continue; ::vmdkit::num::dec $v }]
            if {![llength $g]} {
                lappend r ""
            } else {
                set sum 0.0
                foreach v $g { set sum [expr {$sum + $v}] }
                set m [expr {$sum / [llength $g]}]
                switch -- $how {
                    mean { lappend r $m }
                    sum  { lappend r $sum }
                    min  { lappend r [::tcl::mathfunc::min {*}$g] }
                    max  { lappend r [::tcl::mathfunc::max {*}$g] }
                    median { lappend r [_median $g] }
                    sd   {
                        set ss 0.0
                        foreach v $g { set ss [expr {$ss + ($v - $m) ** 2}] }
                        if {[llength $g] > 1} { lappend r [expr {sqrt($ss / ([llength $g] - 1))}] } else { lappend r 0.0 }
                    }
                }
            }
        }
        lappend rows $r
    }
    set cols [concat $by n]
    if {$how ne "count"} { lappend cols ${how}_$col }
    _from_rows $call $cols $rows
}
# The median of numbers (linear between the two middle ones).
proc ::vmdkit::table::_median {g} {
    set s [lsort -real $g]
    set n [llength $s]
    set h [expr {($n - 1) * 0.5}]
    set i [expr {int(floor($h))}]
    set lo [lindex $s $i]
    if {$i >= $n - 1} { return [expr {double($lo)}] }
    set hi [lindex $s [expr {$i + 1}]]
    set f [expr {$h - $i}]
    if {abs(double($hi) - double($lo)) == Inf} { return [expr {$lo * (1.0 - $f) + $hi * $f}] }
    expr {$lo + $f * ($hi - $lo)}
}

# Some columns, in the order given (-keep; all when empty), some renamed
# (-rename {old new ...}: each old name as the table had it, so {a b b a}
# swaps them).
proc ::vmdkit::table::choose {t args} {
    set call "vmdkit table choose"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-keep {} -rename {}} $args]
    set keep [dict get $o -keep]; set rename [dict get $o -rename]
    if {[llength $keep]} {
        set data {}
        foreach c $keep { lappend data [_col $call $t $c] }
        set t [_new $call $keep $data]
    }
    if {[llength $rename] % 2} { ::vmdkit::fail {TABLE USAGE} $call "-rename takes pairs of names: old new ..." }
    set was [dict get $t cols]
    set cols $was
    foreach {old new} $rename {
        set i [lsearch -exact $was $old]
        if {$i < 0} { ::vmdkit::fail {TABLE VALUE} $call "the table has no column \"$old\" to rename (it has: [::join $was {, }])" }
        if {$new eq ""} { ::vmdkit::fail {TABLE VALUE} $call "a column's new name cannot be empty" }
        lset cols $i $new
    }
    if {[llength [lsort -unique $cols]] != [llength $cols]} {
        ::vmdkit::fail {TABLE VALUE} $call "after renaming, two columns have one name ([::join $cols {, }])"
    }
    _new $call $cols [dict get $t data]
}

# A new column: column a combined with b (another column, or a number) by
# op: + - * / min max ^ (a to the power b); or a function of column a
# alone (no b): ln log10 exp abs sqrt. -name: the new column's name, else
# a_<op>_b (<op>_a).
proc ::vmdkit::table::calc {t a op args} {
    set call "vmdkit table calc"
    _table $call $t
    set words {+ plus - minus * times / over min min max max ^ pow}
    set unary {ln log10 exp abs sqrt}
    if {![dict exists $words $op] && $op ni $unary} {
        ::vmdkit::fail {TABLE USAGE} $call "the operation is + - * / min max ^ ln log10 exp abs or sqrt, not \"$op\""
    }
    set b ""
    if {$op ni $unary} {
        if {![llength $args]} { ::vmdkit::fail {TABLE USAGE} $call "$op needs a second value: a column or a number" }
        set args [lassign $args b]
    }
    set name [dict get [::vmdkit::opts TABLE $call {-name ""} $args] -name]
    set va [_col $call $t $a]
    foreach v $va { if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {TABLE VALUE} $call "column \"$a\" is not numeric (\"$v\")" } }
    if {$op in $unary} {
        if {$name eq ""} { set name ${op}_$a }
        set out {}
        set i 0
        foreach x $va {
            incr i
            set x [expr {double([::vmdkit::num::dec $x])}]
            switch -- $op {
                ln - log10 {
                    if {$x <= 0} { ::vmdkit::fail {TABLE VALUE} $call "row $i: the logarithm of [::vmdkit::num::fmt $x], which is not above 0" }
                    if {$op eq "ln"} { lappend out [expr {log($x)}] } else { lappend out [expr {log10($x)}] }
                }
                exp  { lappend out [expr {exp($x)}] }
                abs  { lappend out [expr {abs($x)}] }
                sqrt {
                    if {$x < 0} { ::vmdkit::fail {TABLE VALUE} $call "row $i: the square root of [::vmdkit::num::fmt $x], which is below 0" }
                    lappend out [expr {sqrt($x)}]
                }
            }
        }
        _finite $call $out
        return [_with_column $call $t $name $out]
    }
    if {$b in [dict get $t cols]} {
        set vb [_col $call $t $b]
        foreach v $vb { if {![::vmdkit::num::isnum $v]} { ::vmdkit::fail {TABLE VALUE} $call "column \"$b\" is not numeric (\"$v\")" } }
    } elseif {[::vmdkit::num::isnum $b]} {
        set vb [lrepeat [llength $va] [::vmdkit::num::dec $b]]
    } else {
        ::vmdkit::fail {TABLE VALUE} $call "\"$b\" is neither a column of the table nor a number"
    }
    if {$name eq ""} { set name ${a}_[dict get $words $op]_$b }
    # (010 is ten: text cells made decimal; numbers computed stay as they are)
    set va [lmap x $va { ::vmdkit::num::dec $x }]; set vb [lmap y $vb { ::vmdkit::num::dec $y }]
    set out {}
    set i 0
    foreach x $va y $vb {
        incr i
        switch -- $op {
            + { lappend out [expr {double($x) + $y}] }
            - { lappend out [expr {double($x) - $y}] }
            * { lappend out [expr {double($x) * $y}] }
            / {
                if {$y == 0} { ::vmdkit::fail {TABLE VALUE} $call "division by zero in row $i" }
                lappend out [expr {double($x) / $y}]
            }
            min { lappend out [expr {double(min($x, $y))}] }
            max { lappend out [expr {double(max($x, $y))}] }
            ^ {
                # (a negative number to a fractional power is not a number)
                if {$x < 0 && $y != round($y)} { ::vmdkit::fail {TABLE VALUE} $call "row $i: [::vmdkit::num::fmt $x] to the power [::vmdkit::num::fmt $y] is not a real number" }
                if {$x == 0 && $y < 0} { ::vmdkit::fail {TABLE VALUE} $call "row $i: 0 to a negative power" }
                lappend out [expr {double($x) ** $y}]
            }
        }
    }
    _finite $call $out
    _with_column $call $t $name $out
}
proc ::vmdkit::table::_finite {call out} {
    set r 0
    foreach v $out {
        incr r
        if {$v == Inf || $v == -Inf || $v != $v} { ::vmdkit::fail {TABLE VALUE} $call "the result of row $r is too large" }
    }
}

# A long table made wide: a row per value of column rows (per system too,
# when the table has a column system), a column <values>_<v> per value v of
# column cols, holding column values. A cell no row gives stays empty.
proc ::vmdkit::table::pivot {t rows cols values} {
    set call "vmdkit table pivot"
    _table $call $t
    set R [_col $call $t $rows]; set C [_col $call $t $cols]; set V [_col $call $t $values]
    set by ""
    if {"system" in [dict get $t cols] && "system" ni [list $rows $cols $values]} { set by system }
    if {$by eq ""} { set S [lrepeat [llength $R] ""] } else { set S [_col $call $t $by] }
    set keys {}; set names {}; set cell [dict create]
    foreach r $R c $C v $V s $S {
        set k [list $s $r]
        if {![dict exists $cell $k]} { lappend keys $k; dict set cell $k [dict create] }
        if {$c ni $names} { lappend names $c }
        if {[dict exists $cell $k $c]} {
            set where ""
            if {[lindex $k 0] ne ""} { set where " (system [lindex $k 0])" }
            ::vmdkit::fail {TABLE VALUE} $call "two values for $rows [lindex $k 1] and $cols $c$where: a pivot takes one per cell"
        }
        dict set cell $k $c $v
    }
    if {$by eq ""} { set out [list $rows] } else { set out [list system $rows] }
    foreach c $names { lappend out ${values}_$c }
    set data [lrepeat [llength $out] {}]
    foreach k $keys {
        lassign $k s r
        if {$by eq ""} { set row [list $r] } else { set row [list $s $r] }
        # (values as they are: never through expr, where 0x1F is 31 and nan an error)
        foreach c $names { if {[dict exists $cell $k $c]} { lappend row [dict get $cell $k $c] } else { lappend row "" } }
        set i 0
        foreach x $row { lset data $i end+1 $x; incr i }
    }
    _new $call $out $data
}

#---------------------------------------------------------------------------
# Text and files
#---------------------------------------------------------------------------

# A value as a CSV field: quoted when it holds the separator, a quote or a
# line break, starts with # (a comment line), has spaces at its ends, or is
# empty (a blank line would be skipped).
proc ::vmdkit::table::_field {v sep} {
    if {[::vmdkit::num::blank $v] || [string first $sep $v] >= 0 || [string first \" $v] >= 0 || [regexp {[\n\r]} $v] ||
            [string index $v 0] eq "#" || $v ne [string trim $v]} {
        return "\"[string map {\" \"\"} $v]\""
    }
    return $v
}

# The table as text: -format csv (commas, the default) or tsv (tabs); a
# header line first; numbers with 8 significant digits (vmdkit num fmt).
proc ::vmdkit::table::to_text {t args} {
    set call "vmdkit table to_text"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-format csv -digits 8} $args]
    set format [dict get $o -format]
    if {$format ni {csv tsv}} { ::vmdkit::fail {TABLE USAGE} $call "-format is csv or tsv, not \"$format\"" }
    _text $t $format [_digits $call [dict get $o -digits]]
}
# -digits: 8 significant digits (for people), or full (the shortest text
# that reads back the same number: for data passed on exactly).
proc ::vmdkit::table::_digits {call d} {
    if {$d ni {8 full}} { ::vmdkit::fail {TABLE USAGE} $call "-digits is 8 or full, not \"$d\"" }
    return $d
}
proc ::vmdkit::table::_text {t format {digits 8}} {
    if {$format eq "tsv"} { set sep \t } else { set sep , }
    set lines [list [::join [lmap c [dict get $t cols] { _field $c $sep }] $sep]]
    if {$digits eq "full"} {
        foreach r [_rows $t] {
            lappend lines [::join [lmap v $r { _field [_full $v] $sep }] $sep]
        }
    } else {
        foreach r [_rows $t] {
            lappend lines [::join [lmap v $r { _field [::vmdkit::num::fmt $v] $sep }] $sep]
        }
    }
    return "[::join $lines \n]\n"
}
proc ::vmdkit::table::_full {v} {
    if {[::vmdkit::num::isnum $v]} { return [::vmdkit::num::full $v] }
    ::vmdkit::num::fmt $v
}

# Write a table to a file, whole or not at all (vmdkit files write_text: a
# user's file is replaced only with -replace 1). -format auto (by the
# extension: .tsv .dat .txt .tab are tsv), csv or tsv. Returns the file.
proc ::vmdkit::table::write_file {t file args} {
    set call "vmdkit table write_file"
    _table $call $t
    set o [::vmdkit::opts TABLE $call {-format auto -digits 8 -replace 0 -by ""} $args]
    set format [dict get $o -format]
    if {$format ni {auto csv tsv}} { ::vmdkit::fail {TABLE USAGE} $call "-format is auto, csv or tsv, not \"$format\"" }
    set digits [_digits $call [dict get $o -digits]]
    if {$format eq "auto"} {
        set format csv
        if {[string tolower [file extension $file]] in {.tsv .dat .txt .tab}} { set format tsv }
    }
    ::vmdkit::files::write_text $file [_text $t $format $digits] -replace [dict get $o -replace] -by [dict get $o -by]
}

# Split one CSV/TSV line into fields (quotes as CSV writes them; a space
# separator: runs of white space).
proc ::vmdkit::table::_split {line sep} {
    if {$sep eq " "} { return [regexp -all -inline {\S+} $line] }
    if {[string first \" $line] < 0} { return [lmap v [split $line $sep] { string trim $v }] }
    # a quoted value is kept as it is (spaces at its ends too); the rest is trimmed
    set out {}; set cur ""; set raw ""; set q 0; set quoted 0
    set n [string length $line]
    for {set i 0} {$i < $n} {incr i} {
        set ch [string index $line $i]
        if {$q} {
            if {$ch eq "\""} {
                if {[string index $line [expr {$i + 1}]] eq "\""} { append cur \"; incr i } else { set q 0 }
            } else { append cur $ch }
        } elseif {$ch eq "\""} {
            append cur [string trim $raw]; set raw ""
            set q 1; set quoted 1
        } elseif {$ch eq $sep} {
            if {$quoted} { lappend out $cur[string trim $raw] } else { lappend out [string trim $raw] }
            set cur ""; set raw ""; set quoted 0
        } else { append raw $ch }
    }
    if {$quoted} { lappend out $cur[string trim $raw] } else { lappend out [string trim $raw] }
    return $out
}

# A table from text: the first line names the columns; commas, tabs or
# spaces separate the values (the first line decides); # lines are
# comments; blank lines are skipped; a quoted value may hold line breaks.
# A header that is a comment (cpptraj's "#Frame RMSD", PLUMED's "#! FIELDS
# time d1") is taken when the first line holds numbers. Values stay text;
# numbers lose their leading zeros (010 is ten).
proc ::vmdkit::table::parse {text} {
    _parse "vmdkit table parse" [split [string map {\r\n \n \r \n} $text] \n]
}

proc ::vmdkit::table::_parse {call lines} {
    set head ""; set comment ""
    set cols {}; set data {}; set sep ""; set one 0
    set n [llength $lines]
    for {set i 0} {$i < $n} {incr i} {
        set l [lindex $lines $i]
        set ln [expr {$i + 1}]
        if {$head eq "" && [string match "#*" [string trimleft $l]]} {
            # the header a comment may hold: PLUMED's "#! FIELDS" (not its "#! SET" lines), else the last
            if {[regexp {^\s*#!\s*FIELDS\s} $l] || (![regexp {^\s*#!\s*FIELDS\s} $comment] && ![regexp {^\s*#!\s*SET\s} $l])} { set comment $l }
            continue
        }
        if {[string trim $l] eq "" || [string match "#*" [string trimleft $l]]} continue
        # a quoted value going on over the next lines (the quotes of each line counted once)
        set nq [regexp -all {"} $l]
        while {$nq % 2 && $i + 1 < $n} {
            incr i
            set more [lindex $lines $i]
            incr nq [regexp -all {"} $more]
            append l \n $more
        }
        if {$nq % 2} { ::vmdkit::fail {TABLE VALUE} $call "line $ln: a quote opened there is not closed" }
        if {$head eq ""} {
            set head $l
            if {[string first \t $l] >= 0} { set sep \t } elseif {[string first , $l] >= 0} { set sep , } else { set sep " " }
            set cols [_split $l $sep]
            set allnum [llength $cols]
            foreach c $cols { if {![::vmdkit::num::isnum $c]} { set allnum 0; break } }
            if {$allnum} {
                # numbers where names should be: a header in the comment?
                set h [regsub {^\s*#!?\s*(FIELDS\s+)?} $comment ""]
                set hsep $sep
                if {$sep eq "," && [string first , $h] < 0} { set hsep " " }
                set hc [_split $h $hsep]
                if {$comment eq "" || [llength $hc] != [llength $cols]} {
                    ::vmdkit::fail {TABLE VALUE} $call "line $ln holds numbers, not column names: the table needs a first line naming its columns"
                }
                set data [lmap c $cols { list [::vmdkit::num::fromtext $c] }]
                set cols $hc
            } else {
                set data [lrepeat [llength $cols] {}]
            }
            if {[llength [lsort -unique $cols]] != [llength $cols] || "" in $cols} {
                ::vmdkit::fail {TABLE VALUE} $call "the first line must name every column once (it has: [::join $cols {, }])"
            }
            set one [expr {[llength $cols] == 1}]
            if {$one && [llength [lindex $data 0]]} { set data [list [lindex $data 0]] }
            continue
        }
        if {$one} {
            # the whole line (a quoted one unquoted)
            set x [string trim $l]
            if {[string index $x 0] eq "\""} { set r [list [lindex [_split $x \x00] 0]] } else { set r [list $x] }
        } else {
            set r [_split $l $sep]
        }
        if {[llength $r] != [llength $cols]} {
            ::vmdkit::fail {TABLE VALUE} $call "line $ln has [_n [llength $r] value] for [_n [llength $cols] column]"
        }
        set k 0
        foreach v $r {
            lset data $k end+1 [::vmdkit::num::fromtext $v]
            incr k
        }
    }
    if {$head eq ""} { ::vmdkit::fail {TABLE VALUE} $call "the text holds no table" }
    _new $call $cols $data
}

# A table from a file (CSV, TSV or columns separated by spaces; any line
# ends; a UTF-8 byte-order mark skipped), as parse reads text. (Not named
# read: a procedure read would hide Tcl's read in this namespace, T-NS2.)
proc ::vmdkit::table::read_file {file} {
    set call "vmdkit table read_file"
    variable max_bytes
    set t [::vmdkit::files::target $file]
    if {![file isfile $t]} { ::vmdkit::fail {TABLE IO} $call "there is no file $t" }
    if {[file size $t] > $max_bytes} { ::vmdkit::fail {TABLE VALUE} $call "$t is larger than [expr {$max_bytes / 1048576}] MB" }
    if {[catch {::vmdkit::files::read_text $t} text]} { ::vmdkit::fail {TABLE IO} $call "cannot read $t" }
    if {[string index $text 0] eq [format %c 0xfeff]} { set text [string range $text 1 end] }
    if {[catch {_parse $call [split $text \n]} r opts]} {
        # (the fault's place, in the file)
        if {[lrange [dict get $opts -errorcode] 0 1] eq {VMDKIT TABLE}} {
            throw [dict get $opts -errorcode] "$call: [file tail $t]: [string range $r [string length "$call: "] end]"
        }
        return -options $opts $r
    }
    return $r
}

package provide vmdkit::table 1.9.0
