# vmdkit::ops — operations: what a plugin lets an agent ask of it, each one
# a spec. An operation is a spec (its name, help, parameters and what it
# gives) and a command. From the one spec come the checks of every value,
# the operation's line in the catalog, its description, and the tool a
# client of the Model Context Protocol is shown: none of them can disagree
# with the code, and an agent never writes Tcl. The operations offered are
# one register for the session: every plugin offers its own, and what
# serves agents (VMDAgent) serves them all. An answer is kept small: a
# table as its size, its columns' summaries and its first rows; a name that
# is none answered with the names meant. From VMDAgent (lib/ops.tcl, 0.1.0:
# offer, withdraw, names, catalog, describe, schema, call, ask, reference
# and their helpers), where it was written first (decision 0024).
# docs/modules/ops.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::json 1.9
package require vmdkit::table 1.9
package require vmdkit::stats 1.9
package require vmdkit::spec 1.9

namespace eval ::vmdkit::ops {
    # name -> {spec S command C host H background B pairs L}, in the order offered
    variable ops [dict create]
    # what runs an operation's command, given its host and the command (a
    # list): in VMD, the host that serves makes the call the host's and
    # frees what it borrowed (around)
    variable around ""
    # the most characters an answer holds, and the most rows of a table
    # shown: an answer is read by a model, whose context is what a run costs
    variable limit 6000
    variable rows 8
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Words
#---------------------------------------------------------------------------

# "3 rows", "1 row".
proc ::vmdkit::ops::_n {n word} {
    if {$n == 1} { return "$n $word" }
    return "$n ${word}s"
}

# "VMDFlow's", or "a script's" for the host of scripts and the console.
proc ::vmdkit::ops::_whose {host} {
    if {$host eq ""} { return "a script's" }
    return "${host}'s"
}

# A whole number of `least` or more, for an option.
proc ::vmdkit::ops::_whole {call name v least} {
    if {![string is integer -strict $v] || $v < $least} {
        ::vmdkit::fail {OPS VALUE} $call "$name is a whole number of $least or more, not \"$v\""
    }
    return [expr {int($v)}]
}

# 1 when two names are alike: one begins or holds the other, or they are
# two edits apart at most.
proc ::vmdkit::ops::_alike {a b} {
    set a [string tolower $a]
    if {$a eq "" || $b eq ""} { return 0 }
    if {[string first $a $b] >= 0 || [string first $b $a] >= 0} { return 1 }
    set la [string length $a]
    set lb [string length $b]
    if {abs($la - $lb) > 2} { return 0 }
    set prev {}
    for {set j 0} {$j <= $lb} {incr j} { lappend prev $j }
    for {set i 1} {$i <= $la} {incr i} {
        set row [list $i]
        set ca [string index $a [expr {$i - 1}]]
        for {set j 1} {$j <= $lb} {incr j} {
            set cost [expr {$ca ne [string index $b [expr {$j - 1}]]}]
            set v [expr {[lindex $prev [expr {$j - 1}]] + $cost}]
            set up [expr {[lindex $prev $j] + 1}]
            set left [expr {[lindex $row [expr {$j - 1}]] + 1}]
            if {$up < $v} { set v $up }
            if {$left < $v} { set v $left }
            lappend row $v
        }
        set prev $row
    }
    expr {[lindex $prev $lb] <= 2}
}

# The names of a list that a word may have meant, in their order: one that
# begins or holds the word (or the word it), or is two edits from it at
# most. A wrong name answered with the right ones is corrected in one turn.
proc ::vmdkit::ops::near {word names} {
    set out {}
    foreach n $names { if {[_alike $word $n]} { lappend out $n } }
    return $out
}

# The first sentence of a help text.
proc ::vmdkit::ops::_first_sentence {src} {
    set src [string trim [regsub -all {\s+} $src " "]]
    set i [string first ". " $src]
    if {$i < 0} { return $src }
    string range $src 0 $i
}

# A help text as a few words for a list of many: its first sentence, cut
# at a word's end when it is longer than -most characters.
proc ::vmdkit::ops::brief {src args} {
    set call "vmdkit ops brief"
    set most [_whole $call -most [dict get [::vmdkit::opts OPS $call {-most 90} $args] -most] 10]
    set src [_first_sentence $src]
    if {[string length $src] <= $most} { return $src }
    set cut [string last " " $src $most]
    if {$cut < $most / 2} { set cut $most }
    return "[string trimright [string range $src 0 [expr {$cut - 1}]] { ,;:(}]…"
}

# A spec's parameter (vmdkit spec param s name) in words an agent can act
# on: its kind, its range, its unit. -pairs 1: a text parameter that holds
# names and values.
proc ::vmdkit::ops::kind_words {param args} {
    set call "vmdkit ops kind_words"
    set pairs [dict get [::vmdkit::opts OPS $call {-pairs 0} $args] -pairs]
    if {![string is boolean -strict $pairs]} { ::vmdkit::fail {OPS VALUE} $call "-pairs is 1 or 0, not \"$pairs\"" }
    if {[catch {dict get $param kind} kind] || ![dict exists $param unit]} {
        ::vmdkit::fail {OPS VALUE} $call "the parameter is not a spec's (vmdkit spec param gives one)"
    }
    _kind_words $param $pairs
}
proc ::vmdkit::ops::_kind_words {d pairs} {
    if {$pairs} { return "names and values, a value for each name" }
    set kind [dict get $d kind]
    set aslist [expr {[dict exists $d list] && [dict get $d list]}]
    switch -- $kind {
        int         { set w "a whole number" }
        float       { set w "a number" }
        bool        { set w "true or false" }
        choice      { set w "one of [join [dict get $d values] {, }]" }
        choices     { set w "some of [join [dict get $d values] {, }]" }
        "selection" { set w "an atom selection, in VMD's selection language" }
        "mol"       { set w "a molecule: top, its number or its name" }
        "file"      { set w "a file to read" }
        outfile     { set w "a file to write" }
        column      { set w "a column's name" }
        columns     { set w "columns' names" }
        default     { set w "text" }
    }
    if {$aslist} { set w "a list: $w" }
    if {$kind in {int float choices}} {
        set lo ""
        set hi ""
        if {[dict exists $d min]} { set lo [dict get $d min] }
        if {[dict exists $d max]} { set hi [dict get $d max] }
        if {$lo ne "" && $hi ne ""} {
            append w ", $lo to $hi"
        } elseif {$lo ne ""} {
            append w ", $lo or more"
        } elseif {$hi ne ""} {
            append w ", $hi at most"
        }
    }
    if {[dict get $d unit] ne ""} { append w " ([dict get $d unit])" }
    return $w
}

# What a spec's output gives (vmdkit spec port s out name), in a line an
# agent can plan with: a table's columns and their units are known before
# it is asked for.
proc ::vmdkit::ops::gives {output} {
    if {[catch {dict get $output port} port] || ![dict exists $output kind] || ![dict exists $output title]} {
        ::vmdkit::fail {OPS VALUE} "vmdkit ops gives" "the output is not a spec's (vmdkit spec port gives one)"
    }
    _gives $output
}
proc ::vmdkit::ops::_gives {o} {
    set w "[dict get $o port]: [dict get $o title]"
    if {[dict get $o kind] eq "picture"} { return "$w (a PNG picture, and its file)" }
    if {[dict get $o kind] ne "table"} { return "$w (text)" }
    set cols {}
    foreach c [dict get $o columns] {
        set unit ""
        if {[dict exists [dict get $o about] $c unit]} { set unit [dict get $o about $c unit] }
        if {$unit ne ""} { lappend cols "$c ($unit)" } else { lappend cols $c }
    }
    if {![llength $cols]} { return "$w (a table)" }
    return "$w (a table: [join $cols {, }])"
}

# A table as an answer: its size, each numeric column's summary, its first
# -rows rows. Never the whole table: a thousand rows cost a model its
# context and tell it less than their mean. -title: what the table is;
# -about: a dict column -> {unit u}, as a spec's output has it.
proc ::vmdkit::ops::table_text {t args} {
    variable rows
    set call "vmdkit ops table_text"
    set o [::vmdkit::opts OPS $call [list -title "" -about {} -rows $rows] $args]
    if {![::vmdkit::table::is $t]} { ::vmdkit::fail {OPS VALUE} $call "the table is not a table" }
    set about [dict get $o -about]
    if {[catch {dict size $about}]} { ::vmdkit::fail {OPS VALUE} $call "-about is a dict column -> {unit u}, not \"$about\"" }
    _table_text [dict get $o -title] $about $t [_whole $call -rows [dict get $o -rows] 0]
}
proc ::vmdkit::ops::_table_text {title about t most} {
    set n [::vmdkit::table::nrows $t]
    set cols [::vmdkit::table::columns $t]
    set head "[_n $n row], columns [join $cols {, }]"
    if {$title ne ""} { set head "$title: $head" }
    set lines [list $head]
    if {$n > 0 && ![catch {::vmdkit::stats::summary $t} sm]} {
        foreach r [::vmdkit::table::rows $sm] {
            lassign $r c cnt mean sd min max
            set unit ""
            if {![catch {dict get $about $c unit} u] && $u ne ""} { set unit " $u" }
            lappend lines "  $c: mean [::vmdkit::num::fmt $mean]$unit, sd [::vmdkit::num::fmt $sd], min [::vmdkit::num::fmt $min], max [::vmdkit::num::fmt $max] (n $cnt)"
        }
    }
    set show $n
    if {$show > $most} { set show $most }
    if {$show > 0} {
        set idx {}
        for {set i 0} {$i < $show} {incr i} { lappend idx $i }
        if {$show < $n} { lappend lines "the first $show rows:" } else { lappend lines "rows:" }
        lappend lines [string trimright [::vmdkit::table::to_text [::vmdkit::table::take $t $idx] -format tsv]]
        if {$show < $n} { lappend lines "([expr {$n - $show}] more rows not shown)" }
    }
    join $lines "\n"
}

#---------------------------------------------------------------------------
# The register
#---------------------------------------------------------------------------

# Offer an operation: a spec's text and the command that does it (a command
# prefix, called with the checked values, a dict name -> value; it returns
# a dict port -> value, one for each `out` of the spec). Returns its name.
# -host: the plugin whose it is ("" for scripts and the console).
# -background 1: its work may be long, and ticks (vmdkit job tick): what
# serves it may run it in a job. -pairs: its text parameters that hold
# names and values (an object to a client of the Model Context Protocol).
proc ::vmdkit::ops::offer {src command args} {
    variable ops
    set call "vmdkit ops offer"
    set o [::vmdkit::opts OPS $call {-host "" -background 0 -pairs {}} $args]
    set host [dict get $o -host]
    if {$host ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $host]} {
        ::vmdkit::fail {OPS VALUE} $call "-host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$host\""
    }
    if {![string is boolean -strict [dict get $o -background]]} {
        ::vmdkit::fail {OPS VALUE} $call "-background is 1 or 0, not \"[dict get $o -background]\""
    }
    set s [::vmdkit::spec::parse $src -rules {port_kinds {table text picture}}]
    # (a spec with no name is refused by the spec's reader)
    set name [dict get $s name]
    if {[llength [dict get $s inputs]]} {
        set port [dict get [lindex [dict get $s inputs] 0] port]
        ::vmdkit::fail {OPS VALUE} $call "$name: an operation takes parameters, not inputs: make \"$port\" a parameter (a molecule is of kind mol, atoms of kind selection)"
    }
    if {![llength [dict get $s outputs]]} {
        ::vmdkit::fail {OPS VALUE} $call "$name: an operation says what it gives: add an out statement, of kind text, table or picture"
    }
    if {[catch {llength $command} words] || !$words} { ::vmdkit::fail {OPS VALUE} $call "$name: no command was given" }
    if {[dict exists $ops $name]} {
        ::vmdkit::fail {OPS EXISTS} $call "there is an operation \"$name\" already ([_whose [dict get $ops $name host]]): withdraw it first, or choose another name"
    }
    foreach p [dict get $o -pairs] {
        if {![dict exists $s params $p] || [dict get $s params $p kind] ne "text"} {
            ::vmdkit::fail {OPS VALUE} $call "$name: -pairs names text parameters, and \"$p\" is not one"
        }
    }
    # (the command is found from the global namespace, wherever it is called)
    if {![string match ::* [lindex $command 0]]} { lset command 0 ::[lindex $command 0] }
    set background 0
    if {[dict get $o -background]} { set background 1 }
    dict set ops $name [dict create spec $s command $command host $host \
        background $background pairs [dict get $o -pairs]]
    return $name
}

# Take an operation back.
proc ::vmdkit::ops::withdraw {name} {
    variable ops
    _op "vmdkit ops withdraw" $name
    dict unset ops $name
    return
}

# The operations' names, in the order offered. -host: that plugin's only.
proc ::vmdkit::ops::names {args} {
    variable ops
    set o [::vmdkit::opts OPS "vmdkit ops names" [list -host "\0"] $args]
    set host [dict get $o -host]
    if {$host eq "\0"} { return [dict keys $ops] }
    set out {}
    dict for {name op} $ops { if {[dict get $op host] eq $host} { lappend out $name } }
    return $out
}

# The operation `name`, or an error that gives the names an agent may have
# meant.
proc ::vmdkit::ops::_op {call name} {
    variable ops
    if {[dict exists $ops $name]} { return [dict get $ops $name] }
    set all [dict keys $ops]
    set alike [near $name $all]
    if {[llength $alike]} {
        set hint "did you mean [join $alike {, }]?"
    } elseif {[llength $all]} {
        set hint "the operations are: [join $all {, }]"
    } else {
        set hint "no operation is offered"
    }
    ::vmdkit::fail {OPS VALUE} $call "there is no operation \"$name\" ($hint)"
}

# What an operation does to VMD and the disk, from its spec alone: reads
# (nothing changes), shows (it changes what VMD shows, and records each
# change so that it can be put back), writes (it writes a file).
proc ::vmdkit::ops::_effect {s} {
    set e {}
    if {[dict get $s changes]} { lappend e shows }
    dict for {p d} [dict get $s params] {
        if {[dict get $d kind] eq "outfile"} { lappend e writes; break }
    }
    if {![llength $e]} { return reads }
    join $e +
}

# An operation as data: {name spec command host background pairs effect}.
# effect: reads, shows, writes, or shows+writes.
proc ::vmdkit::ops::about {name} {
    set op [_op "vmdkit ops about" $name]
    dict create name $name spec [dict get $op spec] command [dict get $op command] host [dict get $op host] \
        background [dict get $op background] pairs [dict get $op pairs] effect [_effect [dict get $op spec]]
}

# What runs every operation's command: a command prefix called with the
# operation's host and its command (a list, to run and give the result
# of), or "" for none. With a prefix, sets it. Returns the one before.
proc ::vmdkit::ops::around {args} {
    variable around
    if {[llength $args] > 1} { ::vmdkit::fail {OPS USAGE} "vmdkit ops around" "usage: vmdkit ops around ?prefix?" }
    set was $around
    if {[llength $args]} {
        if {[catch {llength [lindex $args 0]}]} { ::vmdkit::fail {OPS VALUE} "vmdkit ops around" "the prefix is a command and its first words, as a list" }
        set around [lindex $args 0]
    }
    return $was
}

#---------------------------------------------------------------------------
# The contract in three sizes: catalog, describe, schema
#---------------------------------------------------------------------------

# The catalog: every operation on a line (its name, what it does, its
# effect), by category. The smallest form of the contract: an agent reads
# it first, then describe for the operations it will call. With names,
# those only.
proc ::vmdkit::ops::catalog {args} {
    variable ops
    if {![llength $args]} {
        if {![dict size $ops]} { return "No operation is offered." }
        set args [dict keys $ops]
    }
    set by [dict create]
    set width 0
    foreach name $args {
        set op [_op "vmdkit ops catalog" $name]
        dict lappend by [dict get $op spec category] $name
        if {[string length $name] > $width} { set width [string length $name] }
    }
    set lines {}
    dict for {category names} $by {
        if {$category eq ""} { set category other }
        lappend lines "$category:"
        foreach name $names {
            set s [dict get $ops $name spec]
            lappend lines [format "  %-*s  %s \[%s\]" $width $name [_first_sentence [dict get $s help]] [_effect $s]]
        }
    }
    join $lines "\n"
}

# Operations described whole: what each does, its effect, every parameter
# with its kind, range, unit and default, and what it gives. All an agent
# needs to call it right the first time.
proc ::vmdkit::ops::describe {name args} {
    set out {}
    foreach n [list $name {*}$args] {
        set op [_op "vmdkit ops describe" $n]
        set s [dict get $op spec]
        set lines [list "$n: [dict get $s title] \[[_effect $s]\]"]
        lappend lines [string trim [regsub -all {\s+} [dict get $s help] " "]]
        set params [dict get $s params]
        if {[dict size $params]} {
            lappend lines "parameters:"
            dict for {p d} $params {
                set line "  $p: [_kind_words $d [expr {$p in [dict get $op pairs]}]]"
                set dflt [dict get $d default]
                if {$dflt ne ""} {
                    append line "; default $dflt"
                } elseif {[dict get $d required]} {
                    append line "; required"
                }
                append line ". [string trim [regsub -all {\s+} [dict get $d help] { }]]"
                lappend lines $line
            }
        } else {
            lappend lines "parameters: none"
        }
        # (a rule between parameters, in the words its spec gives a refusal)
        foreach c [dict get $s checks] { lappend lines "rule: [dict get $c message]" }
        lappend lines "gives:"
        foreach o [dict get $s outputs] { lappend lines "  [_gives $o]" }
        lappend out [join $lines "\n"]
    }
    join $out "\n\n"
}

# A parameter as a JSON Schema property, typed as its kind is.
proc ::vmdkit::ops::_param_json {d aspairs} {
    set words [string trim [regsub -all {\s+} [dict get $d help] " "]]
    set about "[dict get $d title]: $words"
    if {$aspairs} {
        return [::vmdkit::json::obj [list type [::vmdkit::json::str object] description [::vmdkit::json::str $about]]]
    }
    set kind [dict get $d kind]
    set dflt [dict get $d default]
    set aslist [expr {[dict exists $d list] && [dict get $d list]}]
    set pairs {}
    if {[dict get $d unit] ne ""} { append about " Unit: [dict get $d unit]." }
    switch -- $kind {
        int - float {
            if {$kind eq "int"} { set type integer } else { set type number }
            lappend pairs type [::vmdkit::json::str $type]
            if {[dict exists $d min]} { lappend pairs minimum [::vmdkit::json::num [dict get $d min]] }
            if {[dict exists $d max]} { lappend pairs maximum [::vmdkit::json::num [dict get $d max]] }
            if {$dflt ne ""} { lappend pairs default [::vmdkit::json::num $dflt] }
        }
        bool {
            lappend pairs type [::vmdkit::json::str boolean]
            if {$dflt ne ""} { lappend pairs default [::vmdkit::json::bool $dflt] }
        }
        choice {
            lappend pairs type [::vmdkit::json::str string] enum [::vmdkit::json::strs [dict get $d values]]
            if {$dflt ne ""} { lappend pairs default [::vmdkit::json::str $dflt] }
        }
        choices {
            set items [::vmdkit::json::obj [list type [::vmdkit::json::str string] enum [::vmdkit::json::strs [dict get $d values]]]]
            lappend pairs type [::vmdkit::json::str array] items $items default [::vmdkit::json::strs $dflt]
        }
        default {
            if {$kind eq "columns" || $aslist} {
                set items [::vmdkit::json::obj [list type [::vmdkit::json::str string]]]
                lappend pairs type [::vmdkit::json::str array] items $items
                if {$dflt ne ""} { lappend pairs default [::vmdkit::json::strs $dflt] }
            } else {
                lappend pairs type [::vmdkit::json::str string]
                if {$dflt ne ""} { lappend pairs default [::vmdkit::json::str $dflt] }
            }
            if {$kind eq "selection"} { append about " (VMD's atom selection language.)" }
            if {$kind eq "mol"} { append about " (top, a molecule's number or its name.)" }
        }
    }
    lappend pairs description [::vmdkit::json::str $about]
    ::vmdkit::json::obj $pairs
}

# An operation as the tool a client of the Model Context Protocol, or any
# model taking JSON Schema tools, is shown.
proc ::vmdkit::ops::_tool_json {name} {
    set op [_op "vmdkit ops schema" $name]
    set s [dict get $op spec]
    set props {}
    set required {}
    dict for {p d} [dict get $s params] {
        lappend props $p [_param_json $d [expr {$p in [dict get $op pairs]}]]
        if {[dict get $d required] && [dict get $d default] eq ""} { lappend required $p }
    }
    set given {}
    foreach o [dict get $s outputs] { lappend given [_gives $o] }
    set about "[string trim [regsub -all {\s+} [dict get $s help] { }]] Gives [join $given {; }]."
    set effect [_effect $s]
    set schema [::vmdkit::json::obj [list \
        type [::vmdkit::json::str object] \
        properties [::vmdkit::json::obj $props] \
        required [::vmdkit::json::strs $required]]]
    ::vmdkit::json::obj [list \
        name [::vmdkit::json::str $name] \
        title [::vmdkit::json::str [dict get $s title]] \
        description [::vmdkit::json::str $about] \
        inputSchema $schema \
        annotations [::vmdkit::json::obj [list \
            title [::vmdkit::json::str [dict get $s title]] \
            readOnlyHint [::vmdkit::json::bool [expr {$effect eq "reads"}]] \
            destructiveHint [::vmdkit::json::bool 0] \
            openWorldHint [::vmdkit::json::bool 0]]]]
}

# The operations as JSON: a list of tools (name, title, description,
# inputSchema, annotations), as the Model Context Protocol's tools/list
# gives them and as models' tool calling takes them. With names, those
# only.
proc ::vmdkit::ops::schema {args} {
    if {![llength $args]} { set args [names] }
    set tools {}
    foreach name $args { lappend tools [_tool_json $name] }
    ::vmdkit::json::arr $tools
}

# The operations as a page, for a skill or a document: the catalog, then
# each one described. -names: those only (a plugin's own: names -host);
# -title: the page's; -made: the line that says what made it. A plugin's
# tool writes it, and its rules suite fails when the page written is not
# the one its operations give now.
proc ::vmdkit::ops::reference {args} {
    set call "vmdkit ops reference"
    set o [::vmdkit::opts OPS $call [list -names "\0" -title Operations \
        -made "Made by `vmdkit ops reference` from the operations' specs: not edited by hand."] $args]
    set which [dict get $o -names]
    if {$which eq "\0"} { set which [names] }
    foreach name $which { _op $call $name }
    set fence "```"
    set lines [list "# [dict get $o -title]" ""]
    if {[dict get $o -made] ne ""} { lappend lines [dict get $o -made] "" }
    if {[llength $which]} {
        lappend lines $fence [catalog {*}$which] $fence
    } else {
        lappend lines "No operation is offered."
    }
    foreach name $which { lappend lines "" "## $name" "" $fence [describe $name] $fence }
    return "[join $lines "\n"]\n"
}

#---------------------------------------------------------------------------
# Doing one
#---------------------------------------------------------------------------

# An operation and the values it is called with, every one checked by its
# spec: {op P}. A refusal names the operation.
proc ::vmdkit::ops::_checked {call name argv} {
    set op [_op $call $name]
    set P [::vmdkit::spec::values [dict get $op spec] $argv -call $name]
    foreach p [dict get $op pairs] {
        set v [dict get $P $p]
        if {[catch {llength $v} n] || $n % 2} {
            ::vmdkit::fail {OPS VALUE} $name "-$p is names and values, a value for each name: \"$v\" is not"
        }
    }
    list $op $P
}

# What an operation gave held to what its spec says it gives: a dict
# port -> value. `whose`: the words that say whose fault a lack is.
proc ::vmdkit::ops::_held {call name s got whose} {
    set out [dict create]
    foreach o [dict get $s outputs] {
        set port [dict get $o port]
        if {[catch {dict exists $got $port} there] || !$there} {
            ::vmdkit::fail {OPS STATE} $call "$name gave no \"$port\": $whose"
        }
        set v [dict get $got $port]
        if {[dict get $o kind] eq "table" && ![::vmdkit::table::is $v]} {
            ::vmdkit::fail {OPS STATE} $call "$name gave no table as \"$port\": $whose"
        }
        # (a picture may be none, "": where there is no way to make one)
        if {[dict get $o kind] eq "picture" && $v ne "" && ([catch {dict get $v file} f] || ![file isfile $f])} {
            ::vmdkit::fail {OPS STATE} $call "$name gave no picture's file as \"$port\": $whose"
        }
        dict set out $port $v
    }
    return $out
}

# An operation's command run with checked values.
proc ::vmdkit::ops::_do {call name op P} {
    variable around
    set cmd [list {*}[dict get $op command] $P]
    if {[llength $around]} {
        set got [{*}$around [dict get $op host] $cmd]
    } else {
        set got [{*}$cmd]
    }
    _held $call $name [dict get $op spec] $got "its command is at fault, not the call"
}

# The values an operation would be called with, every one checked by its
# spec, and nothing done: a dict name -> value. What `call` refuses, this
# refuses alike.
proc ::vmdkit::ops::values {name args} {
    lindex [_checked "vmdkit ops values" $name $args] 1
}

# Do an operation: call count -selection protein. Every value is checked
# by the spec before the command runs; a refused call changes nothing.
# Returns what it gave: a dict port -> value (a text, a table, or a
# picture: {file f width w height h}, or "" where none could be made).
proc ::vmdkit::ops::call {name args} {
    lassign [_checked "vmdkit ops call" $name $args] op P
    _do "vmdkit ops call" $name $op $P
}

# An answer kept within the limit: cut at a line's end, and said so.
proc ::vmdkit::ops::_bound {src limit} {
    set n [string length $src]
    if {$n <= $limit} { return $src }
    set cut [string last "\n" $src $limit]
    if {$cut < $limit / 2} { set cut $limit }
    return "[string range $src 0 [expr {$cut - 1}]]\n(cut: [expr {$n - $cut}] of $n characters not shown; ask a narrower question)"
}

# What an operation gave as text for a model to read: texts as they are,
# tables summarised, a picture named by its file, the whole within the
# limit.
proc ::vmdkit::ops::_as_text {s result rows limit} {
    set parts {}
    foreach o [dict get $s outputs] {
        set v [dict get $result [dict get $o port]]
        switch -- [dict get $o kind] {
            table   { lappend parts [_table_text [dict get $o title] [dict get $o about] $v $rows] }
            picture {
                if {$v eq ""} { continue }
                set line "[dict get $o title]: [dict get $v file]"
                if {[dict exists $v width] && [dict exists $v height]} { append line " ([dict get $v width] × [dict get $v height] pixels, PNG)" }
                lappend parts $line
            }
            default { lappend parts [string trim $v] }
        }
    }
    _bound [join $parts "\n\n"] $limit
}

# What `call` gave, as text for a model to read: texts as they are, a
# table as table_text says it (-rows of it), a picture as its file's name,
# the whole within -limit characters (cut at a line's end, and said so).
proc ::vmdkit::ops::to_text {name result args} {
    variable rows
    variable limit
    set call "vmdkit ops to_text"
    set o [::vmdkit::opts OPS $call [list -rows $rows -limit $limit] $args]
    set most [_whole $call -rows [dict get $o -rows] 0]
    set chars [_whole $call -limit [dict get $o -limit] 100]
    set s [dict get [_op $call $name] spec]
    _as_text $s [_held $call $name $s $result "the result is not one call gave"] $most $chars
}

# The files of the pictures `call` gave, in the order of the operation's
# outputs.
proc ::vmdkit::ops::pictures {name result} {
    set call "vmdkit ops pictures"
    set s [dict get [_op $call $name] spec]
    set result [_held $call $name $s $result "the result is not one call gave"]
    set files {}
    foreach o [dict get $s outputs] {
        if {[dict get $o kind] eq "picture" && [dict get $result [dict get $o port]] ne ""} {
            lappend files [dict get $result [dict get $o port] file]
        }
    }
    return $files
}

# Do an operation and give its answer as text for a model to read (call,
# then to_text). A picture is in it as its file's name: a model that reads
# files looks at the file.
proc ::vmdkit::ops::ask {name args} {
    variable rows
    variable limit
    lassign [_checked "vmdkit ops ask" $name $args] op P
    _as_text [dict get $op spec] [_do "vmdkit ops ask" $name $op $P] $rows $limit
}

package provide vmdkit::ops 1.9.0
