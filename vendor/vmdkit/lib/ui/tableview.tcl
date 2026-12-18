# vmdkit::tableview — a table (vmdkit table) shown in a list of rows and
# columns: numbers to the right, with 8 significant digits, the table's own
# values left as they are (T-SHIM1); sorted by a column when its heading is
# clicked (numbers as numbers, as vmdkit table sort has it; again to
# reverse); the first rows only (-limit), a note saying how many there are;
# rows chosen by their number in the table; copied as tab-separated text.
# Its command hears what the user chose, never what the program did: it
# reacts to clicks and keys, not to <<TreeviewSelect>>, which comes later
# for the program's own selections too (T-TK2). Since 0.9.0: rows named by
# an id column (-id), kept through sorts and new tables; rows tinted by a
# column's value (-tint), each in the ink that reads best on it; a column's
# values replaced often with only the rows in view drawn again (refresh);
# a context menu's hook (-menu). From the first VMDFlow's Results view and
# DihedralView's list of dihedrals. docs/modules/tableview.md describes the
# commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::table 1.9
package require vmdkit::ui 1.9

namespace eval ::vmdkit::tableview {
    # per view w: tree, note, prefix, command, limit, table, n (rows),
    # shown (row numbers shown, in order), sortcol, sortdec, last (the
    # selection the command last heard of, or the program made), rewidth
    # (after id); since 0.9.0: idcol (the id column, ""), ids (row -> id),
    # rows (id -> row), tint (its spec), tinted (row -> its tint's tag),
    # menu (the context menu's command), stale (columns whose rows out of
    # view are not drawn yet), viewjob (after id)
    variable S
    array set S {}
    namespace export {[a-z]*}
    namespace ensemble create
}

# A table view w (a new frame). -command: a command prefix given the row
# numbers chosen when the user chooses rows; -select: browse (one row) or
# extended (several); -limit: the rows shown at most; -height: rows high;
# -prefix: the plugin whose fonts size its columns. Returns w.
proc ::vmdkit::tableview::make {w args} {
    set call "vmdkit tableview make"
    variable S
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts TABLEVIEW $call {-prefix "" -command "" -select browse -limit 5000 -height 10 -id "" -tint {} -menu "" -titles {}} $args]
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    if {[dict get $o -select] ni {browse extended}} {
        ::vmdkit::fail {TABLEVIEW USAGE} $call "-select is browse or extended, not \"[dict get $o -select]\""
    }
    foreach k {-limit -height} {
        if {[catch {::vmdkit::num::whole [dict get $o $k] -min 1} v]} {
            ::vmdkit::fail {TABLEVIEW USAGE} $call "$k is a whole number of 1 or more, not \"[dict get $o $k]\""
        }
        dict set o $k $v
    }
    foreach k {-command -menu} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "$k is a command prefix" }
    }
    if {[regexp {\s} [dict get $o -id]]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-id is a column's name, one word, not \"[dict get $o -id]\"" }
    set tint [_tint_spec $call [dict get $o -tint]]
    if {[catch {dict size [dict get $o -titles]}]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-titles is a dict, column title …" }
    if {[winfo exists $w]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "$w is there already: a table view is a new window" }
    ttk::frame $w
    set t [ttk::treeview $w.t -show headings -selectmode [dict get $o -select] -height [dict get $o -height] -columns {}]
    ttk::scrollbar $w.v -orient vertical -command [list $t yview]
    ttk::scrollbar $w.h -orient horizontal -command [list $t xview]
    $t configure -yscrollcommand [list ::vmdkit::tableview::_scrolled $w] -xscrollcommand [list $w.h set]
    ttk::label $w.note -style Muted.TLabel -anchor w -padding {2 2 2 0}
    pack $w.note -side bottom -fill x
    pack $w.h -side bottom -fill x
    pack $w.v -side right -fill y
    pack $t -side left -fill both -expand 1
    array set S [list $w,tree $t $w,note $w.note $w,prefix [dict get $o -prefix] $w,command [dict get $o -command] \
        $w,limit [dict get $o -limit] $w,table {} $w,n 0 $w,shown {} $w,sortcol "" $w,sortdec 0 $w,last {} $w,rewidth "" \
        $w,idcol [dict get $o -id] $w,ids {} $w,rows {} $w,tint $tint $w,tinted {} $w,menu [dict get $o -menu] $w,stale {} $w,viewjob "" $w,titles [dict get $o -titles]]
    # (the user's acts, heard after the class has moved the selection)
    bindtags $t [list $t Treeview VmdkitTableview [winfo toplevel $t] all]
    bind VmdkitTableview <ButtonPress-1> {::vmdkit::tableview::_acted %W}
    bind VmdkitTableview <KeyPress> {::vmdkit::tableview::_acted %W}
    # (the context menu: the right button, which is Button-2 in Tk 8.6 on a
    # Mac and Button-3 elsewhere and in Tk 9; Control-click on a Mac)
    if {[tk windowingsystem] eq "aqua"} {
        foreach ev {<Button-2> <Button-3> <Control-Button-1>} { bind VmdkitTableview $ev {::vmdkit::tableview::_menu %W %X %Y %x %y} }
    } else {
        bind VmdkitTableview <Button-3> {::vmdkit::tableview::_menu %W %X %Y %x %y}
    }
    bind $t <<Copy>> [list ::vmdkit::tableview::_copy_key $w]
    bind $t <<SelectAll>> [list ::vmdkit::tableview::_select_all $w]
    bind $t <<ThemeChanged>> [list ::vmdkit::tableview::_later $w]
    bind $w <Destroy> [list ::vmdkit::tableview::_gone $w %W]
    _note $w
    return $w
}
proc ::vmdkit::tableview::_of {call w} {
    variable S
    if {![info exists S($w,tree)]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "$w is not a table view (vmdkit tableview make)" }
}
proc ::vmdkit::tableview::_gone {w W} {
    variable S
    if {$W ne $w} return
    if {[info exists S($w,rewidth)]} { after cancel $S($w,rewidth) }
    if {[info exists S($w,viewjob)]} { after cancel $S($w,viewjob) }
    array unset S $w,*
}

# Show a table ("" or {}: none). Sorted as before when it has the column
# sorted by; nothing chosen. The command hears nothing. Returns how many
# rows are shown.
proc ::vmdkit::tableview::show {w t} {
    set call "vmdkit tableview show"
    variable S
    _of $call $w
    # (llength, not $t eq "": a table compared as text would be given a
    # text form as large again, T-SHIM1)
    if {[catch {llength $t} len]} { ::vmdkit::fail {TABLEVIEW VALUE} $call "it shows a table (vmdkit table): it is not a table" }
    if {!$len} {
        set S($w,table) {}; set S($w,n) 0; set S($w,sortcol) ""; set S($w,sortdec) 0
        _columns $w {}
        _fill $w
        return 0
    }
    set why [::vmdkit::table::check $t]
    if {$why ne ""} { ::vmdkit::fail {TABLEVIEW VALUE} $call "it shows a table (vmdkit table): $why" }
    set cols [dict get $t cols]
    # (rows named by an id column: each once; the ones chosen stay chosen)
    set keep {}
    if {$S($w,idcol) ne ""} {
        if {$S($w,idcol) ni $cols} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the table has no column \"$S($w,idcol)\", the view's -id (it has: [::join $cols {, }])" }
        set idv [lindex [dict get $t data] [lsearch -exact $cols $S($w,idcol)]]
        set rows [dict create]
        set r 0
        foreach id $idv {
            if {[dict exists $rows $id]} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the rows' ids ($S($w,idcol)) are each given once: \"$id\" is there twice" }
            dict set rows $id $r
            incr r
        }
        if {[llength $S($w,table)]} { set keep [selected $w] }
        set S($w,ids) $idv
        set S($w,rows) $rows
    }
    set S($w,table) $t
    set S($w,n) [llength [lindex [dict get $t data] 0]]
    if {$S($w,sortcol) ni $cols} { set S($w,sortcol) ""; set S($w,sortdec) 0 }
    _columns $w $cols
    _fill $w
    if {[llength $keep]} { _set_selection $w [_rows_of $w $keep] }
    llength $S($w,shown)
}
# The table shown ({} when none).
proc ::vmdkit::tableview::table {w} {
    variable S
    _of "vmdkit tableview table" $w
    return $S($w,table)
}

# The columns: one per column of the table, its heading the column's name
# (and the sort's arrow), numbers to the right, widths from what the first
# rows show.
proc ::vmdkit::tableview::_columns {w cols} {
    variable S
    set t $S($w,tree)
    set ids {}
    for {set i 0} {$i < [llength $cols]} {incr i} { lappend ids c$i }
    $t delete [$t children {}]
    $t configure -columns $ids -displaycolumns $ids
    if {![llength $cols]} return
    set data [dict get $S($w,table) data]
    set k [expr {min($S($w,n), $S($w,limit))}]
    set i 0
    foreach name $cols col $data {
        # (a column of numbers, nan and inf among them, to the right)
        set nums 0; set texts 0
        for {set r 0} {$r < $k} {incr r} {
            set v [lindex $col $r]
            if {[::vmdkit::num::isnum $v] || [::vmdkit::num::_pure $v] ne ""} {
                incr nums
            } elseif {[::vmdkit::num::blank $v]} {
            } elseif {[string tolower [string trim $v]] in {nan inf -inf +inf}} {
                incr nums
            } else {
                incr texts
            }
        }
        if {$nums && !$texts} { set anchor e } else { set anchor w }
        $t column c$i -anchor $anchor -stretch 0
        $t heading c$i -anchor $anchor -command [list ::vmdkit::tableview::_header $w $name]
        incr i
    }
    $t column c[expr {$i - 1}] -stretch 1
    _headings $w
    _widths $w
}
# The columns' widths: as wide as their headings (the sort's arrow too) and
# the first rows' cells in the plugin's font, at most 360 pixels; again
# when the text size or the look changes.
proc ::vmdkit::tableview::_widths {w} {
    variable S
    if {![info exists S($w,tree)]} return
    set S($w,rewidth) ""
    if {![llength $S($w,table)]} return
    set t $S($w,tree)
    set f [ttk::style lookup [$t cget -style] -font]
    if {$f eq ""} { set f TkDefaultFont }
    if {$S($w,prefix) ne "" && "$S($w,prefix)UI" in [font names]} { set f $S($w,prefix)UI }
    set data [dict get $S($w,table) data]
    set k [expr {min($S($w,n), 100)}]
    set i 0
    foreach name [dict get $S($w,table) cols] col $data {
        set px [font measure $f "[_title $w $name] ▼"]
        for {set r 0} {$r < $k} {incr r} {
            set m [font measure $f [::vmdkit::num::fmt [lindex $col $r]]]
            if {$m > $px} { set px $m }
        }
        set width [expr {min(max($px + 20, 48), 360)}]
        if {[$t column c$i -width] != $width} { $t column c$i -width $width }
        incr i
    }
}
proc ::vmdkit::tableview::_later {w} {
    variable S
    if {![info exists S($w,tree)]} return
    after cancel $S($w,rewidth)
    set S($w,rewidth) [after idle [list ::vmdkit::tableview::_widths $w]]
}
# A column's heading: its title when the view was given one (-titles,
# titles), else its name.
proc ::vmdkit::tableview::_title {w name} {
    variable S
    if {[dict exists $S($w,titles) $name]} { return [dict get $S($w,titles) $name] }
    return $name
}
# The headings in words (since 0.9.2): column -> title, for the columns
# whose names are not words (sd: "σ", transitions: "Trans."); the others
# keep their names. With none given, the titles now. The columns are still
# named by their names everywhere else (sort, refresh, columns, copy).
proc ::vmdkit::tableview::titles {w {titles "\0"}} {
    set call "vmdkit tableview titles"
    variable S
    _of $call $w
    if {$titles eq "\0"} { return $S($w,titles) }
    if {[catch {dict size $titles}]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "titles is a dict, column title …" }
    set S($w,titles) $titles
    _headings $w
    _later $w
    return $titles
}
proc ::vmdkit::tableview::_headings {w} {
    variable S
    set t $S($w,tree)
    if {![llength $S($w,table)]} return
    set i 0
    foreach name [dict get $S($w,table) cols] {
        set text [_title $w $name]
        if {$name eq $S($w,sortcol)} {
            if {$S($w,sortdec)} { append text " ▼" } else { append text " ▲" }
        }
        if {[$t heading c$i -text] ne $text} { $t heading c$i -text $text }
        incr i
    }
}

# The rows shown: the first -limit in the order of the sort, each cell as
# shown (a number with 8 significant digits, its value left as it is).
proc ::vmdkit::tableview::_fill {w} {
    variable S
    set t $S($w,tree)
    $t delete [$t children {}]
    set S($w,shown) {}
    set S($w,last) {}
    if {[llength $S($w,table)]} {
        set n $S($w,n); set k [expr {min($n, $S($w,limit))}]
        if {$S($w,sortcol) eq ""} {
            set rows {}
            for {set r 0} {$r < $k} {incr r} { lappend rows $r }
        } else {
            set how ascending
            if {$S($w,sortdec)} { set how descending }
            set rows [lrange [::vmdkit::table::order $S($w,table) $S($w,sortcol) -order $how] 0 [expr {$k - 1}]]
        }
        set data [dict get $S($w,table) data]
        set S($w,tinted) {}
        set tc [_tint_column $w]
        foreach r $rows {
            set tag {}
            if {$tc >= 0} {
                set tag [_tint_tag $w [lindex $data $tc $r]]
                if {$tag ne ""} { dict set S($w,tinted) $r $tag }
            }
            $t insert {} end -id r$r -values [lmap col $data { ::vmdkit::num::fmt [lindex $col $r] }] -tags $tag
        }
        set S($w,shown) $rows
    }
    set S($w,stale) {}
    _headings $w
    _note $w
}
proc ::vmdkit::tableview::_note {w} {
    variable S
    if {![llength $S($w,table)]} {
        set text "No table."
    } else {
        set n $S($w,n); set m [llength [dict get $S($w,table) cols]]
        set rs rows; if {$n == 1} { set rs row }
        set cs columns; if {$m == 1} { set cs column }
        if {$n == 0} {
            set text "No rows ($m $cs)."
        } elseif {$n > $S($w,limit)} {
            set text "The first $S($w,limit) of $n rows are shown ([expr {$n - $S($w,limit)}] are not)."
        } else {
            set text "$n $rs × $m $cs"
        }
    }
    if {[$S($w,note) cget -text] ne $text} { $S($w,note) configure -text $text }
    _note_role $w Muted
}
# The note line's role (Muted, Problem), the look's prefix of its style kept.
proc ::vmdkit::tableview::_note_role {w role} {
    variable S
    set l $S($w,note)
    set st [$l cget -style]
    if {![regsub {(^|\.)(Muted|Problem)\.TLabel$} $st "\\1$role.TLabel" new]} { set new $role.TLabel }
    if {$new ne $st} { $l configure -style $new }
}

# What the view shows, asked (since 0.9.0): the rows, in the order shown
# (row numbers in the table, or ids with -id); the first -limit only.
proc ::vmdkit::tableview::shown {w} {
    variable S
    _of "vmdkit tableview shown" $w
    if {$S($w,idcol) eq ""} { return $S($w,shown) }
    lmap r $S($w,shown) { lindex $S($w,ids) $r }
}
# Its columns: {name anchor width} each, in the table's order (anchor e for
# a column of numbers, w otherwise; width in pixels).
proc ::vmdkit::tableview::columns {w} {
    variable S
    _of "vmdkit tableview columns" $w
    if {![llength $S($w,table)]} { return {} }
    set t $S($w,tree)
    set out {}
    set i 0
    foreach name [dict get $S($w,table) cols] {
        lappend out [list $name [$t column c$i -anchor] [$t column c$i -width]]
        incr i
    }
    return $out
}
# The view's note line: with no text, what it says; with a text, that
# instead (a message where there is no table: "Select a node…", or what
# failed: -level error in the look's problem colour), until the next show
# says its own. Returns the note.
proc ::vmdkit::tableview::note {w args} {
    set call "vmdkit tableview note"
    variable S
    _of $call $w
    if {![llength $args]} { return [$S($w,note) cget -text] }
    set text [lindex $args 0]
    set o [::vmdkit::opts TABLEVIEW $call {-level info} [lrange $args 1 end]]
    switch -- [dict get $o -level] {
        info { set role Muted }
        error { set role Problem }
        default { ::vmdkit::fail {TABLEVIEW USAGE} $call "-level is info or error, not \"[dict get $o -level]\"" }
    }
    if {[$S($w,note) cget -text] ne $text} { $S($w,note) configure -text $text }
    _note_role $w $role
    return $text
}

# Sort by a column ("" for the table's own order); -decreasing 1: largest
# first. Rows chosen stay chosen while shown. The command hears nothing.
# Returns {column decreasing}.
proc ::vmdkit::tableview::sort {w column args} {
    set call "vmdkit tableview sort"
    variable S
    _of $call $w
    set o [::vmdkit::opts TABLEVIEW $call {-decreasing 0} $args]
    if {![string is boolean -strict [dict get $o -decreasing]]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-decreasing is 1 or 0" }
    if {$column ne ""} {
        if {![llength $S($w,table)]} { ::vmdkit::fail {TABLEVIEW STATE} $call "there is no table to sort: vmdkit tableview show first" }
        set cols [dict get $S($w,table) cols]
        if {$column ni $cols} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the table has no column \"$column\" (it has: [::join $cols {, }])" }
    }
    _sort $w $column [string is true [dict get $o -decreasing]]
    list $S($w,sortcol) $S($w,sortdec)
}
proc ::vmdkit::tableview::_sort {w column dec} {
    variable S
    set keep [_selected_rows $w]
    set S($w,sortcol) $column
    set S($w,sortdec) [expr {$column ne "" && $dec}]
    _fill $w
    _set_selection $w $keep
}
# A heading clicked: sort by it, again to reverse.
proc ::vmdkit::tableview::_header {w name} {
    variable S
    if {![info exists S($w,tree)]} return
    set dec 0
    if {$S($w,sortcol) eq $name} { set dec [expr {!$S($w,sortdec)}] }
    _sort $w $name $dec
}

# The rows chosen: their numbers in the table (from 0), or their ids with
# -id, in the order shown.
proc ::vmdkit::tableview::selected {w} {
    variable S
    _of "vmdkit tableview selected" $w
    set rows [_selected_rows $w]
    if {$S($w,idcol) eq ""} { return $rows }
    lmap r $rows { lindex $S($w,ids) $r }
}
# The row numbers chosen, in the order shown.
proc ::vmdkit::tableview::_selected_rows {w} {
    variable S
    set t $S($w,tree)
    set out {}
    foreach it [$t selection] { lappend out [list [$t index $it] [string range $it 1 end]] }
    lmap x [lsort -integer -index 0 $out] { lindex $x 1 }
}
# Row numbers of ids (those the table has not left out).
proc ::vmdkit::tableview::_rows_of {w ids} {
    variable S
    lmap id $ids { if {![dict exists $S($w,rows) $id]} continue; dict get $S($w,rows) $id }
}
# Choose rows by their numbers in the table (those not shown are left out),
# the first one brought into view. The command hears nothing: the program
# chose. Returns the rows chosen.
proc ::vmdkit::tableview::select {w rows} {
    set call "vmdkit tableview select"
    variable S
    _of $call $w
    if {![string is list $rows]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "rows is a list of row numbers (of ids, with -id)" }
    set ok {}
    if {$S($w,idcol) ne ""} {
        foreach id $rows {
            if {![dict exists $S($w,rows) $id]} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the table has no row of id \"$id\" ($S($w,idcol))" }
            lappend ok [dict get $S($w,rows) $id]
        }
        set rows {}
    }
    foreach r $rows {
        if {$S($w,n) == 0} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the table shown has no rows" }
        if {[catch {::vmdkit::num::whole $r -min 0 -max [expr {$S($w,n) - 1}]} v]} {
            ::vmdkit::fail {TABLEVIEW VALUE} $call "the table has no row \"$r\" (its rows are 0 to [expr {$S($w,n) - 1}])"
        }
        lappend ok $v
    }
    if {[llength $ok] > 1 && [$S($w,tree) cget -selectmode] eq "browse"} {
        ::vmdkit::fail {TABLEVIEW USAGE} $call "this view chooses one row (-select browse), not [llength $ok]"
    }
    _set_selection $w $ok
}
proc ::vmdkit::tableview::_set_selection {w rows} {
    variable S
    set t $S($w,tree)
    set items {}
    foreach r $rows { if {[$t exists r$r]} { lappend items r$r } }
    $t selection set $items
    if {[llength $items]} { $t see [lindex $items 0]; $t focus [lindex $items 0] }
    set S($w,last) [selected $w]
    _tint_selection $w
    return $S($w,last)
}
# A click or a key, after the class's own binding: the command hears a
# choice that changed.
proc ::vmdkit::tableview::_acted {t} {
    variable S
    set w [winfo parent $t]
    if {![info exists S($w,tree)] || $S($w,tree) ne $t} return
    set now [selected $w]
    _tint_selection $w
    if {$now eq $S($w,last)} return
    set S($w,last) $now
    ::vmdkit::ui::_callback "vmdkit tableview" $S($w,command) $now
}
proc ::vmdkit::tableview::_select_all {w} {
    variable S
    if {![info exists S($w,tree)] || [$S($w,tree) cget -selectmode] ne "extended"} return
    $S($w,tree) selection set [$S($w,tree) children {}]
    _acted $S($w,tree)
}
proc ::vmdkit::tableview::_copy_key {w} {
    catch {copy $w}
}

# The rows chosen (with -all 1: every row of the table, in the order shown,
# those past the limit too) as tab-separated text, a header line first,
# numbers in full (vmdkit table to_text -digits full); put on the clipboard
# too. "" when no row is chosen.
proc ::vmdkit::tableview::copy {w args} {
    set call "vmdkit tableview copy"
    variable S
    _of $call $w
    set o [::vmdkit::opts TABLEVIEW $call {-all 0} $args]
    if {![string is boolean -strict [dict get $o -all]]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-all is 1 or 0" }
    if {![llength $S($w,table)]} { return "" }
    if {[string is true [dict get $o -all]]} {
        if {$S($w,sortcol) eq ""} {
            set part $S($w,table)
        } else {
            set how ascending
            if {$S($w,sortdec)} { set how descending }
            set part [::vmdkit::table::take $S($w,table) [::vmdkit::table::order $S($w,table) $S($w,sortcol) -order $how]]
        }
    } else {
        set rows [_selected_rows $w]
        if {![llength $rows]} { return "" }
        set part [::vmdkit::table::take $S($w,table) $rows]
    }
    set text [::vmdkit::table::to_text $part -format tsv -digits full]
    clipboard clear -displayof $S($w,tree)
    clipboard append -displayof $S($w,tree) -- $text
    return $text
}

# What is under a point of the view (x y in its pixels): {row r column c},
# the row's number in the table and the column's name; "" over no cell. For
# a readout under the pointer.
proc ::vmdkit::tableview::at {w x y} {
    set call "vmdkit tableview at"
    variable S
    _of $call $w
    foreach v [list $x $y] {
        if {![string is integer -strict $v]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "x and y are whole numbers of pixels, not \"$v\"" }
    }
    set t $S($w,tree)
    if {[$t identify region $x $y] ne "cell"} { return "" }
    set it [$t identify item $x $y]
    set c [$t identify column $x $y]
    if {$it eq "" || $c eq ""} { return "" }
    set i [expr {[string range $c 1 end] - 1}]
    set cols [dict get $S($w,table) cols]
    if {$i < 0 || $i >= [llength $cols]} { return "" }
    set r [string range $it 1 end]
    if {$S($w,idcol) eq ""} { return [list row $r column [lindex $cols $i]] }
    list row $r column [lindex $cols $i] id [lindex $S($w,ids) $r]
}

#---------------------------------------------------------------------------
# Tints (since 0.9.0)
#---------------------------------------------------------------------------

# A tint's spec checked: {} (none), {column colours lo hi} (the colours in
# equal steps from lo to hi; below lo none; "" a step of none) or {column
# command} (a command prefix given the value, returning a colour or "").
proc ::vmdkit::tableview::_tint_spec {call spec} {
    if {![string is list $spec]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint is {column colours lo hi} or {column command}" }
    switch -- [llength $spec] {
        0 { return {} }
        2 {
            lassign $spec col cmd
            if {![string is list $cmd] || ![llength $cmd]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint {column command}: the command is a command prefix" }
            return [list $col $cmd]
        }
        4 {
            lassign $spec col colours lo hi
            if {![string is list $colours] || ![llength $colours]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint {column colours lo hi}: the colours are a list of one or more" }
            foreach c $colours {
                if {$c ne "" && [catch {winfo rgb . $c}]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint: \"$c\" is not a colour" }
            }
            if {![::vmdkit::num::isnum $lo] || ![::vmdkit::num::isnum $hi] || [::vmdkit::num::dec $lo] >= [::vmdkit::num::dec $hi]} {
                ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint {column colours lo hi}: lo and hi are numbers, lo below hi"
            }
            return [list $col $colours [::vmdkit::num::dec $lo] [::vmdkit::num::dec $hi]]
        }
    }
    ::vmdkit::fail {TABLEVIEW USAGE} $call "-tint is {column colours lo hi} or {column command}, not [llength $spec] words"
}
# The tint of a view: {} for none; with a spec, it is set and the rows
# shown take it. Returns the tint.
proc ::vmdkit::tableview::tint {w args} {
    set call "vmdkit tableview tint"
    variable S
    _of $call $w
    if {[llength $args] > 1} { ::vmdkit::fail {TABLEVIEW USAGE} $call "it takes one spec, or none" }
    if {[llength $args]} {
        set S($w,tint) [_tint_spec $call [lindex $args 0]]
        set t $S($w,tree)
        set S($w,tinted) {}
        set tc [_tint_column $w]
        set data {}
        if {[llength $S($w,table)]} { set data [dict get $S($w,table) data] }
        foreach r $S($w,shown) {
            set tag {}
            if {$tc >= 0} {
                set tag [_tint_tag $w [lindex $data $tc $r]]
                if {$tag ne ""} { dict set S($w,tinted) $r $tag }
            }
            if {[$t item r$r -tags] ne $tag} { $t item r$r -tags $tag }
        }
        _tint_selection $w
    }
    return $S($w,tint)
}
# The place of the tint's column in the table shown, or -1.
proc ::vmdkit::tableview::_tint_column {w} {
    variable S
    if {![llength $S($w,tint)] || ![llength $S($w,table)]} { return -1 }
    lsearch -exact [dict get $S($w,table) cols] [lindex $S($w,tint) 0]
}
# The tag of a value's tint ("" for none), made the first time: the tint
# as background, the ink that reads best on it (the flat look's or the
# dark look's, by WCAG contrast).
proc ::vmdkit::tableview::_tint_tag {w v} {
    variable S
    set spec $S($w,tint)
    if {[llength $spec] == 2} {
        if {[catch {uplevel #0 [list {*}[lindex $spec 1] $v]} c]} {
            ::vmdkit::log warning "vmdkit tableview: the tint's command failed: $c"
            return ""
        }
        if {$c eq "" || [catch {winfo rgb $S($w,tree) $c}]} { return "" }
    } else {
        lassign $spec - colours lo hi
        if {![::vmdkit::num::isnum $v]} { return "" }
        set x [::vmdkit::num::dec $v]
        if {$x < $lo} { return "" }
        set n [llength $colours]
        # (in doubles: whole numbers would divide as whole numbers)
        set k [expr {int((double($x) - $lo) / (double($hi) - $lo) * $n)}]
        if {$k >= $n} { set k [expr {$n - 1}] }
        set c [lindex $colours $k]
        if {$c eq ""} { return "" }
    }
    set tag tint_[string map {# ""} [string tolower $c]]
    set t $S($w,tree)
    if {[$t tag configure $tag -background] eq ""} {
        $t tag configure $tag -background $c -foreground [_ink_on $t $c]
    }
    return $tag
}
# The ink that reads best on a colour: the flat look's or the dark look's.
proc ::vmdkit::tableview::_ink_on {t c} {
    set dark #262b33; set light #e6e9ee
    if {[namespace exists ::vmdkit::theme]} {
        catch { set dark [dict get [::vmdkit::theme::tokens flat] ink]; set light [dict get [::vmdkit::theme::tokens dark] ink] }
    }
    set lc [_luminance $t $c]
    set best $dark; set most 0
    foreach ink [list $dark $light] {
        set li [_luminance $t $ink]
        set r [expr {(max($lc, $li) + 0.05) / (min($lc, $li) + 0.05)}]
        if {$r > $most} { set most $r; set best $ink }
    }
    return $best
}
proc ::vmdkit::tableview::_luminance {t c} {
    lassign [winfo rgb $t $c] r g b
    set l 0.0
    foreach v [list $r $g $b] k {0.2126 0.7152 0.0722} {
        set x [expr {$v / 65535.0}]
        if {$x <= 0.03928} { set x [expr {$x / 12.92}] } else { set x [expr {pow(($x + 0.055) / 1.055, 2.4)}] }
        set l [expr {$l + $k * $x}]
    }
    return $l
}
# Rows chosen show the look's selection, not their tint: a chosen row's
# tint is taken off, and put back when it is no longer chosen (whatever
# Tk does with a tag's background on a chosen row).
proc ::vmdkit::tableview::_tint_selection {w} {
    variable S
    if {![dict size $S($w,tinted)]} return
    set t $S($w,tree)
    set chosen [$t selection]
    dict for {r tag} $S($w,tinted) {
        if {![$t exists r$r]} continue
        set want $tag
        if {"r$r" in $chosen} { set want {} }
        if {[$t item r$r -tags] ne $want} { $t item r$r -tags $want }
    }
}

#---------------------------------------------------------------------------
# A column's values replaced, the rows in view drawn (since 0.9.0)
#---------------------------------------------------------------------------

# Replace a column's values (a list, one per row of the table, in the
# table's order): the table shown takes them, and only the rows in view
# are drawn again (and tinted, when the tint is the column's); the others
# when they come into view. -all 1: every row shown now. The order is
# kept, even when sorted by that column (sort again for a new one); the
# command hears nothing. Returns how many rows were drawn.
proc ::vmdkit::tableview::refresh {w column values args} {
    set call "vmdkit tableview refresh"
    variable S
    _of $call $w
    set o [::vmdkit::opts TABLEVIEW $call {-all 0} $args]
    if {![string is boolean -strict [dict get $o -all]]} { ::vmdkit::fail {TABLEVIEW USAGE} $call "-all is 1 or 0" }
    if {![llength $S($w,table)]} { ::vmdkit::fail {TABLEVIEW STATE} $call "there is no table: vmdkit tableview show first" }
    set cols [dict get $S($w,table) cols]
    set i [lsearch -exact $cols $column]
    if {$i < 0} { ::vmdkit::fail {TABLEVIEW VALUE} $call "the table has no column \"$column\" (it has: [::join $cols {, }])" }
    if {$column eq $S($w,idcol)} { ::vmdkit::fail {TABLEVIEW USAGE} $call "$column names the rows (-id): it is not refreshed" }
    if {[catch {llength $values} k] || $k != $S($w,n)} {
        ::vmdkit::fail {TABLEVIEW VALUE} $call "the values are a list of one for each of the table's $S($w,n) rows"
    }
    # (the values kept as given: a computed number given no text, T-SHIM1)
    set data [dict get $S($w,table) data]
    lset data $i $values
    dict set S($w,table) data $data
    if {$i ni $S($w,stale)} { lappend S($w,stale) $i }
    if {[string is true [dict get $o -all]]} { set rows $S($w,shown) } else { set rows [_in_view $w] }
    _draw $w $rows
    if {[string is true [dict get $o -all]]} { set S($w,stale) {} }
    llength $rows
}
# The rows shown that are in view (and one more each side), by the tree's
# view of its rows.
proc ::vmdkit::tableview::_in_view {w} {
    variable S
    set n [llength $S($w,shown)]
    if {!$n} { return {} }
    lassign [$S($w,tree) yview] y0 y1
    set i0 [expr {max(0, int(floor($y0 * $n)) - 1)}]
    set i1 [expr {min($n - 1, int(ceil($y1 * $n)) + 1)}]
    lrange $S($w,shown) $i0 $i1
}
# The stale columns' cells of rows, drawn (only what differs), their tints.
proc ::vmdkit::tableview::_draw {w rows} {
    variable S
    set t $S($w,tree)
    set data [dict get $S($w,table) data]
    set tc [_tint_column $w]
    set chosen [$t selection]
    foreach r $rows {
        if {![$t exists r$r]} continue
        foreach i $S($w,stale) {
            set text [::vmdkit::num::fmt [lindex $data $i $r]]
            if {[$t set r$r c$i] ne $text} { $t set r$r c$i $text }
        }
        if {$tc >= 0 && $tc in $S($w,stale)} {
            set tag [_tint_tag $w [lindex $data $tc $r]]
            if {$tag eq ""} { dict unset S($w,tinted) $r } else { dict set S($w,tinted) $r $tag }
            if {"r$r" in $chosen} { set tag {} }
            if {[$t item r$r -tags] ne $tag} { $t item r$r -tags $tag }
        }
    }
}
# The view scrolled: the scrollbar told, and the rows come into view drawn
# once the event loop is idle.
proc ::vmdkit::tableview::_scrolled {w args} {
    variable S
    if {![info exists S($w,tree)]} return
    $w.v set {*}$args
    if {[llength $S($w,stale)] && $S($w,viewjob) eq ""} {
        set S($w,viewjob) [after idle [list ::vmdkit::tableview::_view_drawn $w]]
    }
}
proc ::vmdkit::tableview::_view_drawn {w} {
    variable S
    if {![info exists S($w,tree)]} return
    set S($w,viewjob) ""
    if {[llength $S($w,stale)] && [llength $S($w,table)]} { _draw $w [_in_view $w] }
}

#---------------------------------------------------------------------------
# The context menu's hook (since 0.9.0)
#---------------------------------------------------------------------------

# The right button over a row: the row chosen when it was not (the command
# hears it), then the view's -menu called with the pointer's place on the
# screen, the row (its id with -id) and the column ("" off a cell): X Y row
# column, for tk_popup.
proc ::vmdkit::tableview::_menu {t X Y x y} {
    variable S
    set w [winfo parent $t]
    if {![info exists S($w,tree)] || $S($w,tree) ne $t || ![llength $S($w,menu)]} return
    set it [$t identify item $x $y]
    if {$it eq ""} return
    _menu_on $w $X $Y $it [$t identify column $x $y]
}
# The menu's hook for an item and a column (#1 …, or "") of the tree.
proc ::vmdkit::tableview::_menu_on {w X Y it c} {
    variable S
    set t $S($w,tree)
    if {$it ni [$t selection]} {
        $t selection set [list $it]
        $t focus $it
        _acted $t
    }
    set r [string range $it 1 end]
    set column ""
    if {$c ne "" && [llength $S($w,table)]} {
        set i [expr {[string range $c 1 end] - 1}]
        set cols [dict get $S($w,table) cols]
        if {$i >= 0 && $i < [llength $cols]} { set column [lindex $cols $i] }
    }
    if {$S($w,idcol) ne ""} { set r [lindex $S($w,ids) $r] }
    ::vmdkit::ui::_callback "vmdkit tableview" $S($w,menu) $X $Y $r $column
}

package provide vmdkit::tableview 1.9.0
