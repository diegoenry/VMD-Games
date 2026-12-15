# vmdkit::lint — the rules of the code that reading it can hold: a word
# that is a VMD or Tk command where a command starts, puts to stdout, data
# through expr's ?: (T-EXPR1). For the kit's own files (tests/t0/rules.tcl),
# a node's code (vmdkit nodetest check) and a whole project, a plugin or
# the kit (project; tools/lint.tcl). Files are read as text, never run;
# nothing is written. pages checks a loaded namespace against its page.
# From the kit's rules suite and the first kit's lint (tools/lint.tcl,
# L001-L025). docs/modules/lint.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::files 1.9
package require vmdkit::vmd 1.9
package require vmdkit::ui 1.9
package require vmdkit::vendor 1.9

namespace eval ::vmdkit::lint {
    namespace export {[a-z]*}
    namespace ensemble create
    # The rules of a project: what each holds.
    variable rules {
        layout    "the project's layout: README.md, AGENTS.md, CLAUDE.md, LICENSE, CHANGELOG.md, pkgIndex.tcl, docs/decisions/, tests/run.sh, tools/"
        kit       "its copy of VMDKit is a release, unchanged, declared in pkgIndex.tcl (vmdkit vendor check)"
        need      "it says which release of VMDKit it needs (vmdkit need, a range before 1.0), one its copy is; its package requires of the kit too"
        copies    "no file of its own doing what the kit does (theme.tcl, tooltip.tcl, plotlib.tcl ...)"
        stdout    "its library code writes nothing to stdout"
        ternary   "no data through expr's ?: (T-EXPR1)"
        shadow    "no procedure, namespace or alias named like a Tcl, VMD or Tk command (T-NS2)"
        "update"  "no update: update idletasks, or a timer and vwait (T-TK4)"
        "load"    "no compiled library loaded: compiled code goes into the kit's accelerator, a twin of a Tcl procedure, which falls back to it (decision 0023)"
        look      "VMD's look left as it is: no ttk theme chosen or changed, no style without the plugin's prefix, no Tk font, option or scaling changed (decision 0004)"
        tcl9      "nothing that keeps it from Tcl 9: package require Tcl 8.6 without the dash, trace variable, case"
        encoding  "files sourced as UTF-8 (source -encoding utf-8), in pkgIndex.tcl and library code"
        paths     "no path of one computer (a user's folder)"
        invisible "no invisible or control character in its Tcl files (T-TOOL1)"
        allow     "every line of lint.allow names a rule, a file pattern and a reason, and allows something"
    }
    # folders not read: version control, other people's code, the copy of
    # the kit, what builds and tests make
    variable skip {.git .hg .svn vendor node_modules __pycache__ venv .venv _build build dist out}
    # folders of scripts that are run, not loaded
    variable scripts {tests tools examples docs reference sample}
    # files that do what the kit does, by name: the kit's package for each
    variable kit_files {
        theme.tcl vmdkit::theme tooltip.tcl vmdkit::tip tooltips.tcl vmdkit::tip plotlib.tcl vmdkit::plot
        fonts.tcl vmdkit::fonts icons.tcl vmdkit::icons snapshot.tcl vmdkit::snapshot json.tcl vmdkit::json
        sha256.tcl "vmdkit files sha256" linalg.tcl vmdkit::linalg vmdstate.tcl vmdkit::vmd
    }
    variable largest 2000000
}

# The lines of a Tcl file that are code (comment lines dropped): a list of
# {number text}, numbered from 1.
proc ::vmdkit::lint::lines {path} {
    set call "vmdkit lint lines"
    if {![file isfile $path]} { ::vmdkit::fail {LINT IO} $call "there is no file $path" }
    set out {}
    set n 0
    foreach line [split [::vmdkit::files::read_text $path] \n] {
        incr n
        if {[regexp {^\s*#} $line]} continue
        lappend out [list $n $line]
    }
    return $out
}
proc ::vmdkit::lint::_texts {lines} {
    set call "vmdkit lint"
    lmap l $lines {
        if {[llength $l] != 2} { ::vmdkit::fail {LINT USAGE} $call "lines are {number text} pairs (vmdkit lint lines)" }
        lindex $l 1
    }
}

# The words of a list found where a command starts in these lines: at a
# line's start, or after [ ; or {, maybe with a leading ::. A word ending in
# :: or _ (ttk::, tk_) is a prefix. Sorted, each once.
proc ::vmdkit::lint::commands {lines words} {
    set whole {}; set prefixes {}
    foreach w $words {
        if {[string match *:: $w] || [string match *_ $w]} { lappend prefixes $w } else { lappend whole $w }
    }
    set res {}
    if {[llength $whole]} { lappend res "(?:^|\[\[;\{\])\\s*(?:::)?([join $whole |])(?=\\s|\]|$)" }
    if {[llength $prefixes]} { lappend res "(?:^|\[\[;\{\])\\s*(?:::)?([join $prefixes |])" }
    set found {}
    foreach line [_texts $lines] {
        foreach re $res {
            foreach {- w} [regexp -all -inline $re $line] { lappend found $w }
        }
    }
    lsort -unique $found
}

# The words of a Tcl command that starts a text, as Tcl would split them
# (brackets, braces and quotes kept together); it ends at a ; or a line's
# end, or at a ] or } that closes something opened before it.
proc ::vmdkit::lint::_command_words {src} {
    set words {}; set word ""; set depth 0; set quoted 0
    foreach c [split $src ""] {
        if {$depth == 0 && !$quoted} {
            if {$c in {";" "\n"}} break
            if {$c in {"]" "\}"}} break
            if {[string is space $c]} {
                if {$word ne ""} { lappend words $word; set word "" }
                continue
            }
        }
        append word $c
        switch -- $c {
            "\[" - "\{" { incr depth }
            "\]" - "\}" { incr depth -1 }
            "\"" { if {$depth == 0} { set quoted [expr {!$quoted}] } }
        }
    }
    if {$word ne ""} { lappend words $word }
    return $words
}

# The lines that call puts with no channel, or to stdout: {number text} each.
proc ::vmdkit::lint::puts_stdout {lines} {
    _texts $lines
    set found {}
    foreach l $lines {
        lassign $l n line
        set at 0
        while {[regexp -start $at -indices {(?:^|[\[;\{])\s*(puts)\s} $line -> where]} {
            set w [lrange [_command_words [string range $line [lindex $where 0] end]] 1 end]
            set at [expr {[lindex $where 1] + 1}]
            if {[lindex $w 0] eq "-nonewline"} { set w [lrange $w 1 end] }
            if {[llength $w] == 1 || [lindex $w 0] eq "stdout"} { lappend found [list $n [string trim $line]]; break }
        }
    }
    return $found
}

# The lines with an expr ?: whose branch is a variable or a command
# (T-EXPR1: data through ?: comes back changed): {number text} each.
proc ::vmdkit::lint::ternary {lines} {
    _texts $lines
    set found {}
    foreach l $lines {
        lassign $l n line
        if {![regexp {expr\s*\{} $line]} continue
        if {[regexp {\?\s*[\$\[]} $line] || [regexp {\?[^:]*:\s*[\$\[]} $line]} { lappend found [list $n [string trim $line]] }
    }
    return $found
}

# What a node's code breaks of these rules: a list of sentences, each with
# its file and line (node.tcl and the .tcl files of lib/).
proc ::vmdkit::lint::node_code {folder} {
    set call "vmdkit lint node_code"
    if {![file isdirectory $folder]} { ::vmdkit::fail {LINT IO} $call "there is no folder $folder" }
    set files {}
    if {[file isfile [file join $folder node.tcl]]} { lappend files node.tcl }
    foreach f [lsort [glob -nocomplain -tails -directory [file join $folder lib] *.tcl]] { lappend files lib/$f }
    set out {}
    foreach f $files {
        set ls [lines [file join $folder $f]]
        foreach hit [puts_stdout $ls] {
            lappend out "$f line [lindex $hit 0]: it writes to stdout (note says what the node did): [lindex $hit 1]"
        }
        foreach hit [ternary $ls] {
            lappend out "$f line [lindex $hit 0]: data through expr's ?: comes back changed, 010 as 8 (T-EXPR1): use if: [lindex $hit 1]"
        }
    }
    return $out
}

# --- a project: a plugin, VMDFlow, or the kit ------------------------------------------------

# The rules of a project: a dict, rule -> what it holds.
proc ::vmdkit::lint::rules {} { variable rules; return $rules }

# The commands of Tcl, VMD and Tk: name -> who has it.
proc ::vmdkit::lint::_known {} {
    set known [dict create]
    set i [interp create]
    foreach c [interp eval $i {info commands}] { dict set known $c Tcl }
    interp delete $i
    foreach c [::vmdkit::vmd commands] { if {![dict exists $known $c]} { dict set known $c VMD } }
    foreach c [::vmdkit::ui commands] { if {![dict exists $known $c]} { dict set known $c Tk } }
    return $known
}

# The files of a project to read: relative paths, sorted; folders not read
# are left out, and so are links.
proc ::vmdkit::lint::_files {root {rel ""}} {
    variable skip
    set out {}
    if {$rel eq ""} { set here $root } else { set here [file join $root {*}[split $rel /]] }
    foreach f [lsort [glob -nocomplain -tails -directory $here * .*]] {
        if {$f in {. ..}} continue
        if {$rel eq ""} { set sub $f } else { set sub $rel/$f }
        set p [file join $here $f]
        if {[file type $p] eq "link"} continue
        if {[file isdirectory $p]} {
            if {$f in $skip} continue
            lappend out {*}[_files $root $sub]
        } else {
            lappend out $sub
        }
    }
    return $out
}

# Is a file a script (run, not loaded): under tests/, tools/, examples/ ...,
# or a node's example?
proc ::vmdkit::lint::_script {rel} {
    variable scripts
    foreach part [lrange [split $rel /] 0 end-1] { if {$part in $scripts} { return 1 } }
    expr {[file tail $rel] eq "example.tcl"}
}

# The words of the command at each place where one starts on a line and
# whose first word (leading :: dropped) is in `firsts`: a list of word
# lists.
proc ::vmdkit::lint::_calls {line firsts} {
    set out {}
    set at 0
    while {[regexp -start $at -indices {(?:^|[\[;\{])\s*(?:::)?([A-Za-z][A-Za-z0-9_:]*)} $line -> w]} {
        set at [expr {[lindex $w 1] + 1}]
        set word [string range $line {*}$w]
        if {$word in $firsts} {
            set words [_command_words [string range $line [lindex $w 0] end]]
            lset words 0 $word
            lappend out $words
        }
    }
    return $out
}

# A word written as it is (no variable, no command, no backslash in it).
proc ::vmdkit::lint::_literal {w} {
    expr {[string first \$ $w] < 0 && [string first \[ $w] < 0 && [string first \\ $w] < 0}
}

# One finding (once: a line that calls update twice is one finding).
proc ::vmdkit::lint::_found {var rule file line text says} {
    upvar 1 $var found
    foreach f $found {
        if {[dict get $f rule] eq $rule && [dict get $f file] eq $file && [dict get $f line] == $line && [dict get $f says] eq $says} return
    }
    lappend found [dict create rule $rule file $file line $line text [string range [string trim $text] 0 159] says $says allowed ""]
}

# What a project breaks of the rules (rules): a list of findings, each a
# dict {rule file line text says allowed}, by file and line. A finding that
# was looked at and is not a problem is in the project's lint.allow (or the
# file -allow names), a line each: a rule, a file pattern, the reason; its
# allowed is then that reason. Reads only. Errors: IO.
proc ::vmdkit::lint::project {folder args} {
    set call "vmdkit lint project"
    set o [::vmdkit::opts LINT $call {-allow ""} $args]
    if {![file isdirectory $folder]} { ::vmdkit::fail {LINT IO} $call "there is no folder $folder" }
    set root [file normalize $folder]
    set allow [dict get $o -allow]
    if {$allow eq ""} { set allow [file join $root lint.allow] }
    variable kit_files; variable largest
    set known [_known]
    set files [_files $root]
    set found {}

    # the layout
    foreach want {README.md AGENTS.md CLAUDE.md LICENSE CHANGELOG.md pkgIndex.tcl docs/decisions tests/run.sh tools} {
        if {![file exists [file join $root {*}[split $want /]]]} {
            _found found layout . 0 "" "there is no $want: every project has the same layout (the workspace's README)"
        }
    }
    # the copy of the kit
    set copy ""
    foreach p [::vmdkit::vendor check $root] {
        if {[regexp {^(vendor/vmdkit/\S+)} $p -> f]} { _found found kit $f 0 "" $p } else { _found found kit . 0 "" $p }
    }
    if {![catch {::vmdkit::vendor about $root} about]} { set copy [dict get $about vmdkit] }

    # the files
    set invisible {}
    foreach cp {0xa0 0x200b 0x200c 0x200d 0x200e 0x200f 0x2028 0x2029 0xfeff 0x7f} { lappend invisible [format %c $cp] }
    for {set c 0} {$c < 32} {incr c} { if {$c ni {9 10 13}} { lappend invisible [format %c $c] } }
    # (a user's folder on macOS, Linux, Windows: made here, so that this
    # file holds no such path)
    set home_re "(?:/[join {Users home} |]/\[A-Za-z0-9._-\]+|\[A-Za-z\]:\\\\[join {Users} {}]\\\\)"
    set needs {}; set requires {}
    foreach rel $files {
        set ext [file extension $rel]
        if {$ext ni {.tcl .spec .sh .py}} continue
        set p [file join $root {*}[split $rel /]]
        if {[file size $p] > $largest} continue
        set text [::vmdkit::files read_text $p]
        set n 0
        if {$ext in {.tcl .spec .sh}} {
            foreach line [split $text \n] {
                incr n
                foreach ch $invisible {
                    if {[string first $ch $line] >= 0} {
                        _found found invisible $rel $n "" "U+[format %04X [scan $ch %c]] is in this line, unseen (T-TOOL1): write the character as an escape, or take it out"
                    }
                }
            }
        }
        if {$ext eq ".spec"} continue
        set code [lines $p]
        foreach l $code {
            lassign $l n line
            if {[regexp $home_re $line]} {
                _found found paths $rel $n $line "a path of one computer: on another it is not there (a variable, the plugin's folder, or ~)"
            }
        }
        if {$ext ne ".tcl"} continue
        set script [_script $rel]
        set tail [file tail $rel]
        if {!$script && [dict exists $kit_files $tail]} {
            _found found copies $rel 0 "" "the kit does this ([dict get $kit_files $tail]): use the kit's, and take this file out"
        }
        if {!$script} {
            foreach hit [puts_stdout $code] {
                _found found stdout $rel {*}$hit "it writes to stdout: library code says things with vmdkit log, which goes to VMD's console"
            }
        }
        if {!$script || [lindex [split $rel /] 0] eq "tools"} {
            foreach hit [ternary $code] {
                _found found ternary $rel {*}$hit "data through expr's ?: comes back changed, 010 as 8 (T-EXPR1): use if"
            }
        }
        # (a namespace is a command when it is an ensemble)
        set ensembles [regexp {namespace\s+ensemble\s+create} $text]
        foreach l $code {
            lassign $l n line
            # names (T-NS2)
            set named {}
            if {[regexp {^\s*proc\s+(\S+)} $line -> name]} { lappend named procedure $name }
            foreach words [_calls $line {namespace interp}] {
                if {$ensembles && [lindex $words 0] eq "namespace" && [lindex $words 1] eq "eval" && [llength $words] >= 3} { lappend named namespace [lindex $words 2] }
                if {[lindex $words 0] eq "interp" && [lindex $words 1] eq "alias" && [llength $words] >= 4 && [lindex $words 2] eq "\{\}"} { lappend named alias [lindex $words 3] }
            }
            foreach {what name} $named {
                if {![_literal $name]} continue
                set short [namespace tail $name]
                if {[dict exists $known $short]} {
                    _found found shadow $rel $n $line "the $what $name is named like [dict get $known $short]'s command $short: where it is seen it takes that command's place (T-NS2): name it otherwise"
                }
            }
            # update (T-TK4)
            foreach words [_calls $line [list update]] {
                if {[lindex $words 1] ne "idletasks"} {
                    _found found update $rel $n $line "update never returns in VMD 2.1a1 with a window once a toplevel exists (T-TK4): update idletasks, or a timer and vwait"
                }
            }
            # a compiled library (decision 0023): load and a file (a
            # variable, a command's result, a name with a dot or a slash);
            # not a switch's arm (load and a brace or a dash) nor a word in a
            # list of data ({load replicas systems})
            foreach words [_calls $line [list load]] {
                set w1 [lindex $words 1]
                if {![regexp {^[$\[]|[./\\]} $w1] || [string index $w1 0] eq "\{"} continue
                _found found load $rel $n $line "it loads a compiled library, whose crash VMD cannot catch and which may not fit this computer: compiled code goes into the kit's accelerator, the twin of a Tcl procedure that answers when it cannot (vmdkit native, decision 0023)"
            }
            # VMD's look (decision 0004)
            foreach words [_calls $line {ttk::style ttk::setTheme font option tk}] {
                lassign $words w0 w1 w2 w3
                set says ""
                switch -- $w0 {
                    ttk::style {
                        if {$w1 eq "theme" && $w2 eq "use" && [llength $words] > 3} {
                            set says "it chooses the ttk theme of every window in VMD: a plugin's look is its styles (vmdkit theme)"
                        } elseif {$w1 in {configure map layout} && [llength $words] > 3 && [_literal $w2] && ($w2 eq "." || [string first . $w2] < 0)} {
                            set says "it changes the style $w2 of every window in VMD: a style of the plugin's own has its prefix (MpH.TButton; vmdkit theme)"
                        }
                    }
                    "ttk::setTheme" { set says "it chooses the ttk theme of every window in VMD: a plugin's look is its styles (vmdkit theme)" }
                    font {
                        if {$w1 eq "configure" && [string match Tk*Font $w2] && [llength $words] > 3} {
                            set says "it changes Tk's font $w2, which every window in VMD uses: a plugin's fonts are its own (vmdkit fonts)"
                        }
                    }
                    option {
                        if {($w1 eq "add" && [_literal $w2] && [string match {\**} $w2]) || $w1 in {clear readfile}} {
                            set says "it sets Tk's options for every window in VMD: name the plugin's own windows (.mp*Font), or set the widgets' options"
                        }
                    }
                    tk {
                        if {$w1 eq "scaling" && [llength $words] > 2} {
                            set says "it changes Tk's scaling for every window in VMD: a plugin's size is its fonts' (vmdkit fonts)"
                        }
                    }
                }
                if {$says ne ""} { _found found look $rel $n $line $says }
            }
            # Tcl 9
            foreach words [_calls $line {package trace case}] {
                lassign $words w0 w1 w2 w3
                set says ""
                if {$w0 eq "package" && $w1 eq "require" && ($w2 eq "-exact" && $w3 eq "Tcl")} {
                    set says "package require -exact Tcl keeps it from every other Tcl: package require Tcl 8.6-"
                } elseif {$w0 eq "package" && $w1 eq "require" && $w2 eq "Tcl" && [llength $words] == 4 && [regexp {^8(\.[0-9]+)*$} $w3]} {
                    set says "package require Tcl $w3 refuses Tcl 9: package require Tcl $w3-"
                } elseif {$w0 eq "trace" && $w1 in {variable vdelete vinfo}} {
                    set says "trace $w1 is not in Tcl 9: trace add variable, trace remove variable, trace info variable"
                } elseif {$w0 eq "case"} {
                    set says "case is not in Tcl 9: switch"
                }
                if {$says ne ""} { _found found tcl9 $rel $n $line $says }
            }
            if {[regexp {package\s+vsatisfies\s+\[(?:::)?package\s+provide\s+Tcl\]\s+(8[0-9.]*)(?![-0-9.])} $line -> v]} {
                _found found tcl9 $rel $n $line "a test of Tcl $v without the dash says no to Tcl 9: $v-"
            }
            # UTF-8
            if {$tail eq "pkgIndex.tcl"} {
                foreach {- next} [regexp -all -inline {(?:^|[\s\[;\{])source\s+(\S+)} $line] {
                    if {$next ne "-encoding"} {
                        _found found encoding $rel $n $line "Tcl 8.6 reads a file in the computer's encoding: source -encoding utf-8"
                    }
                }
            } elseif {!$script} {
                foreach words [_calls $line [list source]] {
                    # (a braced word after it: data, not a file)
                    if {[lindex $words 1] ne "-encoding" && [string index [lindex $words 1] 0] ne "\{"} {
                        _found found encoding $rel $n $line "Tcl 8.6 reads a file in the computer's encoding: source -encoding utf-8"
                    }
                }
            }
            # the release of the kit it needs
            if {!$script} {
                foreach {- who range} [regexp -all -inline {(?:^|[\[;\{])\s*(?:::)?vmdkit(?:::|\s+)need\s+(\S+)\s+(\S+)} $line] {
                    lappend needs [list $rel $n $line $range]
                }
            }
            # (also a package whose name is built: package require vmdkit::$p 0.8)
            foreach {- pkg v} [regexp -all -inline {package\s+require\s+(vmdkit(?:::(?:[a-z]+|\$\{?[A-Za-z_:]+\}?))?)\s+([0-9][0-9.]*(?:-[0-9.]*)?)} $line] {
                lappend requires [list $rel $n $line $pkg $v $script]
            }
        }
    }
    # the release of the kit it needs, and its copy's
    if {![llength $needs] && [llength [lmap r $requires { if {[lindex $r 5]} continue; set r }]]} {
        _found found need . 0 "" "it loads VMDKit's packages but never says which release it needs: vmdkit need <Plugin> X.Y first, the minor of the kit it is made on (decision 0002)"
    }
    foreach x $needs {
        lassign $x rel n line range
        if {![_literal $range]} continue
        if {[catch {package vsatisfies 0 $range}]} {
            _found found need $rel $n $line "vmdkit need takes a version or a range, not \"$range\""
            continue
        }
        if {[string first - $range] < 0 && [lindex [split $range .] 0] eq "0"} {
            _found found need $rel $n $line "before 1.0, a release may change commands: ask for its minor as a range ($range-[_next_minor $range]; decision 0002)"
        }
        if {$copy ne "" && ![package vsatisfies $copy $range]} {
            _found found need $rel $n $line "it needs VMDKit $range, but its copy is VMDKit $copy"
        }
    }
    foreach x $requires {
        lassign $x rel n line pkg v
        if {$copy ne "" && ![catch {package vsatisfies $copy $v} ok] && !$ok} {
            _found found need $rel $n $line "it requires $pkg $v, but its copy is VMDKit $copy"
        }
    }
    _allowed found $allow $root
    lsort -command ::vmdkit::lint::_order $found
}

# The minor after a version's: 0.5 -> 0.6.
proc ::vmdkit::lint::_next_minor {v} {
    lassign [split $v .] a b
    if {$b eq ""} { set b 0 }
    return $a.[expr {$b + 1}]
}

proc ::vmdkit::lint::_order {a b} {
    foreach k {file line rule} {
        set x [dict get $a $k]; set y [dict get $b $k]
        if {$k ne "line"} {
            set c [string compare $x $y]
            if {$c} { return $c }
        } elseif {$x != $y} {
            if {$x < $y} { return -1 }
            return 1
        }
    }
    return 0
}

# The findings with lint.allow read: an allowed finding gets its reason;
# a line of the file that is not right, or allows nothing, is a finding.
proc ::vmdkit::lint::_allowed {var allow root} {
    upvar 1 $var found
    variable rules
    if {![file isfile $allow]} return
    if {[string first $root/ [file normalize $allow]] == 0} {
        set where [string range [file normalize $allow] [string length $root/] end]
    } else {
        set where [file tail $allow]
    }
    set entries {}
    set n 0
    foreach line [split [::vmdkit::files read_text $allow] \n] {
        incr n
        set line [string trim $line]
        if {$line eq "" || [string index $line 0] eq "#"} continue
        if {![regexp {^(\S+)\s+(\S+)\s+(\S.*)$} $line -> rule pattern reason]} {
            _found found allow $where $n $line "a line of lint.allow is a rule, a file pattern and the reason"
            continue
        }
        if {![dict exists $rules $rule] || $rule eq "allow"} {
            _found found allow $where $n $line "there is no rule $rule (vmdkit lint rules)"
            continue
        }
        lappend entries [list $n $line $rule $pattern $reason]
    }
    set used {}
    set out {}
    foreach f $found {
        foreach e $entries {
            lassign $e n line rule pattern reason
            if {[dict get $f rule] eq $rule && [string match $pattern [dict get $f file]]} {
                dict set f allowed $reason
                lappend used $n
                break
            }
        }
        lappend out $f
    }
    set found $out
    foreach e $entries {
        lassign $e n line
        if {$n ni $used} { _found found allow $where $n $line "this line allows nothing now: take it out" }
    }
}

# --- the API pages ------------------------------------------------------------------------------

# What a loaded namespace's page leaves out or names in excess: a list of
# sentences; empty when every subcommand has its section and every section
# names one. The subcommands: the keys of the namespace's ensemble's map
# when it has one (a plugin's open, info, text: procedures of other names,
# T-NS2), else its -subcommands, else its exported procedures. A section is
# headed by the call, with the prefix: ## `prefix name args`
# (docs/conventions.md). For a plugin's tests and the kit's rules suite.
# Errors: USAGE (no such namespace).
proc ::vmdkit::lint::pages {ns page prefix} {
    set call "vmdkit lint pages"
    if {![namespace exists $ns]} { ::vmdkit::fail {LINT USAGE} $call "there is no namespace $ns: load its package first" }
    if {![file isfile $page]} { return [list "there is no page $page"] }
    set have {}
    if {[namespace ensemble exists $ns]} {
        set have [dict keys [namespace ensemble configure $ns -map]]
        if {![llength $have]} { set have [namespace ensemble configure $ns -subcommands] }
    }
    if {![llength $have]} {
        set pats [namespace eval $ns {namespace export}]
        foreach p [info procs ${ns}::*] {
            set t [namespace tail $p]
            foreach pat $pats { if {[string match $pat $t]} { lappend have $t; break } }
        }
    }
    set said {}
    foreach line [split [::vmdkit::files read_text $page] \n] {
        if {[regexp {^## `([^`]+)`} $line -> heading] && [string match "$prefix *" $heading]} {
            # (split, not lindex: a heading's options are text, {} and all)
            lappend said [lindex [split $heading " "] [llength $prefix]]
        }
    }
    set problems {}
    foreach c [lsort -unique $have] {
        if {$c ni $said} { lappend problems "$prefix $c has no section in [file tail $page]" }
    }
    foreach c [lsort -unique $said] {
        if {$c ni $have} { lappend problems "[file tail $page]: the section $prefix $c names no exported command" }
    }
    return $problems
}

package provide vmdkit::lint 1.9.0
