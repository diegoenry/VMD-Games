# vmdkit::spec — the language that describes a command or a node: its
# name, title, help, input and output ports, parameters (a kind, a
# default, a title, help, and keys: bounds, choices, units …), and rules
# across parameters. A spec is text, read as data: statements one per line
# (or separated by ;), words as Tcl writes them (braces, quotes,
# backslashes, comments), never evaluated — a $ or [ outside braces is
# refused. From a spec come the checks of every value, a command's options
# (spec values, spec command), its page (spec doc), its JSON (spec to_json)
# and, later, a window's form. The statements are the first VMDFlow's
# catalog statements (help, in, out, param, frames, changes, whole,
# readframes, task) with the same checks and words, and name, title,
# category, version, cite, check, deviation and scene (0.6.0: a check's
# `given` and its parameters, a column's `when`, a table's leading
# `system`, the keys pairs and also).
# docs/modules/spec.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::json 1.9

namespace eval ::vmdkit::spec {
    # name -> {least most usage what}: how many words follow it (-1: any)
    variable statements {
        name {1 1 {name} "The name of the command or node type: a lowercase letter, then lowercase letters, digits or _ (at most 32)."}
        title {1 1 {title} "What a window or a page calls it: one line of 1 to 40 characters."}
        category {1 1 {category} "Where a palette or an index puts it (one of the host's categories)."}
        version {1 1 {version} "The version of its method (1, 2.1, 2026-11-05): records keep it with every result."}
        "help" {1 1 {text} "What it does, in what units, what it needs: one paragraph (white space is folded)."}
        in {3 4 {port kind title ?optional?} "An input port: kind mol, sel or table (or a host's kind); optional 1 when it may be left out."}
        out {3 4 {port kind title ?columns?} "An output port; for a table, its columns when they are known: each a name, or {name unit U title T help H when P suffix S}; <name> is a column named after the value of the parameter name (left out when that value is empty; suffix S: S is added after that value when it is the name of one of the port's columns of fixed names, there or not (when); one named like a column before it gets _2; beside columns of fixed names, a suffix is needed); when P: the column is there only when the parameter P is given. A table of several systems may have a first column system before them."}
        param {5 -1 {name kind default title help ?key value ...?} "A parameter: its kind, default (empty: not given), title, help, and keys."}
        frames {0 0 {} "The three frame parameters of a measurement: first, last, step (empty: the frames the run is given)."}
        changes {0 0 {} "It changes what VMD shows on purpose, and records each change so that it can be put back."}
        whole {0 0 {} "Given a set (replicas, systems: molecules, or a table with a column system), it runs once for the whole set, not once per member."}
        readframes {0 0 {} "Its first, last and step are the frames of the trajectory it reads, not the frames it measures."}
        task {1 1 {name} "A task it serves (a palette's By task view); may be given more than once."}
        cite {1 -1 {key ?key ...?} "The references of the methods it stands on, by key (vmdkit record reference)."}
        check {2 3 {condition message ?parameters?} "A rule across parameters: the message when the condition does not hold, and the parameters it is about (a host shows it at them). Conditions compare parameters and values (< <= > >= == !=), ask whether a parameter is given (given name), joined by and, or, not and parentheses, as {last == -1 or first <= last}; a condition comparing a parameter with no value is not checked."}
        deviation {1 1 {text} "A way the method differs from the tool or paper it follows; may be given more than once."}
        scene {0 1 {?frame?} "It pictures what VMD shows (a render): a host keeps what VMD shows in its result's key (vmdkit node shown), so that the picture goes stale when that changes; frame: its parameter that, when given, is the frame pictured (the frames shown then do not matter)."}
    }
    # the kinds of parameters: kind -> what its value is
    variable kinds {
        "text" "Free text, one line."
        "selection" "A VMD atom selection text."
        int "A whole number, decimal (010 is ten)."
        float "A decimal number."
        bool "On or off: 1 or 0 (true and false, yes and no, on and off are read)."
        choice "One of the values listed with values (labels: how a form shows them)."
        choices "Several of the values listed with values: a list of those chosen, in the values' order; empty: none chosen (since 0.9.0)."
        file "A file to read; a relative name is taken in the run's folder."
        outfile "A file to write; a relative name is taken in the run's folder."
        "mol" "A loaded molecule: top, its number or its name."
        column "The name of a column of the input table."
        columns "A list of column names of the input table."
    }
    # a parameter's keys: key -> {kinds what} (kinds "": any kind)
    variable keys {
        group {{} "Where a form shows it: \"\" (always), frames, more (folded away)."}
        required {{} "1: a value must be given."}
        min {{int float choices} "The least value; for choices, the fewest chosen."}
        max {{int float choices} "The largest value; for choices, the most chosen."}
        unit {{int float} "Its unit, as Å, ns, kcal/mol."}
        values {{choice choices} "The values a choice takes, or choices are chosen from."}
        labels {{choice choices} "Pairs of a value and its label: how a form shows the value."}
        empty {{choice choices} "What no value means (for choices: none chosen), as a form shows it."}
        list {{"text" selection file outfile column} "1: the text is a Tcl list of words (names, files)."}
        files {{text} "1: its words are file names or patterns."}
        extensions {{file outfile text} "The extensions the files take, as {.csv .tsv}."}
        pairs {{columns} "1: its words come in pairs, the first of each a column of the input (old new …: a renaming)."}
        also {{column columns} "Words it takes that name no column of the input, as {none}."}
        column_when {{text} "{parameter value}: its value names a column of the input when that parameter has that value (since 0.7.2)."}
        one_each {{"text" columns} "A parameter of files: its words, when given, are one for each file that parameter names (since 0.7.2)."}
        palette {{choice} "1: its values are palettes (vmdkit palettes names): a form shows each with its colours (since 0.9.2)."}
        shown {{} "{parameter value …}: a form shows it only while that parameter has one of these values (for choices: one of them chosen); conditions joined by and, or, and not before the values (since 0.9.2: mode surface or mode 2d and style not points); its value is the form's either way (since 0.9.1)."}
    }
    # the keys a column of an output may have
    variable column_keys {unit title help when suffix}
    variable port_kinds {"mol" sel table}
    # what stands for a required value in a usage line
    variable placeholders {"text" text selection selection int n float x bool 0|1 choice value choices values file file outfile file "mol" molecule column column columns columns}
    variable groups {"" frames more}
    # the specs of the commands spec command made: command -> {spec call}
    variable commands {}
    # (canonical forms: words quoted above stay data to the rules suite)
    set statements [dict create {*}$statements]
    set kinds [dict create {*}$kinds]
    set keys [dict create {*}$keys]
    set port_kinds [lrange $port_kinds 0 end]
    set placeholders [dict create {*}$placeholders]
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# Reading a spec's text: words as Tcl writes them, nothing evaluated
#---------------------------------------------------------------------------

# The statements of a text: a list of {line words}. Words as Tcl's parser
# makes them: in braces as written (a backslash-newline and the spaces after
# it one space), in quotes or bare with backslashes substituted (by Tcl's
# list reader: no command, no variable); ; and newlines end a statement; # at
# a statement's start begins a comment. A $ or [ outside braces is refused:
# a spec is data.
proc ::vmdkit::spec::_commands {src} {
    set out {}
    set n [string length $src]
    set i 0; set line 1
    set words {}; set at 0
    while {$i < $n} {
        set c [string index $src $i]
        if {$c in {" " "\t" "\r" "\v" "\f"}} { incr i; continue }
        if {$c eq "\\" && [string index $src [expr {$i + 1}]] eq "\n"} {
            # a line continued
            incr i 2; incr line
            continue
        }
        if {$c eq "\n" || $c eq ";"} {
            if {[llength $words]} { lappend out [list $at $words]; set words {} }
            if {$c eq "\n"} { incr line }
            incr i
            continue
        }
        if {![llength $words] && $c eq "#"} {
            # a comment, to the end of its line (a backslash-newline goes on)
            while {$i < $n} {
                set c [string index $src $i]
                if {$c eq "\\"} {
                    if {[string index $src [expr {$i + 1}]] eq "\n"} { incr line }
                    incr i 2
                    continue
                }
                if {$c eq "\n"} break
                incr i
            }
            continue
        }
        if {![llength $words]} { set at $line }
        set start $line
        if {$c eq "\{"} {
            if {[string range $src $i [expr {$i + 2}]] eq "\{*\}" && $i + 3 < $n && ![string is space [string index $src [expr {$i + 3}]]]} {
                throw {VMDKIT SPEC VALUE} "line $line: {*} is not part of a spec"
            }
            set depth 1; set j [expr {$i + 1}]; set w ""
            while {$j < $n} {
                set c [string index $src $j]
                if {$c eq "\\"} {
                    set d [string index $src [expr {$j + 1}]]
                    if {$d eq "\n"} {
                        append w " "; incr line; incr j 2
                        while {$j < $n && [string index $src $j] in {" " "\t"}} { incr j }
                        continue
                    }
                    # (an escaped brace is not counted, and stays as written)
                    append w $c$d; incr j 2
                    continue
                }
                if {$c eq "\{"} {
                    incr depth
                } elseif {$c eq "\}"} {
                    incr depth -1
                    if {!$depth} break
                } elseif {$c eq "\n"} {
                    incr line
                }
                append w $c; incr j
            }
            if {$depth} { throw {VMDKIT SPEC VALUE} "line $start: a brace is not closed" }
            set i [expr {$j + 1}]
            _ended $src $i $line close-brace
        } elseif {$c eq "\""} {
            set j [expr {$i + 1}]; set raw ""
            while {$j < $n} {
                set c [string index $src $j]
                if {$c eq "\\"} {
                    set d [string index $src [expr {$j + 1}]]
                    if {$d eq "\n"} { incr line }
                    append raw $c$d; incr j 2
                    continue
                }
                if {$c eq "\""} break
                _plain $c $line
                if {$c eq "\n"} { incr line }
                append raw $c; incr j
            }
            if {$j >= $n} { throw {VMDKIT SPEC VALUE} "line $start: a quote is not closed" }
            # (Tcl's list reader substitutes the backslashes, nothing else)
            set w [lindex "\"$raw\"" 0]
            set i [expr {$j + 1}]
            _ended $src $i $line close-quote
        } else {
            set j $i; set raw ""
            while {$j < $n} {
                set c [string index $src $j]
                if {$c eq "\\"} {
                    set d [string index $src [expr {$j + 1}]]
                    if {$d eq "\n"} break
                    append raw $c$d; incr j 2
                    continue
                }
                if {$c in {" " "\t" "\r" "\v" "\f" "\n" ";"}} break
                _plain $c $line
                append raw $c; incr j
            }
            set w [lindex $raw 0]
            set i $j
        }
        lappend words $w
    }
    if {[llength $words]} { lappend out [list $at $words] }
    return $out
}
# A word in braces or quotes ends where a space, a line's end or ; follows.
proc ::vmdkit::spec::_ended {src i line what} {
    if {$i >= [string length $src]} return
    set c [string index $src $i]
    if {$c in {" " "\t" "\r" "\v" "\f" "\n" ";"}} return
    if {$c eq "\\" && [string index $src [expr {$i + 1}]] eq "\n"} return
    throw {VMDKIT SPEC VALUE} "line $line: a character follows the $what (\"$c\"): words are separated by spaces"
}
# Outside braces, no $ and no [: a spec is never evaluated.
proc ::vmdkit::spec::_plain {c line} {
    if {$c eq "\$" || $c eq "\["} {
        throw {VMDKIT SPEC VALUE} "line $line: \"$c\" outside braces: a spec is data, never evaluated (write \\$c, or put the text in braces)"
    }
}

# White space folded: one paragraph.
proc ::vmdkit::spec::_fold {src} { string trim [regsub -all {\s+} $src " "] }

# The usage of a statement, in words.
proc ::vmdkit::spec::_usage_of {st} {
    variable statements
    set u [lindex [dict get $statements $st] 2]
    if {$u eq ""} { return "$st takes nothing after it" }
    return "$st takes $u"
}

# A spec's statements read: {spec lines} (lines: where each parameter,
# port and check was written, for the problems). Errors (thrown bare) for
# what is not a statement, a statement with too few or too many words, keys
# that are not keys, a name given twice.
proc ::vmdkit::spec::_read {src name title category} {
    variable statements; variable keys; variable column_keys
    set s [dict create kind spec name "" title "" category "" version "" help "" \
        inputs {} outputs {} params {} changes 0 whole 0 readframes 0 tasks {} cites {} checks {} deviations {} \
        scene 0 scene_frame ""]
    set lines [dict create]
    set once {}
    foreach cmd [_commands $src] {
        lassign $cmd ln words
        set st [lindex $words 0]
        set a [lrange $words 1 end]
        if {![dict exists $statements $st]} {
            throw {VMDKIT SPEC VALUE} "line $ln: \"$st\" is not a statement of a spec (the statements: [join [dict keys $statements] {, }])"
        }
        lassign [dict get $statements $st] least most
        if {[llength $a] < $least || ($most >= 0 && [llength $a] > $most)} {
            throw {VMDKIT SPEC VALUE} "line $ln: [_usage_of $st] ([llength $a] given)"
        }
        switch -- $st {
            name - title - category - version - help {
                if {$st in $once} { throw {VMDKIT SPEC VALUE} "line $ln: a second $st statement" }
                lappend once $st
                set v [lindex $a 0]
                if {$st eq "help"} { set v [_fold $v] }
                dict set s $st $v
                dict set lines $st $ln
            }
            deviation { dict lappend s deviations [_fold [lindex $a 0]] }
            in {
                lassign $a port kind ptitle
                set optional 0
                if {[llength $a] > 3} { set optional [lindex $a 3] }
                dict lappend s inputs [dict create port $port kind $kind title $ptitle optional $optional]
                dict lappend lines in:$port $ln
            }
            out {
                lassign $a port kind ptitle cols
                if {![string is list $cols]} { throw {VMDKIT SPEC VALUE} "line $ln: output $port: its columns are not a list" }
                set names {}; set about [dict create]
                foreach c $cols {
                    if {![string is list $c] || ![llength $c] || [llength $c] % 2 == 0} {
                        throw {VMDKIT SPEC VALUE} "line $ln: output $port: a column is a name, or {name key value ...} (not [list $c])"
                    }
                    set cn [lindex $c 0]
                    foreach {k v} [lrange $c 1 end] {
                        if {$k ni $column_keys} {
                            throw {VMDKIT SPEC VALUE} "line $ln: output $port: column $cn: \"$k\" is not a key of a column ([join $column_keys {, }])"
                        }
                        dict set about $cn $k $v
                    }
                    lappend names $cn
                }
                dict lappend s outputs [dict create port $port kind $kind title $ptitle columns $names about $about]
                dict lappend lines out:$port $ln
            }
            param {
                lassign $a pn kind default ptitle phelp
                set kv [lrange $a 5 end]
                if {[llength $kv] % 2} { throw {VMDKIT SPEC VALUE} "line $ln: parameter $pn: its keys and values come in pairs" }
                if {[dict exists $s params $pn]} { throw {VMDKIT SPEC VALUE} "line $ln: a second parameter named $pn" }
                set p [dict create kind $kind default $default title $ptitle help [_fold $phelp] group "" required 0 unit ""]
                foreach {k v} $kv {
                    if {![dict exists $keys $k]} {
                        throw {VMDKIT SPEC VALUE} "line $ln: parameter $pn: \"$k\" is not a key (the keys: [join [dict keys $keys] {, }])"
                    }
                    dict set p $k $v
                }
                dict set s params $pn $p
                dict set lines param:$pn $ln
            }
            frames {
                foreach {pn ptitle phelp least} {
                    first "First frame" "The first frame measured. Empty: the run's frames." 0
                    last "Last frame" "The last frame measured; −1: the last one. Empty: the run's frames." -1
                    step "Step" "Measure every n-th frame. Empty: the run's frames." 1
                } {
                    if {[dict exists $s params $pn]} { throw {VMDKIT SPEC VALUE} "line $ln: frames: a parameter named $pn is there already" }
                    dict set s params $pn [dict create kind int default "" title $ptitle help $phelp group frames required 0 unit "" min $least]
                    dict set lines param:$pn $ln
                }
            }
            changes - whole - readframes { dict set s $st 1 }
            scene {
                if {[dict get $s scene]} { throw {VMDKIT SPEC VALUE} "line $ln: a second scene statement" }
                dict set s scene 1
                dict set s scene_frame [lindex $a 0]
                dict set lines scene $ln
            }
            task {
                if {[lindex $a 0] ni [dict get $s tasks]} { dict lappend s tasks [lindex $a 0] }
            }
            cite {
                foreach k $a { if {$k ni [dict get $s cites]} { dict lappend s cites $k } }
            }
            check {
                lassign $a cond msg about
                if {[catch {_condition $cond} tree]} { throw {VMDKIT SPEC VALUE} "line $ln: check: $tree" }
                if {![string is list $about]} { throw {VMDKIT SPEC VALUE} "line $ln: check: its parameters are a list of names" }
                dict lappend s checks [dict create condition [_fold $cond] message [_fold $msg] tree $tree params [lrange $about 0 end]]
                dict lappend lines check [list $ln]
            }
        }
    }
    foreach {f v} [list name $name title $title category $category] {
        if {$v eq ""} continue
        if {$f in $once} { throw {VMDKIT SPEC VALUE} "the $f is given twice: in the text and as -$f" }
        dict set s $f $v
    }
    list $s $lines
}

#---------------------------------------------------------------------------
# Conditions (the check statement): compare, and, or, not, parentheses
#---------------------------------------------------------------------------

# The tokens of a condition: {op x} {num x} {str x} {name x}.
proc ::vmdkit::spec::_tokens {src} {
    set out {}
    set i 0; set n [string length $src]
    while {$i < $n} {
        set rest [string range $src $i end]
        if {[regexp {^\s+} $rest m]} {
        } elseif {[regexp {^(?:<=|>=|==|!=|<|>|\(|\))} $rest m]} {
            lappend out [list op $m]
        } elseif {[regexp {^[-+]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][-+]?[0-9]+)?} $rest m]} {
            lappend out [list num [::vmdkit::num::decimal $m]]
        } elseif {[regexp {^[a-z][a-z0-9_]*} $rest m]} {
            if {$m in {and or not given}} { lappend out [list op $m] } else { lappend out [list name $m] }
        } elseif {[regexp {^"([^"]*)"} $rest m s]} {
            lappend out [list str $s]
        } else {
            throw {VMDKIT SPEC VALUE} "\"[string range $rest 0 11]\" is not part of a condition (parameters, numbers, \"text\", < <= > >= == !=, given, and, or, not, parentheses)"
        }
        incr i [string length $m]
    }
    return $out
}
# A condition as a tree: {or A B} {and A B} {not A} {cmp op a b}
# {given name}, and the values {num x} {str x} {name x}.
proc ::vmdkit::spec::_condition {src} {
    set toks [_tokens $src]
    if {![llength $toks]} { throw {VMDKIT SPEC VALUE} "the condition is empty" }
    set at 0
    set tree [_or $toks at]
    if {$at < [llength $toks]} {
        throw {VMDKIT SPEC VALUE} "\"[lindex $toks $at 1]\" comes after the condition's end"
    }
    return $tree
}
proc ::vmdkit::spec::_peek {toks at} {
    if {$at >= [llength $toks]} { return {end ""} }
    lindex $toks $at
}
proc ::vmdkit::spec::_or {toks atv} {
    upvar 1 $atv at
    set l [_and $toks at]
    while {[_peek $toks $at] eq {op or}} { incr at; set l [list or $l [_and $toks at]] }
    return $l
}
proc ::vmdkit::spec::_and {toks atv} {
    upvar 1 $atv at
    set l [_not $toks at]
    while {[_peek $toks $at] eq {op and}} { incr at; set l [list and $l [_not $toks at]] }
    return $l
}
proc ::vmdkit::spec::_not {toks atv} {
    upvar 1 $atv at
    set t [_peek $toks $at]
    if {$t eq {op not}} { incr at; return [list not [_not $toks at]] }
    if {$t eq {op given}} {
        incr at
        set n [_peek $toks $at]
        if {[lindex $n 0] ne "name"} { throw {VMDKIT SPEC VALUE} "given takes a parameter's name" }
        incr at
        return [list given [lindex $n 1]]
    }
    if {$t eq {op (}} {
        incr at
        set e [_or $toks at]
        if {[_peek $toks $at] ne {op )}} { throw {VMDKIT SPEC VALUE} "a parenthesis is not closed" }
        incr at
        return $e
    }
    set a [_operand $toks at]
    set t [_peek $toks $at]
    if {[lindex $t 0] eq "op" && [lindex $t 1] in {< <= > >= == !=}} {
        incr at
        return [list cmp [lindex $t 1] $a [_operand $toks at]]
    }
    return $a
}
proc ::vmdkit::spec::_operand {toks atv} {
    upvar 1 $atv at
    set t [_peek $toks $at]
    if {[lindex $t 0] in {num str name}} { incr at; return $t }
    if {[lindex $t 0] eq "end"} { throw {VMDKIT SPEC VALUE} "a value is missing at the condition's end" }
    throw {VMDKIT SPEC VALUE} "a value is missing before \"[lindex $t 1]\""
}
# The parameters a condition compares (all 1: also those it asks whether
# they are given).
proc ::vmdkit::spec::_names {tree {all 0}} {
    switch -- [lindex $tree 0] {
        or - and { return [concat [_names [lindex $tree 1] $all] [_names [lindex $tree 2] $all]] }
        not { return [_names [lindex $tree 1] $all] }
        cmp { return [concat [_names [lindex $tree 2] $all] [_names [lindex $tree 3] $all]] }
        name { return [list [lindex $tree 1]] }
        given { if {$all} { return [list [lindex $tree 1]] } }
    }
    return {}
}
# Does a check hold for the parameters' values? (A check comparing a
# parameter with no value holds: it is not checked; given asks.)
proc ::vmdkit::spec::_holds {c P} {
    set tree [dict get $c tree]
    foreach n [_names $tree] {
        if {![dict exists $P $n] || [_none [dict get $P $n]]} { return 1 }
    }
    _true $tree $P
}
proc ::vmdkit::spec::_true {tree P} {
    switch -- [lindex $tree 0] {
        or { return [expr {[_true [lindex $tree 1] $P] || [_true [lindex $tree 2] $P]}] }
        and { return [expr {[_true [lindex $tree 1] $P] && [_true [lindex $tree 2] $P]}] }
        not { return [expr {![_true [lindex $tree 1] $P]}] }
        name { return [string is true -strict [dict get $P [lindex $tree 1]]] }
        given {
            set n [lindex $tree 1]
            return [expr {[dict exists $P $n] && ![_none [dict get $P $n]]}]
        }
        cmp {
            lassign $tree - op a b
            set x [_operand_value $a $P]; set y [_operand_value $b $P]
            if {[::vmdkit::num::isnum $x] && [::vmdkit::num::isnum $y]} {
                set x [::vmdkit::num::dec $x]; set y [::vmdkit::num::dec $y]
                switch -- $op {
                    < { return [expr {$x < $y}] }
                    <= { return [expr {$x <= $y}] }
                    > { return [expr {$x > $y}] }
                    >= { return [expr {$x >= $y}] }
                    == { return [expr {$x == $y}] }
                    != { return [expr {$x != $y}] }
                }
            }
            set k [string compare $x $y]
            switch -- $op {
                < { return [expr {$k < 0}] }
                <= { return [expr {$k <= 0}] }
                > { return [expr {$k > 0}] }
                >= { return [expr {$k >= 0}] }
                == { return [expr {$k == 0}] }
                != { return [expr {$k != 0}] }
            }
        }
    }
    return 0
}
proc ::vmdkit::spec::_operand_value {v P} {
    if {[lindex $v 0] eq "name"} { return [dict get $P [lindex $v 1]] }
    lindex $v 1
}

#---------------------------------------------------------------------------
# What is wrong with a spec
#---------------------------------------------------------------------------

# Characters no one-line text may hold: line breaks and the other control
# characters (a lone CR would read back as a line break; tabs are fine).
proc ::vmdkit::spec::_controls {s} { regexp {[\x00-\x08\x0a-\x1f\x7f]} $s }
proc ::vmdkit::spec::_why_controls {s} {
    if {[string match "*\n*" $s] || [string match "*\r*" $s]} { return "has a line break" }
    if {[_controls $s]} { return "has a control character" }
    return ""
}
proc ::vmdkit::spec::_is_name {s} { regexp {^[a-z][a-z0-9_]{0,31}$} $s }

# The rules a host adds: categories, tasks, port kinds, reserved parameter
# names, the references known ({} or "": any).
proc ::vmdkit::spec::_rules {call rules} {
    variable port_kinds
    set r [dict create categories {} tasks {} port_kinds $port_kinds reserved {} references {}]
    if {[catch {dict size $rules}]} { ::vmdkit::fail {SPEC USAGE} $call "-rules is a dict: [join [dict keys $r] {, }]" }
    dict for {k v} $rules {
        if {![dict exists $r $k]} { ::vmdkit::fail {SPEC USAGE} $call "-rules has no \"$k\"; it has [join [dict keys $r] {, }]" }
        if {![string is list $v]} { ::vmdkit::fail {SPEC USAGE} $call "-rules: $k is a list" }
        dict set r $k $v
    }
    return $r
}

# The problems of a spec read: a list of sentences (none: it is fine).
proc ::vmdkit::spec::_problems {s lines rules} {
    variable kinds; variable keys; variable groups
    set out {}
    set at [list ::apply {{lines key} {
        if {[dict exists $lines $key]} { return "line [lindex [dict get $lines $key] 0]: " }
        return ""
    }}]
    set name [dict get $s name]
    if {$name eq ""} {
        lappend out "it needs a name (a name statement, or -name)"
    } elseif {![_is_name $name]} {
        lappend out "\"$name\" is not a name: a lowercase letter, then lowercase letters, digits or _ (at most 32)"
    }
    set cats [dict get $rules categories]
    set cat [dict get $s category]
    if {[llength $cats] && $cat ni $cats} {
        if {$cat eq ""} {
            lappend out "it needs a category: one of [join $cats {, }]"
        } else {
            lappend out "category \"$cat\" is not one of [join $cats {, }]"
        }
    } elseif {[_controls $cat]} {
        lappend out "its category is one line"
    }
    set title [dict get $s title]
    if {[string trim $title] eq "" || [string length $title] > 40 || [_controls $title]} {
        lappend out "its title must be one line of 1 to 40 characters"
    }
    set v [dict get $s version]
    if {$v ne "" && ![regexp {^[A-Za-z0-9][A-Za-z0-9._+-]{0,31}$} $v]} {
        lappend out "its version is letters, digits, . - _ or + (at most 32), not \"$v\""
    }
    if {[dict get $s help] eq ""} { lappend out "it needs a help statement: what it does, in what units" }
    foreach dir {inputs outputs} key {in out} {
        set seen {}
        foreach pd [dict get $s $dir] {
            set port [dict get $pd port]
            set w "[{*}$at $lines $key:$port][string range $dir 0 end-1] $port"
            if {![_is_name $port]} { lappend out "[{*}$at $lines $key:$port]port \"$port\" is not a name (lowercase letters, digits, _)"; continue }
            if {$port in $seen} { lappend out "[{*}$at $lines $key:$port]two [string range $dir 0 end-1]s named $port" }
            lappend seen $port
            if {[dict get $pd kind] ni [dict get $rules port_kinds]} {
                lappend out "$w: kind \"[dict get $pd kind]\" is not [_or_words [dict get $rules port_kinds]]"
            }
            if {[string trim [dict get $pd title]] eq ""} { lappend out "$w needs a title" }
            if {[_controls [dict get $pd title]]} { lappend out "$w: its title is one line" }
            if {$dir eq "inputs" && [dict get $pd optional] ni {0 1}} { lappend out "$w: optional must be 0 or 1" }
            if {$dir eq "outputs"} {
                foreach c [dict get $pd columns] {
                    if {[string trim $c] eq "" || [_controls $c]} { lappend out "$w: a column's name is one line, not empty" }
                }
                # (a column named after a parameter: one that names something,
                # and, beside columns of fixed names, a suffix for when its
                # value is one of them; since 0.7.1)
                set fixed [lmap c [dict get $pd columns] { if {[regexp {^<[a-z][a-z0-9_]*>$} $c]} continue; set c }]
                foreach c [dict get $pd columns] {
                    if {![regexp {^<([a-z][a-z0-9_]*)>$} $c -> pn]} continue
                    if {![dict exists $s params $pn]} { lappend out "$w: column $c names no parameter \"$pn\""; continue }
                    set pk [dict get $s params $pn kind]
                    if {$pk in {int float bool choices}} {
                        set an a
                        if {$pk eq "int"} { set an an }
                        lappend out "$w: column $c: $pn is $an $pk parameter: a column is named after a word (a column, a text, a choice)"
                    }
                    if {![dict exists $pd about $c suffix]} {
                        if {[llength $fixed]} { lappend out "$w: column $c: beside columns of fixed names ([join $fixed {, }]) it needs a suffix, for when its value is one of them" }
                    } else {
                        set sf [dict get $pd about $c suffix]
                        foreach f $fixed {
                            if {"$f$sf" in $fixed} { lappend out "$w: column $c: its suffix $sf makes $f$sf of $f, a column of its own" }
                        }
                    }
                }
                dict for {c ab} [dict get $pd about] {
                    dict for {k t} $ab { if {[_controls $t]} { lappend out "$w: column $c: its $k is one line" } }
                    if {[dict exists $ab when] && ![dict exists $s params [dict get $ab when]]} {
                        lappend out "$w: column $c: when names no parameter \"[dict get $ab when]\""
                    }
                    if {[dict exists $ab suffix]} {
                        if {![regexp {^<[a-z][a-z0-9_]*>$} $c]} {
                            lappend out "$w: column $c: suffix is for a column named after a parameter (<name>)"
                        } elseif {![regexp {^[A-Za-z0-9_]+$} [dict get $ab suffix]]} {
                            lappend out "$w: column $c: its suffix is letters, digits and _, not \"[dict get $ab suffix]\""
                        }
                    }
                }
            }
        }
    }
    # the frame parameters come together (the frames statement)
    set fr [lmap n {first last step} { if {![dict exists $s params $n]} continue; set n }]
    if {[llength $fr] && [llength $fr] < 3} { lappend out "first, last and step come together (the frames statement)" }
    if {[dict get $s readframes] && [llength $fr] < 3} { lappend out "readframes needs the frame parameters (first, last, step)" }
    dict for {n p} [dict get $s params] {
        set w "[{*}$at $lines param:$n]parameter $n"
        if {![_is_name $n]} { lappend out "[{*}$at $lines param:$n]parameter \"$n\" is not a name (lowercase letters, digits, _)"; continue }
        if {$n in [dict get $rules reserved]} { lappend out "$w: the name is taken (the host's own)" }
        set k [dict get $p kind]
        if {![dict exists $kinds $k]} { lappend out "$w: kind \"$k\" is not one of [join [dict keys $kinds] {, }]"; continue }
        if {[string trim [dict get $p title]] eq ""} { lappend out "$w needs a title" }
        if {[dict get $p help] eq ""} { lappend out "$w needs a help text" }
        foreach f {title unit empty} {
            if {[dict exists $p $f] && [_controls [dict get $p $f]]} { lappend out "$w: its $f is one line" }
        }
        dict for {key val} $p {
            # (every parameter has a unit, "" when none is given)
            if {![dict exists $keys $key] || ($key eq "unit" && $val eq "")} continue
            set ks [lindex [dict get $keys $key] 0]
            if {[llength $ks] && $k ni $ks} { lappend out "$w: $key is for [_or_words $ks] parameters, not $k" }
        }
        foreach f {required list files pairs palette} {
            if {[dict exists $p $f] && [dict get $p $f] ni {0 1}} { lappend out "$w: $f is 0 or 1" }
        }
        if {[dict exists $p also] && ![string is list [dict get $p also]]} { lappend out "$w: also is a list of words" }
        if {[dict exists $p palette] && [dict get $p palette] eq "1" && [dict exists $p values] && [info commands ::vmdkit::palettes::exists] ne ""} {
            foreach x [dict get $p values] {
                if {![::vmdkit::palettes::exists $x]} { lappend out "$w: palette 1, but $x is not a palette (vmdkit palettes names)" }
            }
        }
        if {[dict exists $p column_when]} {
            set cw [dict get $p column_when]
            if {![string is list $cw] || [llength $cw] != 2} {
                lappend out "$w: column_when is {parameter value}"
            } elseif {![dict exists $s params [lindex $cw 0]]} {
                lappend out "$w: column_when names no parameter \"[lindex $cw 0]\""
            }
        }
        if {[dict exists $p shown]} {
            if {[catch {shown_clauses [dict get $p shown]} clauses]} {
                lappend out "$w: shown is {parameter value …}"
            } else {
                foreach cl $clauses {
                    foreach cond $cl {
                        lassign $cond on neg want
                        if {$on eq $n} {
                            lappend out "$w: shown names the parameter itself"
                        } elseif {![dict exists $s params $on]} {
                            lappend out "$w: shown names no parameter \"$on\""
                        } else {
                            set q [dict get $s params $on]
                            foreach x $want {
                                if {[dict get $q kind] in {choice choices} && [dict exists $q values] && $x ni [dict get $q values]} {
                                    lappend out "$w: shown: $x is not a value of $on"
                                } elseif {[dict get $q kind] eq "bool" && $x ni {0 1}} {
                                    lappend out "$w: shown: $on is 0 or 1, not $x"
                                }
                            }
                        }
                    }
                }
            }
        }
        if {[dict exists $p one_each]} {
            set oe [dict get $p one_each]
            if {![dict exists $s params $oe]} {
                lappend out "$w: one_each names no parameter \"$oe\""
            } elseif {!([dict exists $s params $oe files] && [dict get $s params $oe files] eq "1")} {
                lappend out "$w: one_each names a parameter of files (files 1), not $oe"
            }
        }
        if {[dict exists $p values] && ![string is list [dict get $p values]]} {
            lappend out "$w: its values must be a list"
        } elseif {$k in {choice choices} && (![dict exists $p values] || ![llength [dict get $p values]])} {
            if {$k eq "choice"} { lappend out "$w: a choice needs values" } else { lappend out "$w: a choices parameter needs values" }
        } elseif {$k eq "choices" && [llength [lsort -unique [dict get $p values]]] != [llength [dict get $p values]]} {
            lappend out "$w: its values are each given once"
        }
        if {[dict exists $p labels]} {
            if {[catch {dict size [dict get $p labels]}] || ![string is list [dict get $p labels]]} {
                lappend out "$w: its labels are value label pairs"
            } elseif {[dict exists $p values] && [string is list [dict get $p values]]} {
                set extra [lmap x [dict keys [dict get $p labels]] { if {$x in [dict get $p values]} continue; set x }]
                if {[llength $extra]} { lappend out "$w: labels for values it does not take: [join $extra {, }]" }
            }
        }
        if {[dict get $p group] ni $groups} { lappend out "$w: group must be \"\", frames or more" }
        foreach b {min max} {
            if {$k eq "choices" && [dict exists $p $b] && [catch {::vmdkit::num::whole [dict get $p $b] -min 0}]} {
                lappend out "$w: $b is how many are chosen: a whole number, 0 or more"
            } elseif {[dict exists $p $b] && ![::vmdkit::num::isnum [dict get $p $b]]} {
                lappend out "$w: $b must be a number"
            }
        }
        if {[dict exists $p min] && [dict exists $p max] && [::vmdkit::num::isnum [dict get $p min]] &&
                [::vmdkit::num::isnum [dict get $p max]] && [::vmdkit::num::dec [dict get $p min]] > [::vmdkit::num::dec [dict get $p max]]} {
            lappend out "$w: min is above max"
        }
        if {[dict exists $p extensions]} {
            set ex [dict get $p extensions]
            if {![string is list $ex] || ![llength $ex] || [llength [lmap e $ex { if {[regexp {^\.[A-Za-z0-9_]+$} $e]} continue; set e }]]} {
                lappend out "$w: its extensions are a list as {.csv .tsv}"
            }
        }
        # (the default: checked as any value is)
        if {[catch {_why $p [dict get $p default]} why]} { set why "cannot be checked ($why)" }
        if {$why ne ""} { lappend out "$w: its default \"[dict get $p default]\" $why" }
    }
    set tasks [dict get $rules tasks]
    foreach t [dict get $s tasks] {
        if {[llength $tasks] && $t ni $tasks} {
            lappend out "task \"$t\" is not one of [join $tasks {, }]"
        } elseif {![_is_name $t]} {
            lappend out "task \"$t\" is not a name (lowercase letters, digits, _)"
        }
    }
    set refs [dict get $rules references]
    foreach c [dict get $s cites] {
        if {![regexp {^[a-z][a-z0-9_]*$} $c]} {
            lappend out "cite: \"$c\" is not a reference's key (lowercase letters, digits, _)"
        } elseif {[llength $refs] && $c ni $refs} {
            lappend out "cite: no reference \"$c\" is known (add it with vmdkit record reference, after checking it)"
        }
    }
    set i 0
    foreach c [dict get $s checks] {
        set w "check \{[dict get $c condition]\}"
        if {[dict exists $lines check]} { set w "line [lindex [dict get $lines check] $i]: $w" }
        incr i
        if {[dict get $c message] eq "" || [_controls [dict get $c message]]} { lappend out "$w: its message is one line, not empty" }
        foreach n [lsort -unique [_names [dict get $c tree] 1]] {
            if {![dict exists $s params $n]} { lappend out "$w: it names no parameter \"$n\"" }
        }
        foreach n [dict get $c params] {
            if {![dict exists $s params $n]} { lappend out "$w: it is about no parameter \"$n\"" }
        }
        foreach why [_typed [dict get $c tree] [dict get $s params]] { lappend out "$w: $why" }
    }
    foreach d [dict get $s deviations] {
        if {$d eq ""} { lappend out "a deviation is a sentence, not empty" }
    }
    set fr [dict get $s scene_frame]
    if {$fr ne ""} {
        set w "[{*}$at $lines scene]scene $fr"
        if {![dict exists $s params $fr]} {
            lappend out "$w: there is no parameter $fr"
        } elseif {[dict get $s params $fr kind] ne "int"} {
            lappend out "$w: the frame is an int parameter, not [dict get $s params $fr kind]"
        }
    }
    return $out
}
# "a, b or c"
proc ::vmdkit::spec::_or_words {l} {
    if {[llength $l] < 2} { return [join $l] }
    return "[join [lrange $l 0 end-1] {, }] or [lindex $l end]"
}
# What a condition compares that it cannot: an order of text, a value
# alone that is not on or off.
proc ::vmdkit::spec::_typed {tree params} {
    set out {}
    set num [list ::apply {{v params} {
        switch -- [lindex $v 0] {
            num { return 1 }
            str { return 0 }
            name {
                set n [lindex $v 1]
                if {![dict exists $params $n]} { return 1 }
                return [expr {[dict get $params $n kind] in {int float bool}}]
            }
        }
        return 0
    }}]
    switch -- [lindex $tree 0] {
        or - and { return [concat [_typed [lindex $tree 1] $params] [_typed [lindex $tree 2] $params]] }
        not { return [_typed [lindex $tree 1] $params] }
        cmp {
            lassign $tree - op a b
            if {$op in {< <= > >=}} {
                foreach v [list $a $b] {
                    if {![{*}$num $v $params]} { lappend out "[lindex $v 1] is not a number, and $op orders numbers" }
                }
            }
            return $out
        }
        name {
            set n [lindex $tree 1]
            if {[dict exists $params $n] && [dict get $params $n kind] ne "bool"} {
                return [list "$n alone is a condition only when it is on or off (a bool parameter)"]
            }
            return {}
        }
        num - str { return [list "[lindex $tree 1] alone is not a condition"] }
        given { return {} }
    }
    return {}
}

#---------------------------------------------------------------------------
# Values
#---------------------------------------------------------------------------

# A decimal number as written, without leading zeros (010 is ten, never an
# octal eight), finite and within 1e300: {1 number}, else {0 ""}.
proc ::vmdkit::spec::_decimal {v} {
    if {[catch {::vmdkit::num::decimal $v} d]} { return {0 ""} }
    if {abs([::vmdkit::num::dec $d]) > 1e300} { return {0 ""} }
    list 1 $d
}
# A whole number (|v| < 2^31, so that every Tcl reads it alike): {1 n},
# else {0 ""}.
proc ::vmdkit::spec::_whole {v} {
    if {[catch {::vmdkit::num::whole $v} d]} { return {0 ""} }
    list 1 $d
}
proc ::vmdkit::spec::_none {v} { ::vmdkit::num::blank $v }

# "" when a value suits the parameter p (its dict), else why not. An empty
# value is always taken here ("not given"): required is checked apart.
proc ::vmdkit::spec::_why {p value} {
    set kind [dict get $p kind]
    # (choices: none chosen is a value, held to min like any count)
    if {$kind eq "choices" && [_none $value]} { return [_count $p 0] }
    if {[_none $value]} { return "" }
    # (a computed number, for a number: checked as one, keeping no text)
    set pure [::vmdkit::num::_pure $value]
    if {$pure ne "" && $kind in {int float}} {
        if {$kind eq "int" && $pure ne "int"} { return "must be a whole number" }
        if {$kind eq "int" && abs($value) > 2147483647} { return "is too large" }
        if {$kind eq "float" && (![::vmdkit::num::isnum $value] || abs($value) > 1e300)} { return "must be a number" }
        return [_range $p $value]
    }
    if {[string length $value] > 4096} { return "is too long" }
    if {$kind ne "columns"} {
        set why [_why_controls $value]
        if {$why ne ""} { return $why }
    }
    switch -- $kind {
        "text" - selection - file - outfile - column {
            if {[dict exists $p list] && [dict get $p list] && ![string is list $value]} {
                return "is not a list of words (unbalanced braces or quotes)"
            }
            if {[dict exists $p extensions] && $kind ne "column"} {
                set names [list $value]
                if {[dict exists $p list] && [dict get $p list]} { set names $value }
                set ex [lmap e [dict get $p extensions] { string tolower $e }]
                foreach f $names {
                    # (a name filled in per member of a set, {system}: judged then)
                    if {[regexp {\{[^{}]*\}} $f]} continue
                    if {[string tolower [file extension $f]] ni $ex} { return "must end in [_or_words [dict get $p extensions]]" }
                }
            }
            return ""
        }
        "mol" {
            if {[string is entier -strict $value] && [string index [string trim $value] 0] eq "-"} {
                return "must be top, a molecule number or a name"
            }
            return ""
        }
        columns {
            if {![string is list $value]} { return "must be a list of column names" }
            foreach c $value {
                set why [_why_controls $c]
                if {$why ne ""} { return $why }
            }
            if {[dict exists $p pairs] && [dict get $p pairs] && [llength $value] % 2} {
                return "takes pairs of names (old new …), not [llength $value] names"
            }
            return ""
        }
        bool {
            if {[string tolower [string trim $value]] ni {0 1 true false yes no on off}} { return "must be on or off (1 or 0)" }
            return ""
        }
        int {
            if {![regexp {^\s*[-+]?[0-9]+\s*$} $value]} { return "must be a whole number" }
            lassign [_whole $value] ok v
            if {!$ok} { return "is too large" }
            return [_range $p $v]
        }
        float {
            lassign [_decimal $value] ok v
            if {!$ok} { return "must be a number" }
            return [_range $p $v]
        }
        choice {
            set vals [dict get $p values]
            if {$value ni $vals} { return "must be one of [join $vals {, }]" }
            return ""
        }
        choices {
            if {![string is list $value]} { return "must be a list of [join [dict get $p values] {, }]" }
            set vals [dict get $p values]
            set other [lmap v $value { if {$v in $vals} continue; set v }]
            if {[llength $other]} {
                set them is; if {[llength $other] > 1} { set them are }
                return "takes [join $vals {, }]: [join $other {, }] $them not one of them"
            }
            return [_count $p [llength [lsort -unique $value]]]
        }
    }
    return "has an unknown kind"
}
# How many choices are chosen, against min and max: "" or what is wrong.
# (a min or max that is no count is the spec's problem, said apart)
proc ::vmdkit::spec::_count {p n} {
    if {[dict exists $p min] && ![catch {::vmdkit::num::whole [dict get $p min] -min 0} lo] && $n < $lo} {
        return "must have at least $lo chosen"
    }
    if {[dict exists $p max] && ![catch {::vmdkit::num::whole [dict get $p max] -min 0} hi] && $n > $hi} {
        return "must have at most $hi chosen"
    }
    return ""
}
proc ::vmdkit::spec::_range {p v} {
    set v [::vmdkit::num::dec $v]
    if {[dict exists $p min] && $v < [::vmdkit::num::dec [dict get $p min]]} { return "must be at least [dict get $p min]" }
    if {[dict exists $p max] && $v > [::vmdkit::num::dec [dict get $p max]]} { return "must be at most [dict get $p max]" }
    return ""
}

# The value as it is kept: booleans 0/1, whole numbers in decimal, numbers
# without leading zeros, lists of columns as canonical lists; others as
# given, without the spaces at their ends. Empty: for a number, an on/off
# value or a choice, the default (a run never has an empty one).
proc ::vmdkit::spec::_norm {p value} {
    set kind [dict get $p kind]
    if {[::vmdkit::num::_pure $value] ne "" && $kind in {int float}} {
        # (out of bounds: "", as for text; the bound asked first, as an
        # error's message would give the number a text form)
        if {$kind eq "int"} {
            if {[::vmdkit::num::_pure $value] ne "int" || abs($value) > 2147483647} { return "" }
            return $value
        }
        if {![::vmdkit::num::isnum $value] || abs($value) > 1e300} { return "" }
        return $value
    }
    if {$kind ni [list text selection]} { set value [string trim $value] }
    if {[_none $value] && $kind in {int float bool choice}} { return [dict get $p default] }
    if {[_none $value]} { return "" }
    switch -- $kind {
        bool {
            if {[string tolower $value] in {1 true yes on}} { return 1 }
            return 0
        }
        int { return [lindex [_whole $value] 1] }
        float { return [lindex [_decimal $value] 1] }
        columns { return [lrange $value 0 end] }
        "text" - selection { return [string trim $value] }
        choices {
            # (in the values' order, each once; unchecked: as it is when it
            # is not a list)
            if {![string is list $value]} { return $value }
            return [lmap v [dict get $p values] { if {$v ni $value} continue; set v }]
        }
    }
    return $value
}

#---------------------------------------------------------------------------
# The public commands
#---------------------------------------------------------------------------

proc ::vmdkit::spec::_parse_opts {call argv} {
    set o [::vmdkit::opts SPEC $call {-name "" -title "" -category "" -rules {}} $argv]
    dict set o -rules [_rules $call [dict get $o -rules]]
    return $o
}

# A spec from its text: checked; an error (VALUE) says every problem.
# -name, -title, -category: given here, not in the text; -rules: what a
# host adds (categories, tasks, port_kinds, reserved, references).
proc ::vmdkit::spec::parse {src args} {
    set call "vmdkit spec parse"
    set o [_parse_opts $call $args]
    if {[catch {_read $src [dict get $o -name] [dict get $o -title] [dict get $o -category]} r opts]} {
        if {[lrange [dict get $opts -errorcode] 0 1] eq {VMDKIT SPEC}} { ::vmdkit::fail {SPEC VALUE} $call $r }
        return -options $opts $r
    }
    lassign $r s lines
    set problems [_problems $s $lines [dict get $o -rules]]
    if {[llength $problems]} {
        set who [dict get $s name]
        if {$who eq ""} { set who "the spec" }
        ::vmdkit::fail {SPEC VALUE} $call "$who: [join $problems {; }]"
    }
    return $s
}

# What is wrong with a spec's text: a list of sentences (none: it is fine).
# The options of parse.
proc ::vmdkit::spec::lint {src args} {
    set call "vmdkit spec lint"
    set o [_parse_opts $call $args]
    if {[catch {_read $src [dict get $o -name] [dict get $o -title] [dict get $o -category]} r opts]} {
        if {[lrange [dict get $opts -errorcode] 0 1] eq {VMDKIT SPEC}} { return [list $r] }
        return -options $opts $r
    }
    lassign $r s lines
    _problems $s $lines [dict get $o -rules]
}

# Is v a spec (made by parse)?
proc ::vmdkit::spec::is {v} {
    if {[catch {dict get $v kind} k] || $k ne "spec"} { return 0 }
    foreach f {name title help inputs outputs params checks} { if {![dict exists $v $f]} { return 0 } }
    return 1
}
proc ::vmdkit::spec::_spec {call s} {
    if {![is $s]} { ::vmdkit::fail {SPEC VALUE} $call "not a spec (make one with vmdkit spec parse)" }
}
proc ::vmdkit::spec::_p {call s name} {
    if {![dict exists $s params $name]} {
        set have [dict keys [dict get $s params]]
        if {![llength $have]} { ::vmdkit::fail {SPEC VALUE} $call "[dict get $s name] has no parameters (given \"$name\")" }
        ::vmdkit::fail {SPEC VALUE} $call "[dict get $s name] has no parameter \"$name\" (it has: [join $have {, }])"
    }
    dict get $s params $name
}

# The names of a spec's parameters, in order.
proc ::vmdkit::spec::params {s} {
    _spec "vmdkit spec params" $s
    dict keys [dict get $s params]
}
# A parameter's dict, or one of its keys.
proc ::vmdkit::spec::param {s name {key ""}} {
    set call "vmdkit spec param"
    _spec $call $s
    set p [_p $call $s $name]
    if {$key eq ""} { return $p }
    if {![dict exists $p $key]} { ::vmdkit::fail {SPEC VALUE} $call "parameter $name has no $key (it has: [join [dict keys $p] {, }])" }
    dict get $p $key
}
# Every parameter's default: name -> default.
proc ::vmdkit::spec::defaults {s} {
    _spec "vmdkit spec defaults" $s
    set out [dict create]
    dict for {n p} [dict get $s params] { dict set out $n [dict get $p default] }
    return $out
}
# A port: dir in or out; its dict.
proc ::vmdkit::spec::port {s dir port} {
    set call "vmdkit spec port"
    _spec $call $s
    _port $call $s $dir $port
}
proc ::vmdkit::spec::_port {call s dir port} {
    if {$dir ni {in out}} { ::vmdkit::fail {SPEC USAGE} $call "a port is in or out, not \"$dir\"" }
    set list [dict get $s [dict get {in inputs out outputs} $dir]]
    foreach pd $list { if {[dict get $pd port] eq $port} { return $pd } }
    set word [dict get {in input out output} $dir]
    if {![llength $list]} { ::vmdkit::fail {SPEC VALUE} $call "[dict get $s name] has no ${word}s (given \"$port\")" }
    ::vmdkit::fail {SPEC VALUE} $call "[dict get $s name] has no $word \"$port\" (it has: [join [lmap pd $list { dict get $pd port }] {, }])"
}
# The columns of a table output, the parameters' values P given: <name>
# is the value of the parameter name, left out when it is empty, with its
# suffix after it when it names another of the port's columns, and _2 when
# it names a column before it; a column with when P is there only when the
# parameter P is given. (A table of several systems may have a first
# column system before them: the host's check allows it, columns does not
# add it.)
proc ::vmdkit::spec::columns {s port {P {}}} {
    set call "vmdkit spec columns"
    _spec $call $s
    if {[catch {dict size $P}]} { ::vmdkit::fail {SPEC USAGE} $call "the values are a dict, name value ..." }
    set pd [_port $call $s out $port]
    # (the port's own names: those not named after a parameter)
    set own [lmap c [dict get $pd columns] { if {[regexp {^<[a-z][a-z0-9_]*>$} $c]} continue; set c }]
    set out {}
    foreach c [dict get $pd columns] {
        if {[dict exists $pd about $c when]} {
            set n [dict get $pd about $c when]
            set v ""
            if {[dict exists $P $n]} { set v [dict get $P $n] } elseif {[dict exists $s params $n]} { set v [dict get $s params $n default] }
            if {[_none $v]} continue
        }
        if {[regexp {^<([a-z][a-z0-9_]*)>$} $c -> n] && [dict exists $s params $n]} {
            set v ""
            if {[dict exists $P $n]} { set v [dict get $P $n] } else { set v [dict get $s params $n default] }
            if {[_none $v]} continue
            if {[dict exists $pd about $c suffix] && $v in $own} { append v [dict get $pd about $c suffix] }
            if {$v in $out} { append v _2 }
            lappend out $v
        } else {
            lappend out $c
        }
    }
    return $out
}

# "" when value suits the parameter, else why not ("must be a whole
# number"); an empty value is taken (not given).
proc ::vmdkit::spec::why {s name value} {
    set call "vmdkit spec why"
    _spec $call $s
    _why [_p $call $s $name] $value
}
# The value as kept (see _norm), unchecked.
proc ::vmdkit::spec::normalize {s name value} {
    set call "vmdkit spec normalize"
    _spec $call $s
    _norm [_p $call $s $name] $value
}
# A value checked then kept; an error (VALUE) says what is wrong, as
# "Reference frame must be a whole number".
proc ::vmdkit::spec::value {s name value} {
    set call "vmdkit spec value"
    _spec $call $s
    set p [_p $call $s $name]
    if {[dict get $p kind] ni [list text selection]} { set value [string trim $value] }
    set why [_why $p $value]
    if {$why ne ""} { ::vmdkit::fail {SPEC VALUE} $call "[dict get $p title] $why" }
    _norm $p $value
}
# What is wrong with a set of values (a dict name -> value; those left
# out are not given): a list of {name message}, name "" for a check.
proc ::vmdkit::spec::problems {s P} {
    set call "vmdkit spec problems"
    _spec $call $s
    if {[catch {dict size $P}]} { ::vmdkit::fail {SPEC USAGE} $call "the values are a dict, name value ..." }
    set out {}
    dict for {n v} $P {
        if {![dict exists $s params $n]} { lappend out [list $n "there is no parameter \"$n\""] }
    }
    set kept [dict create]
    dict for {n p} [dict get $s params] {
        # (left out: its default, of any kind; given empty: not given)
        set v [dict get $p default]
        if {[dict exists $P $n]} { set v [dict get $P $n] }
        if {[dict get $p kind] ni [list text selection]} { set v [string trim $v] }
        set why [_why $p $v]
        if {$why ne ""} { lappend out [list $n "[dict get $p title] $why"]; continue }
        set nv [_norm $p $v]
        if {[dict get $p required] && [_none $nv]} { lappend out [list $n "[dict get $p title] must be given"]; continue }
        dict set kept $n $nv
    }
    if {![llength $out]} {
        foreach c [dict get $s checks] {
            if {[_holds $c $kept]} continue
            # (a check about parameters: the first names where a host shows
            # it, all of them after the message)
            set about [dict get $c params]
            if {[llength $about]} {
                lappend out [list [lindex $about 0] [dict get $c message] $about]
            } else {
                lappend out [list "" [dict get $c message]]
            }
        }
    }
    return $out
}

# A parameter's shown, read (since 0.9.2): its clauses, any of which shows
# the field, each a list of conditions all of which hold, each {param not
# values} (not 1: the parameter has none of the values). The words: a
# parameter, "not" or none, its values; conditions joined by "and",
# clauses by "or" ({mode 3d}: one clause, one condition, as in 0.9.1). An
# error when it is not that.
proc ::vmdkit::spec::shown_clauses {sh} {
    if {![string is list $sh] || [llength $sh] < 2} { error "shown is {parameter value …}" }
    set clauses {}; set clause {}; set cond {}
    foreach x [concat $sh or] {
        if {$x in {and or}} {
            set neg 0
            set on [lindex $cond 0]
            set want [lrange $cond 1 end]
            if {[lindex $want 0] eq "not"} { set neg 1; set want [lrange $want 1 end] }
            if {$on eq "" || $on eq "not" || ![llength $want]} { error "shown is {parameter value …}" }
            lappend clause [list $on $neg $want]
            set cond {}
            if {$x eq "or"} { lappend clauses $clause; set clause {} }
            continue
        }
        lappend cond $x
    }
    return $clauses
}
# Does a field show, for values P (a dict, name -> value), by its shown?
# 1 when it has none.
proc ::vmdkit::spec::shows {p P} {
    if {![dict exists $p shown]} { return 1 }
    if {[catch {shown_clauses [dict get $p shown]} clauses]} { return 1 }
    foreach cl $clauses {
        set all 1
        foreach cond $cl {
            lassign $cond on neg want
            set hit 0
            if {[dict exists $P $on]} {
                foreach v [dict get $P $on] { if {$v in $want} { set hit 1; break } }
                # (a value of one word that is a list of several: as it is)
                if {!$hit && [dict get $P $on] in $want} { set hit 1 }
            }
            if {$neg} { set hit [expr {!$hit}] }
            if {!$hit} { set all 0; break }
        }
        if {$all} { return 1 }
    }
    return 0
}

# The words of a column or columns parameter's value that name columns of
# the input table: every word (a column: the value), the first of each pair
# (pairs 1), less the words it also takes (also); of a text parameter with
# column_when {param v}, its value when P's param is v (else none). For a
# host's check of the value against the input's columns.
proc ::vmdkit::spec::column_names {s name value {P {}}} {
    set call "vmdkit spec column_names"
    _spec $call $s
    set p [_p $call $s $name]
    set kind [dict get $p kind]
    if {$kind eq "text" && [dict exists $p column_when]} {
        # (a text that names a column when another parameter says so: P's
        # value of it, else its default; since 0.7.2)
        if {[catch {dict size $P}]} { ::vmdkit::fail {SPEC USAGE} $call "the values are a dict, name value ..." }
        lassign [dict get $p column_when] on want
        set have ""
        if {[dict exists $P $on]} { set have [dict get $P $on] } elseif {[dict exists $s params $on]} { set have [dict get $s params $on default] }
        if {$have ne $want || [_none $value]} { return {} }
        return [list [string trim $value]]
    }
    if {$kind ni {column columns}} { ::vmdkit::fail {SPEC VALUE} $call "parameter $name is of kind $kind, not column or columns (nor a text with column_when)" }
    if {[_none $value]} { return {} }
    if {$kind eq "column"} {
        set words [list [string trim $value]]
    } else {
        if {![string is list $value]} { ::vmdkit::fail {SPEC VALUE} $call "[dict get $p title] must be a list of column names" }
        set words [lrange $value 0 end]
        if {[dict exists $p pairs] && [dict get $p pairs]} { set words [lmap {a b} $words { set a }] }
    }
    set also {}
    if {[dict exists $p also]} { set also [dict get $p also] }
    lmap w $words { if {$w in $also} continue; set w }
}

# A command's options read: -name value pairs, every value checked and
# kept, the others their defaults, then the checks. A dict name -> value;
# errors (USAGE, VALUE) name the call (-call; by default the spec's name).
proc ::vmdkit::spec::values {s argv args} {
    set call "vmdkit spec values"
    _spec $call $s
    set o [::vmdkit::opts SPEC $call {-call ""} $args]
    set who [dict get $o -call]
    if {$who eq ""} { set who [dict get $s name] }
    _values $who $s $argv
}
proc ::vmdkit::spec::_values {who s argv} {
    set params [dict get $s params]
    set names [lmap n [dict keys $params] { string cat - $n }]
    if {[llength $argv] % 2} {
        if {![llength $names]} { ::vmdkit::fail {SPEC USAGE} $who "it takes no options" }
        ::vmdkit::fail {SPEC USAGE} $who "options come in pairs, -name value: [join $names {, }]"
    }
    set given [dict create]
    foreach {k v} $argv {
        set n [string range $k 1 end]
        if {[string index $k 0] ne "-" || ![dict exists $params $n]} {
            if {![llength $names]} { ::vmdkit::fail {SPEC USAGE} $who "it takes no options (given \"$k\")" }
            ::vmdkit::fail {SPEC USAGE} $who "there is no option \"$k\"; the options are [join $names {, }]"
        }
        if {[dict exists $given $n]} { ::vmdkit::fail {SPEC USAGE} $who "$k is given twice" }
        dict set given $n $v
    }
    set P [dict create]
    dict for {n p} $params {
        set v [dict get $p default]
        if {[dict exists $given $n]} { set v [dict get $given $n] }
        if {[dict get $p kind] ni [list text selection]} { set v [string trim $v] }
        set why [_why $p $v]
        if {$why ne ""} { ::vmdkit::fail {SPEC VALUE} $who "-$n: [dict get $p title] $why" }
        set nv [_norm $p $v]
        if {[dict get $p required] && [_none $nv]} { ::vmdkit::fail {SPEC VALUE} $who "-$n: [dict get $p title] must be given" }
        dict set P $n $nv
    }
    foreach c [dict get $s checks] {
        if {![_holds $c $P]} { ::vmdkit::fail {SPEC VALUE} $who [dict get $c message] }
    }
    return $P
}

# A command's words read: its inputs first, in order (an optional one may
# be given as "", or left out at the end), then its options. A dict
# {inputs {port value ...} params {name value ...}}.
proc ::vmdkit::spec::call {s argv args} {
    set c "vmdkit spec call"
    _spec $c $s
    set o [::vmdkit::opts SPEC $c {-call ""} $args]
    set who [dict get $o -call]
    if {$who eq ""} { set who [dict get $s name] }
    lassign [_call $who $s $argv] in P
    dict create inputs $in params $P
}
proc ::vmdkit::spec::_call {who s argv} {
    set in [dict create]
    set i 0
    foreach ip [dict get $s inputs] {
        set port [dict get $ip port]
        set w [lindex $argv $i]
        if {$i < [llength $argv] && !([string index $w 0] eq "-" && [dict exists $s params [string range $w 1 end]])} {
            dict set in $port $w
            incr i
        } elseif {[dict get $ip optional]} {
            dict set in $port ""
        } else {
            ::vmdkit::fail {SPEC USAGE} $who "its input $port ([dict get $ip title]) is missing: [_usage $who $s]"
        }
    }
    list $in [_values $who $s [lrange $argv $i end]]
}

# A command made from a spec: proc cmd args, whose body sees in (port ->
# value) and P (name -> value, checked), as a node's body does. cmd is a
# full name (::plugin::name); -call: the name its errors give (by default
# from cmd: ::plugin::rmsd is "plugin rmsd").
proc ::vmdkit::spec::command {cmd s body args} {
    set call "vmdkit spec command"
    _spec $call $s
    set o [::vmdkit::opts SPEC $call {-call ""} $args]
    if {![string match "::*" $cmd] || [string match "*:::*" $cmd] || [regexp {::$} $cmd]} {
        ::vmdkit::fail {SPEC USAGE} $call "give the command's full name (::plugin::name), not \"$cmd\""
    }
    set ns [namespace qualifiers $cmd]
    if {$ns ne "" && ![namespace exists $ns]} { ::vmdkit::fail {SPEC USAGE} $call "there is no namespace $ns" }
    if {![info complete $body]} { ::vmdkit::fail {SPEC VALUE} $call "the body is not complete Tcl (unbalanced braces or quotes)" }
    set who [dict get $o -call]
    if {$who eq ""} { set who [string trim [string map {:: " "} $cmd]] }
    variable commands
    dict set commands $cmd [list $s $who]
    proc $cmd args "lassign \[::vmdkit::spec::_invoke [list $cmd] \$args\] in P\n$body"
    return $cmd
}
proc ::vmdkit::spec::_invoke {cmd argv} {
    variable commands
    lassign [dict get $commands $cmd] s who
    _call $who $s $argv
}

#---------------------------------------------------------------------------
# Words, pages and JSON made from a spec
#---------------------------------------------------------------------------

# The usage line: call, its inputs (?in? when optional), its options with
# their defaults (-name value when required).
proc ::vmdkit::spec::usage {s args} {
    set c "vmdkit spec usage"
    _spec $c $s
    set o [::vmdkit::opts SPEC $c {-call ""} $args]
    set who [dict get $o -call]
    if {$who eq ""} { set who [dict get $s name] }
    _usage $who $s
}
proc ::vmdkit::spec::_usage {who s} {
    set w [list $who]
    foreach ip [dict get $s inputs] {
        if {[dict get $ip optional]} { lappend w "?[dict get $ip port]?" } else { lappend w [dict get $ip port] }
    }
    dict for {n p} [dict get $s params] {
        set d [dict get $p default]
        if {[dict get $p required]} {
            lappend w "-$n [_placeholder $p]"
        } elseif {$d eq ""} {
            lappend w "?-$n \"\"?"
        } else {
            lappend w "?-$n [list $d]?"
        }
    }
    join $w " "
}
proc ::vmdkit::spec::_placeholder {p} {
    variable placeholders
    dict get $placeholders [dict get $p kind]
}

# A parameter's value in words: its kind, range and unit.
proc ::vmdkit::spec::_kind_words {p {s {}}} {
    set k [dict get $p kind]
    switch -- $k {
        int { set w "a whole number" }
        float { set w "a number" }
        bool { set w "on or off, 1 or 0" }
        choice {
            set vals {}
            foreach v [dict get $p values] {
                if {[dict exists $p labels] && [dict exists [dict get $p labels] $v] && [dict get $p labels $v] ne $v} {
                    lappend vals "`$v` ([dict get $p labels $v])"
                } else {
                    lappend vals "`$v`"
                }
            }
            set w "one of [join $vals {, }]"
        }
        choices {
            set vals {}
            foreach v [dict get $p values] {
                if {[dict exists $p labels] && [dict exists [dict get $p labels] $v] && [dict get $p labels $v] ne $v} {
                    lappend vals "`$v` ([dict get $p labels $v])"
                } else {
                    lappend vals "`$v`"
                }
            }
            set w "some of [join $vals {, }]"
            set lo ""; set hi ""
            if {[dict exists $p min]} { set lo [dict get $p min] }
            if {[dict exists $p max]} { set hi [dict get $p max] }
            if {$lo ne "" && $hi ne ""} {
                append w " ($lo to $hi of them)"
            } elseif {$lo ne ""} {
                append w " (at least $lo)"
            } elseif {$hi ne ""} {
                append w " (at most $hi)"
            }
            if {[dict exists $p empty]} { append w "; none: [dict get $p empty]" }
            return $w
        }
        "text" {
            set w "text"
            if {[dict exists $p files] && [dict get $p files]} { set w "file names or patterns" } elseif {[dict exists $p list] && [dict get $p list]} { set w "a list of words" }
        }
        "selection" { set w "an atom selection" }
        file { set w "a file to read" }
        outfile { set w "a file to write" }
        "mol" { set w "a molecule: top, its number or its name" }
        column { set w "a column of the input table" }
        columns {
            set w "columns of the input table"
            if {[dict exists $p pairs] && [dict get $p pairs]} { set w "pairs of names, the first of each a column of the input table" }
        }
        default { set w $k }
    }
    if {[dict exists $p also] && [llength [dict get $p also]]} { append w ", or [_or_words [lmap a [dict get $p also] { string cat `$a` }]]" }
    if {[dict exists $p column_when] && [llength [dict get $p column_when]] == 2} {
        lassign [dict get $p column_when] on want
        set ot $on
        if {[dict size $s] && [dict exists $s params $on title]} { set ot [dict get $s params $on title] }
        append w "; a column of the input table when $ot is `$want`"
    }
    if {[dict exists $p shown] && ![catch {shown_clauses [dict get $p shown]} clauses]} {
        set said {}
        foreach cl $clauses {
            set conds {}
            foreach cond $cl {
                lassign $cond on neg want
                set ot $on
                if {[dict size $s] && [dict exists $s params $on title]} { set ot [dict get $s params $on title] }
                if {$neg} { set is "is not" } else { set is "is" }
                lappend conds "$ot $is [_or_words [lmap x $want { string cat `$x` }]]"
            }
            lappend said [join $conds " and "]
        }
        append w "; shown when [join $said {, or }]"
    }
    if {[dict exists $p one_each]} {
        set oe [dict get $p one_each]
        set ot $oe
        if {[dict size $s] && [dict exists $s params $oe title]} { set ot [dict get $s params $oe title] }
        append w "; one for each file of $ot"
    }
    set lo ""; set hi ""
    if {[dict exists $p min]} { set lo [dict get $p min] }
    if {[dict exists $p max]} { set hi [dict get $p max] }
    if {$lo ne "" && $hi ne ""} {
        append w ", $lo to $hi"
    } elseif {$lo ne ""} {
        append w ", at least $lo"
    } elseif {$hi ne ""} {
        append w ", at most $hi"
    }
    if {[dict get $p unit] ne ""} { append w " ([dict get $p unit])" }
    if {[dict exists $p extensions]} { append w ", ending in [_or_words [dict get $p extensions]]" }
    if {[dict exists $p empty]} { append w "; empty: [dict get $p empty]" }
    return $w
}
proc ::vmdkit::spec::_md {text} { string map {| \\|} $text }

# A Markdown section for the spec: its usage as the heading (## at
# -level 2), its help, inputs, outputs, options, rules, deviations and
# references (-cite: a command given a key, returning its text; by
# default the key).
proc ::vmdkit::spec::doc {s args} {
    set c "vmdkit spec doc"
    _spec $c $s
    set o [::vmdkit::opts SPEC $c {-call "" -level 2 -cite ""} $args]
    set level [dict get $o -level]
    if {![string is integer -strict $level] || $level < 1 || $level > 6} { ::vmdkit::fail {SPEC USAGE} $c "-level is 1 to 6, not \"$level\"" }
    set who [dict get $o -call]
    if {$who eq ""} { set who [dict get $s name] }
    set out {}
    lappend out "[string repeat # $level] `[_usage $who $s]`" ""
    set head [dict get $s title]
    if {[dict get $s version] ne ""} { append head " (version [dict get $s version])" }
    lappend out "**$head.** [dict get $s help]" ""
    if {[llength [dict get $s inputs]]} {
        lappend out "Inputs:" ""
        foreach ip [dict get $s inputs] {
            set line "- `[dict get $ip port]`: [dict get $ip title] ([dict get $ip kind])"
            if {[dict get $ip optional]} { append line ", may be left out" }
            lappend out $line
        }
        lappend out ""
    }
    if {[llength [dict get $s outputs]]} {
        lappend out "Outputs:" ""
        foreach op [dict get $s outputs] {
            set line "- `[dict get $op port]`: [dict get $op title] ([dict get $op kind])"
            set cols [lmap cn [dict get $op columns] {
                set t "`$cn`"
                if {[dict exists $op about $cn unit]} { append t " ([dict get $op about $cn unit])" }
                set t
            }]
            if {[llength $cols]} { append line ": [join $cols {, }]" }
            lappend out $line
        }
        lappend out ""
    }
    if {[dict size [dict get $s params]]} {
        lappend out "| Option | Default | |" "|---|---|---|"
        dict for {n p} [dict get $s params] {
            set d [dict get $p default]
            if {$d eq ""} { set d "" } else { set d "`[_md $d]`" }
            set what "**[_md [dict get $p title]]** ([_md [_kind_words $p $s]]). [_md [dict get $p help]]"
            if {[dict get $p required]} { append what " Required." }
            lappend out "| `-$n` | $d | $what |"
        }
        lappend out ""
    }
    set flags [_flags $s]
    if {[llength $flags]} { lappend out [join $flags " "] "" }
    if {[llength [dict get $s checks]]} {
        lappend out "Rules:" ""
        foreach ch [dict get $s checks] {
            set t "- [dict get $ch message] (`[dict get $ch condition]`"
            if {[llength [dict get $ch params]]} { append t "; about [join [lmap n [dict get $ch params] { string cat `-$n` }] {, }]" }
            lappend out "$t)"
        }
        lappend out ""
    }
    if {[llength [dict get $s deviations]]} {
        lappend out "How it differs from what it follows:" ""
        foreach d [dict get $s deviations] { lappend out "- $d" }
        lappend out ""
    }
    if {[llength [dict get $s cites]]} {
        lappend out "References:" ""
        foreach k [dict get $s cites] {
            set t $k
            if {[dict get $o -cite] ne ""} { set t [{*}[dict get $o -cite] $k] }
            lappend out "- $t"
        }
        lappend out ""
    }
    return "[join $out \n]"
}

# What a page says of the statements changes, whole, readframes and scene:
# a sentence each. whole by what the node takes: a set of molecules, or a
# table of several systems.
proc ::vmdkit::spec::_flags {s} {
    set flags {}
    if {[dict get $s changes]} { lappend flags "It changes what VMD shows; its changes are recorded and can be put back." }
    if {[dict get $s whole]} {
        set kinds [lsort -unique [lmap ip [dict get $s inputs] { dict get $ip kind }]]
        if {[llength $kinds] && [llength [lmap k $kinds { if {$k ne "table"} { set k } else continue }]] == 0} {
            lappend flags "Given a table of several systems, it takes it whole (it sees the column system), not one system at a time."
        } else {
            lappend flags "Given a set of molecules, it runs once for the whole set."
        }
    }
    if {[dict get $s readframes]} { lappend flags "Its first, last and step are the frames it reads." }
    if {[dict exists $s scene] && [dict get $s scene]} {
        set t "It pictures what VMD shows: its result goes stale when what VMD shows changes"
        if {[dict get $s scene_frame] ne ""} { append t " (the frames shown only while [dict get $s scene_frame] is not given)" }
        lappend flags "$t."
    }
    return $flags
}

# A parameter's default or bound in JSON: a number, a boolean, null (not
# given) or text.
proc ::vmdkit::spec::_json_value {kind v} {
    # (choices: a list, [] when none is chosen)
    if {$kind eq "choices" && [string is list $v]} { return [::vmdkit::json::strs $v] }
    if {[_none $v]} { return null }
    if {$kind in {int float} && [::vmdkit::num::isnum $v]} { return [::vmdkit::json::num $v] }
    if {$kind eq "bool" && [string is boolean -strict $v]} { return [::vmdkit::json::bool $v] }
    ::vmdkit::json::str $v
}

# The spec as JSON: one object, every field typed.
proc ::vmdkit::spec::to_json {s} {
    _spec "vmdkit spec to_json" $s
    set J ::vmdkit::json
    set ins [lmap p [dict get $s inputs] {
        ${J}::obj [list port [${J}::str [dict get $p port]] kind [${J}::str [dict get $p kind]] \
            title [${J}::str [dict get $p title]] optional [${J}::bool [dict get $p optional]]]
    }]
    set outs [lmap p [dict get $s outputs] {
        set ab {}
        dict for {cn kv} [dict get $p about] {
            set f {}
            dict for {k v} $kv { lappend f $k [${J}::str $v] }
            lappend ab $cn [${J}::obj $f]
        }
        ${J}::obj [list port [${J}::str [dict get $p port]] kind [${J}::str [dict get $p kind]] \
            title [${J}::str [dict get $p title]] columns [${J}::strs [dict get $p columns]] about [${J}::obj $ab]]
    }]
    set ps {}
    dict for {n p} [dict get $s params] {
        set k [dict get $p kind]
        set f [list name [${J}::str $n] kind [${J}::str $k] default [_json_value $k [dict get $p default]] \
            title [${J}::str [dict get $p title]] help [${J}::str [dict get $p help]] group [${J}::str [dict get $p group]] \
            required [${J}::bool [dict get $p required]] unit [${J}::str [dict get $p unit]]]
        foreach b {min max} { if {[dict exists $p $b]} { lappend f $b [_json_value float [dict get $p $b]] } }
        if {[dict exists $p values]} { lappend f values [${J}::strs [dict get $p values]] }
        if {[dict exists $p labels]} {
            set ls {}
            dict for {a b} [dict get $p labels] { lappend ls $a [${J}::str $b] }
            lappend f labels [${J}::obj $ls]
        }
        if {[dict exists $p empty]} { lappend f empty [${J}::str [dict get $p empty]] }
        foreach b {list files pairs palette} { if {[dict exists $p $b]} { lappend f $b [${J}::bool [dict get $p $b]] } }
        if {[dict exists $p extensions]} { lappend f extensions [${J}::strs [dict get $p extensions]] }
        if {[dict exists $p also]} { lappend f also [${J}::strs [dict get $p also]] }
        if {[dict exists $p column_when]} { lappend f column_when [${J}::strs [dict get $p column_when]] }
        if {[dict exists $p one_each]} { lappend f one_each [${J}::str [dict get $p one_each]] }
        if {[dict exists $p shown]} { lappend f shown [${J}::strs [dict get $p shown]] }
        lappend ps [${J}::obj $f]
    }
    set checks [lmap ch [dict get $s checks] {
        ${J}::obj [list condition [${J}::str [dict get $ch condition]] message [${J}::str [dict get $ch message]] \
            params [${J}::strs [dict get $ch params]]]
    }]
    ${J}::obj [list name [${J}::str [dict get $s name]] title [${J}::str [dict get $s title]] \
        category [${J}::str [dict get $s category]] version [${J}::strnull [dict get $s version]] help [${J}::str [dict get $s help]] \
        changes [${J}::bool [dict get $s changes]] whole [${J}::bool [dict get $s whole]] readframes [${J}::bool [dict get $s readframes]] \
        scene [${J}::bool [dict get $s scene]] scene_frame [${J}::strnull [dict get $s scene_frame]] \
        tasks [${J}::strs [dict get $s tasks]] cites [${J}::strs [dict get $s cites]] deviations [${J}::strs [dict get $s deviations]] \
        inputs [${J}::arr $ins] outputs [${J}::arr $outs] params [${J}::arr $ps] checks [${J}::arr $checks]]
}

# The language itself, for people and programs: a dict {statements kinds
# keys column_keys port_kinds groups}, each statement {usage what}, each
# key {kinds what}.
proc ::vmdkit::spec::language {} {
    variable statements; variable kinds; variable keys; variable column_keys; variable port_kinds; variable groups
    set st [dict create]
    dict for {k v} $statements { dict set st $k [list [lindex $v 2] [lindex $v 3]] }
    dict create statements $st kinds $kinds keys $keys column_keys $column_keys port_kinds $port_kinds groups $groups
}
# The language as JSON.
proc ::vmdkit::spec::language_json {} {
    set J ::vmdkit::json
    set l [language]
    set st [list]
    dict for {k v} [dict get $l statements] {
        lappend st [${J}::obj [list name [${J}::str $k] usage [${J}::str [lindex $v 0]] what [${J}::str [lindex $v 1]]]]
    }
    set kinds {}
    dict for {k v} [dict get $l kinds] { lappend kinds $k [${J}::str $v] }
    set keys {}
    dict for {k v} [dict get $l keys] { lappend keys $k [${J}::obj [list kinds [${J}::strs [lindex $v 0]] what [${J}::str [lindex $v 1]]]] }
    ${J}::obj [list format [${J}::str vmdkit-spec-language] version 1 statements [${J}::arr $st] kinds [${J}::obj $kinds] \
        keys [${J}::obj $keys] column_keys [${J}::strs [dict get $l column_keys]] port_kinds [${J}::strs [dict get $l port_kinds]] \
        groups [${J}::strs [dict get $l groups]]]
}

package provide vmdkit::spec 1.9.0
