# vmdkit::form — a form made from a spec (vmdkit spec): a field for each
# parameter, of its kind (a check box, a list of choices, an entry, a file
# chosen, a selection, columns of a table, a molecule of VMD), its title
# and unit, its help as a tooltip. A value is checked as it is committed
# (Return, leaving the field, a choice, 600 ms after the last key): what is
# wrong is said under the field, in the spec's words, and the form's
# command hears only values that are right, and only when they change.
# The spec's groups: "" first, "frames" in a box of its own, "more" folded
# away. Text typed and not yet taken when the form is destroyed is taken
# then (-typed take) or dropped (-typed drop); typed says which fields
# have such text. A file field takes several files when its parameter is a
# list of them, and names a file inside the form's folder relative to it.
# A molecule field lists VMD's molecules as VMD loads, renames and deletes
# them (vmdkit vmd listen), and says when its value names none.
# From the first VMDFlow's inspector (gui_inspector.tcl), made from any
# spec. docs/modules/form.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::spec 1.9
package require vmdkit::ui 1.9
package require vmdkit::tip 1.9
package require vmdkit::molpick 1.9
package require vmdkit::vmd 1.9

namespace eval ::vmdkit::form {
    # per form: spec, command, prefix, columns, folder, relative, typed
    # (take or drop), fields (name -> widget), msgs (name -> label), kept
    # (name -> the value committed), seen (name -> the text last committed,
    # taken or refused), pending (name -> after id), labels (name -> {label
    # value …} of a choice)
    variable S
    array set S {}
    # the fields' text: V(form,name); a choice's label shown: D(form,name)
    variable V
    array set V {}
    variable D
    array set D {}
    # a choices field's boxes: C(form,name,i) 1 when the i-th value is chosen
    variable C
    array set C {}
    # a choices field of at most this many values: a check box each, more: a menu
    variable few 8
    variable delay 600
    variable common {all protein backbone "name CA" "protein and name CA" nucleic water "not water" lipid}
    namespace export {[a-z]*}
    namespace ensemble create
}

# Make a form w (a new frame) for a spec. -values: name -> value (the
# others their defaults); -command: a command prefix called with a name
# and its value, checked and kept, when it changes; -prefix: the plugin
# whose fonts its tips take; -columns: a command prefix giving the columns
# a column parameter may name; -folder: where file choosers open, and the
# folder a file chosen inside it is named relative to (-relative 1); -typed:
# what becomes of text typed and not yet taken when the form is destroyed
# (take: committed then, the command called when it is right and changed;
# drop). Returns w.
proc ::vmdkit::form::make {w spec args} {
    set call "vmdkit form make"
    variable S; variable V; variable D
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FORM $call {-values {} -command "" -prefix "" -columns "" -folder "" -relative 1 -typed take} $args]
    if {[dict get $o -typed] ni {take drop}} { ::vmdkit::fail {FORM USAGE} $call "-typed is take or drop, not \"[dict get $o -typed]\"" }
    if {![string is boolean -strict [dict get $o -relative]]} { ::vmdkit::fail {FORM USAGE} $call "-relative is 1 or 0, not \"[dict get $o -relative]\"" }
    if {[catch {dict get $spec kind} k] || $k ne "spec"} { ::vmdkit::fail {FORM USAGE} $call "it makes a form from a spec (vmdkit spec parse)" }
    if {[winfo exists $w]} { ::vmdkit::fail {FORM USAGE} $call "$w is there already: a form is a new window" }
    if {[catch {dict size [dict get $o -values]}]} { ::vmdkit::fail {FORM USAGE} $call "-values is a dict, name value …" }
    dict for {n v} [dict get $o -values] {
        if {![dict exists $spec params $n]} { ::vmdkit::fail {FORM VALUE} $call "the spec has no parameter $n" }
    }
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    ttk::frame $w -style Holder.TFrame
    array set S [list $w,spec $spec $w,command [dict get $o -command] $w,prefix [dict get $o -prefix] \
        $w,columns [dict get $o -columns] $w,folder [dict get $o -folder] $w,fields {} $w,msgs {} $w,cells {} \
        $w,kept {} $w,seen {} $w,pending {} $w,labels {} $w,more 0 \
        $w,relative [string is true -strict [dict get $o -relative]] $w,typed [dict get $o -typed] \
        $w,mols {} $w,notes {} $w,moltoken ""]
    grid columnconfigure $w 1 -weight 1
    set groups [dict create "" {} frames {} more {}]
    dict for {n p} [dict get $spec params] { dict lappend groups [dict get $p group] $n }
    set r 0
    foreach n [dict get $groups ""] { set r [_row $w $w $r $n [dict get $o -values]] }
    if {[llength [dict get $groups frames]]} {
        set fr [ttk::labelframe $w.frames -text "Frames" -style Section.TLabelframe -padding {6 2 6 4}]
        grid $fr -row $r -column 0 -columnspan 2 -sticky ew -pady {6 0}
        grid columnconfigure $fr 1 -weight 1
        incr r
        set rr 0
        foreach n [dict get $groups frames] { set rr [_row $w $fr $rr $n [dict get $o -values]] }
    }
    if {[llength [dict get $groups more]]} {
        ttk::checkbutton $w.moreb -text "More settings" -variable ::vmdkit::form::V($w,_more) \
            -command [list ::vmdkit::form::_fold $w]
        set V($w,_more) 0
        grid $w.moreb -row $r -column 0 -columnspan 2 -sticky w -pady {6 0}
        incr r
        set mf [ttk::frame $w.more -style Holder.TFrame]
        grid columnconfigure $mf 1 -weight 1
        set S($w,morerow) $r
        incr r
        set rr 0
        foreach n [dict get $groups more] { set rr [_row $w $mf $rr $n [dict get $o -values]] }
    }
    # the rules across parameters: what they say when they do not hold
    ttk::label $w.checks -text "" -style Problem.TLabel -wraplength 320 -justify left
    set S($w,checksrow) $r
    bind $w <Destroy> [list ::vmdkit::form::_gone $w %W]
    # (molecule fields follow VMD while the form is there)
    if {[llength $S($w,mols)]} {
        set S($w,moltoken) [::vmdkit::vmd::listen [list ::vmdkit::form::_mols_heard $w]]
        foreach n $S($w,mols) { _molecules $w $n; _mol_note $w $n }
    }
    _checks $w
    return $w
}

# One parameter's row (and its message's row) in grid G from row r;
# returns the next row.
proc ::vmdkit::form::_row {w G r n values} {
    variable S; variable V; variable D; variable common
    set p [dict get $S($w,spec) params $n]
    set kind [dict get $p kind]
    set title [dict get $p title]
    if {[dict get $p unit] ne ""} { append title " ([dict get $p unit])" }
    set tip [dict get $p help]
    set var ::vmdkit::form::V($w,$n)
    set v [dict get $p default]
    if {[dict exists $values $n]} { set v [dict get $values $n] }
    set v [::vmdkit::spec::_norm $p $v]
    set V($w,$n) $v
    dict set S($w,kept) $n $v
    dict set S($w,seen) $n $v
    set f $G.f_$n
    # (a parameter that is a list of files: a file field that takes several)
    set many [_many $p]
    if {$kind eq "text" && $many} { set kind file }
    switch -- $kind {
        bool {
            ttk::checkbutton $f -text $title -variable $var -onvalue 1 -offvalue 0 -command [list ::vmdkit::form::commit $w $n]
            grid $f -row $r -column 0 -columnspan 2 -sticky w -pady 1
            _tip $w $f $tip
            dict set S($w,fields) $n $f
            _msg_label $w $G $n [incr r]
            return [incr r]
        }
        choice {
            set map {}
            if {[dict exists $p empty]} { lappend map "" [dict get $p empty] }
            foreach c [dict get $p values] {
                set lab $c
                if {[dict exists $p labels] && [dict exists [dict get $p labels] $c]} { set lab [dict get $p labels $c] }
                lappend map $c $lab
            }
            dict set S($w,labels) $n $map
            if {[dict exists $p palette] && [dict get $p palette] eq "1"} {
                # (palettes: each shown with its colours, a menu of them;
                # since 0.9.2)
                package require vmdkit::plot
                ttk::menubutton $f -textvariable ::vmdkit::form::D($w,$n) -menu $f.m -compound left -width 14
                menu $f.m -tearoff 0
                foreach {c lab} $map {
                    if {$c ne "" && ![catch {::vmdkit::plot::swatch $c} img]} {
                        $f.m add command -label $lab -image $img -compound left -command [list ::vmdkit::form::_palette_chosen $w $n $c]
                    } else {
                        $f.m add command -label $lab -command [list ::vmdkit::form::_palette_chosen $w $n $c]
                    }
                }
                set D($w,$n) [_label_of $map $v]
                _palette_image $w $n $f $v
            } else {
                ttk::combobox $f -state readonly -textvariable ::vmdkit::form::D($w,$n) -values [dict values $map] -width 16
                set D($w,$n) [_label_of $map $v]
                bind $f <<ComboboxSelected>> [list ::vmdkit::form::_chosen $w $n]
            }
            set field $f
        }
        choices {
            # (several of a list: a check box each, four to a row, or a menu
            # of them when there are many; taken at once, as a check box)
            variable few
            set field [ttk::frame $f -style Holder.TFrame]
            set map {}
            foreach c [dict get $p values] {
                set lab $c
                if {[dict exists $p labels] && [dict exists [dict get $p labels] $c]} { set lab [dict get $p labels $c] }
                lappend map $c $lab
            }
            dict set S($w,labels) $n $map
            set i 0
            if {[dict size $map] <= $few} {
                foreach {c lab} $map {
                    ttk::checkbutton $f.c$i -text $lab -variable ::vmdkit::form::C($w,$n,$i) -command [list ::vmdkit::form::_picked $w $n]
                    grid $f.c$i -row [expr {$i / 4}] -column [expr {$i % 4}] -sticky w -padx {0 8}
                    _tip $w $f.c$i $tip
                    incr i
                }
            } else {
                ttk::menubutton $f.b -textvariable ::vmdkit::form::D($w,$n) -menu $f.b.m -width 16 -direction below
                menu $f.b.m -tearoff 0
                foreach {c lab} $map {
                    $f.b.m add checkbutton -label $lab -variable ::vmdkit::form::C($w,$n,$i) -command [list ::vmdkit::form::_picked $w $n]
                    incr i
                }
                pack $f.b -side left -fill x -expand 1
            }
            _choices_show $w $n
        }
        "mol" {
            ttk::combobox $f -textvariable $var -width 16 -postcommand [list ::vmdkit::form::_molecules $w $n]
            bind $f <<ComboboxSelected>> [list ::vmdkit::form::_mol_chosen $w $n]
            _commits $w $n $f
            set field $f
            lappend S($w,mols) $n
            # (what VMD has not: said under the field, muted, when no
            # message is there)
            ttk::label $G.n_$n -text "" -style Muted.TLabel -wraplength 260 -justify left
            dict set S($w,notes) $n $G.n_$n
        }
        column {
            ttk::combobox $f -textvariable $var -width 16 -postcommand [list ::vmdkit::form::_columns $w $f]
            bind $f <<ComboboxSelected>> [list ::vmdkit::form::commit $w $n]
            _commits $w $n $f
            set field $f
        }
        selection - file - outfile - columns {
            set field [ttk::frame $f -style Holder.TFrame]
            ttk::entry $f.e -textvariable $var -width 16
            _commits $w $n $f.e
            pack $f.e -side left -fill x -expand 1
            switch -- $kind {
                selection {
                    ttk::menubutton $f.b -text "▾" -style Toolbutton -menu $f.b.m -takefocus 0
                    menu $f.b.m -tearoff 0
                    foreach s $common { $f.b.m add command -label $s -command [list ::vmdkit::form::put $w $n $s 1] }
                    _tip $w $f.b "Common selections"
                }
                columns {
                    ttk::menubutton $f.b -text "▾" -style Toolbutton -menu $f.b.m -takefocus 0
                    menu $f.b.m -tearoff 0 -postcommand [list ::vmdkit::form::_columns_menu $w $n $f.b.m]
                    _tip $w $f.b "The table's columns"
                }
                file - outfile {
                    ttk::button $f.b -text "…" -width 2 -command [list ::vmdkit::form::_browse $w $n $kind $many]
                    if {$many} {
                        _tip $w $f.b "Choose the files"
                    } elseif {$kind eq "file"} {
                        _tip $w $f.b "Choose the file"
                    } else {
                        _tip $w $f.b "Choose where to write"
                    }
                }
            }
            pack $f.b -side left -padx {3 0}
            dict set S($w,fields) $n $f.e
        }
        default {
            if {$kind in {int float}} { set width 8 } else { set width 16 }
            ttk::entry $f -textvariable $var -width $width
            _commits $w $n $f
            set field $f
        }
    }
    ttk::label $G.l_$n -text $title
    grid $G.l_$n -row $r -column 0 -sticky w -padx {0 6} -pady 1
    if {$kind in {int float}} { set st w } else { set st ew }
    grid $field -row $r -column 1 -sticky $st -pady 1
    _tip $w $G.l_$n $tip
    _tip $w $field $tip
    if {![dict exists $S($w,fields) $n]} { dict set S($w,fields) $n $field }
    # (its label and field, taken out of the grid while the spec's shown
    # says so: _shown)
    dict set S($w,cells) $n [list $G.l_$n $field]
    _msg_label $w $G $n [incr r]
    incr r
}
# The rows a spec shows only while another parameter has one of some
# values (its key shown {param value …}, since 0.9.1): their label, field
# and message taken out of the grid, or put back where they were. Their
# values stay the form's (values, the command) whether shown or not.
proc ::vmdkit::form::_shown {w} {
    variable S
    dict for {n p} [dict get $S($w,spec) params] {
        if {![dict exists $p shown] || ![dict exists $S($w,cells) $n]} continue
        set vis [::vmdkit::spec::shows $p $S($w,kept)]
        set ws [dict get $S($w,cells) $n]
        if {$vis} {
            foreach x $ws { if {[winfo exists $x] && [winfo manager $x] eq ""} { grid $x } }
        } else {
            lappend ws [lindex [dict get $S($w,msgs) $n] 0]
            foreach x $ws { if {[winfo exists $x] && [winfo manager $x] ne ""} { grid remove $x } }
        }
    }
}
# Is a field shown now (not taken out by the spec's shown)?
proc ::vmdkit::form::shown {w n} {
    set call "vmdkit form shown"
    variable S
    _param $call $w $n
    set x [lindex [dict get $S($w,cells) $n] 1]
    expr {[winfo exists $x] && [winfo manager $x] ne ""}
}
proc ::vmdkit::form::_msg_label {w G n r} {
    variable S
    ttk::label $G.m_$n -text "" -style Problem.TLabel -wraplength 260 -justify left
    dict set S($w,msgs) $n [list $G.m_$n $r]
}
proc ::vmdkit::form::_tip {w widget text} {
    variable S
    if {$text eq ""} return
    if {$S($w,prefix) ne ""} { ::vmdkit::tip::add $widget $text -prefix $S($w,prefix) } else { ::vmdkit::tip::add $widget $text }
}
# An entry's commits: Return, leaving it, and a pause after a key.
proc ::vmdkit::form::_commits {w n e} {
    bind $e <Return> [list ::vmdkit::form::commit $w $n]
    bind $e <FocusOut> [list ::vmdkit::form::commit $w $n]
    bind $e <KeyRelease> [list ::vmdkit::form::_later $w $n %K]
}
proc ::vmdkit::form::_later {w n key} {
    variable S; variable delay
    if {$key in {Return Tab ISO_Left_Tab Shift_L Shift_R Control_L Control_R Alt_L Alt_R Meta_L Meta_R}} return
    if {[dict exists $S($w,pending) $n]} { after cancel [dict get $S($w,pending) $n] }
    dict set S($w,pending) $n [after $delay [list ::vmdkit::form::commit $w $n]]
}
proc ::vmdkit::form::_label_of {map v} {
    if {[dict exists $map $v]} { return [dict get $map $v] }
    return $v
}
# A palette chosen from its menu: the value, its label and its colours on
# the button; committed as a choice is.
proc ::vmdkit::form::_palette_chosen {w n c} {
    variable V; variable D; variable S
    set V($w,$n) $c
    set lab [_label_of [dict get $S($w,labels) $n] $c]
    if {$D($w,$n) ne $lab} { set D($w,$n) $lab }
    _palette_image $w $n [dict get $S($w,fields) $n] $c
    commit $w $n
}
proc ::vmdkit::form::_palette_image {w n f c} {
    if {![winfo exists $f]} return
    set img ""
    if {$c ne ""} { catch {::vmdkit::plot::swatch $c} img }
    if {$img ni [image names]} { set img "" }
    if {[$f cget -image] ne $img} { $f configure -image $img }
}
proc ::vmdkit::form::_chosen {w n} {
    variable V; variable D; variable S
    set map [dict get $S($w,labels) $n]
    dict for {val lab} $map { if {$lab eq $D($w,$n)} { set V($w,$n) $val; break } }
    commit $w $n
}
# A choices field's boxes and summary from its value (only what differs).
proc ::vmdkit::form::_choices_show {w n} {
    variable S; variable V; variable C; variable D
    set map [dict get $S($w,labels) $n]
    set v $V($w,$n)
    if {![string is list $v]} { set v {} }
    set i 0
    set chosen {}
    foreach {c lab} $map {
        set on [expr {$c in $v}]
        if {![info exists C($w,$n,$i)] || $C($w,$n,$i) != $on} { set C($w,$n,$i) $on }
        if {$on} { lappend chosen $lab }
        incr i
    }
    set p [dict get $S($w,spec) params $n]
    if {![llength $chosen]} {
        set text "(none)"
        if {[dict exists $p empty]} { set text [dict get $p empty] }
    } elseif {[llength $chosen] <= 3} {
        set text [::join $chosen ", "]
    } else {
        set text "[llength $chosen] of [dict size $map]"
    }
    if {![info exists D($w,$n)] || $D($w,$n) ne $text} { set D($w,$n) $text }
}
# A box of a choices field clicked: the chosen, in the values' order, taken.
proc ::vmdkit::form::_picked {w n} {
    variable S; variable V; variable C
    if {![info exists S($w,labels)]} return
    set out {}
    set i 0
    foreach {c lab} [dict get $S($w,labels) $n] {
        if {$C($w,$n,$i)} { lappend out $c }
        incr i
    }
    set V($w,$n) $out
    _choices_show $w $n
    commit $w $n
}
proc ::vmdkit::form::_fold {w} {
    variable S; variable V
    if {$V($w,_more)} {
        grid $w.more -row $S($w,morerow) -column 0 -columnspan 2 -sticky ew
    } else {
        grid remove $w.more
    }
    set S($w,more) $V($w,_more)
}
proc ::vmdkit::form::_gone {w W} {
    variable S; variable V; variable D
    if {$W ne $w} return
    if {[info exists S($w,pending)]} { dict for {n id} $S($w,pending) { after cancel $id } }
    # (text typed and not yet taken: taken now, with no widget touched,
    # as a commit would take it; or dropped)
    if {[info exists S($w,moltoken)] && $S($w,moltoken) ne ""} { ::vmdkit::vmd::unlisten $S($w,moltoken) }
    if {[info exists S($w,typed)] && $S($w,typed) eq "take"} {
        foreach n [_typed_names $w] {
            set p [dict get $S($w,spec) params $n]
            set raw $V($w,$n)
            if {[::vmdkit::spec::why $S($w,spec) $n $raw] ne ""} continue
            set v [::vmdkit::spec::_norm $p $raw]
            if {[dict get $S($w,kept) $n] eq $v} continue
            dict set S($w,kept) $n $v
            if {$S($w,command) ne ""} {
                if {[catch {{*}$S($w,command) $n $v} err]} { ::vmdkit::log warning "vmdkit form: the command of $w failed: $err" }
            }
        }
    }
    array unset S $w,*
    array unset V $w,*
    array unset D $w,*
    variable C
    array unset C $w,*
}
proc ::vmdkit::form::_of {call w} {
    variable S
    if {![info exists S($w,spec)]} { ::vmdkit::fail {FORM USAGE} $call "$w is not a form (vmdkit form make)" }
}
proc ::vmdkit::form::_param {call w n} {
    variable S
    _of $call $w
    if {![dict exists $S($w,spec) params $n]} {
        ::vmdkit::fail {FORM USAGE} $call "the form has no parameter $n (it has [join [dict keys [dict get $S($w,spec) params]] {, }])"
    }
}

# Commit a field's text now (or every field's): checked, its message shown
# or cleared, kept when it is right, and the form's command called when it
# changed. Returns "" or what is wrong.
proc ::vmdkit::form::commit {w {n ""}} {
    set call "vmdkit form commit"
    variable S; variable V
    _of $call $w
    if {$n eq ""} {
        set out {}
        foreach m [dict keys [dict get $S($w,spec) params]] {
            set why [commit $w $m]
            if {$why ne ""} { lappend out $why }
        }
        return [join $out "; "]
    }
    _param $call $w $n
    if {[dict exists $S($w,pending) $n]} {
        after cancel [dict get $S($w,pending) $n]
        dict unset S($w,pending) $n
    }
    set p [dict get $S($w,spec) params $n]
    set raw $V($w,$n)
    dict set S($w,seen) $n $raw
    set why [::vmdkit::spec::why $S($w,spec) $n $raw]
    _show $w $n $why
    if {$why ne ""} { return "[dict get $p title] $why" }
    set v [::vmdkit::spec::_norm $p $raw]
    if {[dict get $S($w,kept) $n] eq $v} { _checks $w; return "" }
    dict set S($w,kept) $n $v
    if {[dict exists $S($w,notes) $n]} { _mol_note $w $n }
    _checks $w
    if {$S($w,command) ne ""} {
        if {[catch {{*}$S($w,command) $n $v} err]} { ::vmdkit::log warning "vmdkit form: the command of $w failed: $err" }
    }
    return ""
}
# A field's message: shown under it when there is one.
proc ::vmdkit::form::_show {w n why} {
    variable S
    lassign [dict get $S($w,msgs) $n] m r
    set field [dict get $S($w,fields) $n]
    if {$why eq ""} {
        if {[winfo manager $m] ne ""} { grid remove $m }
        catch {$field state !invalid}
        if {[dict exists $S($w,notes) $n]} { _mol_note $w $n }
        return
    }
    set text "[dict get $S($w,spec) params $n title] $why"
    if {[$m cget -text] ne $text} { $m configure -text $text }
    if {[dict exists $S($w,notes) $n]} {
        set nl [dict get $S($w,notes) $n]
        if {[winfo manager $nl] ne ""} { grid remove $nl }
    }
    grid $m -row $r -column 1 -sticky w
    catch {$field state invalid}
}
# The rules across parameters, on the values kept: their messages.
proc ::vmdkit::form::_checks {w} {
    variable S
    _shown $w
    set msgs {}
    foreach pr [::vmdkit::spec::problems $S($w,spec) $S($w,kept)] {
        if {[lindex $pr 0] eq ""} { lappend msgs [lindex $pr 1] }
    }
    set text [join $msgs "\n"]
    if {[$w.checks cget -text] ne $text} { $w.checks configure -text $text }
    if {$text eq ""} {
        if {[winfo manager $w.checks] ne ""} { grid remove $w.checks }
    } else {
        grid $w.checks -row $S($w,checksrow) -column 0 -columnspan 2 -sticky w -pady {4 0}
    }
}

# Every parameter's value, as kept (the last that was right of each).
proc ::vmdkit::form::values {w} {
    variable S
    _of "vmdkit form values" $w
    return $S($w,kept)
}
# What is wrong with the form's texts now: {name message} each (and the
# rules across parameters, name ""), none when every value is right.
proc ::vmdkit::form::problems {w} {
    variable S; variable V
    _of "vmdkit form problems" $w
    set P [dict create]
    foreach n [dict keys [dict get $S($w,spec) params]] { dict set P $n $V($w,$n) }
    ::vmdkit::spec::problems $S($w,spec) $P
}
# A parameter's value as kept.
proc ::vmdkit::form::get {w n} {
    variable S
    _param "vmdkit form get" $w $n
    dict get $S($w,kept) $n
}
# Put a value in a field, and commit it: checked, kept, its message shown;
# the form's command called only with -notify 1 (a value the user chose).
# Returns "" or what is wrong.
proc ::vmdkit::form::put {w n value {notify 0}} {
    set call "vmdkit form put"
    variable S; variable V; variable D
    _param $call $w $n
    set p [dict get $S($w,spec) params $n]
    # (a field is touched only when its value differs: on macOS any touch
    # draws the window again)
    if {$V($w,$n) ne $value} { set V($w,$n) $value }
    if {[dict get $p kind] eq "choice"} {
        set lab [_label_of [dict get $S($w,labels) $n] $value]
        if {$D($w,$n) ne $lab} { set D($w,$n) $lab }
        if {[dict exists $p palette] && [dict get $p palette] eq "1"} { _palette_image $w $n [dict get $S($w,fields) $n] $value }
    }
    if {[dict get $p kind] eq "choices"} { _choices_show $w $n }
    if {$notify} { return [commit $w $n] }
    set cmd $S($w,command)
    set S($w,command) ""
    try { set why [commit $w $n] } finally { set S($w,command) $cmd }
    return $why
}
# Has a field text typed and not yet committed (taken or refused)? With no
# name: the names of the fields that have. A check box, a choice and
# choices take what is chosen at once: never.
proc ::vmdkit::form::typed {w {n ""}} {
    variable S
    _of "vmdkit form typed" $w
    if {$n eq ""} { return [_typed_names $w] }
    _param "vmdkit form typed" $w $n
    expr {$n in [_typed_names $w]}
}
proc ::vmdkit::form::_typed_names {w} {
    variable S; variable V
    set out {}
    dict for {n p} [dict get $S($w,spec) params] {
        if {[dict get $p kind] in {bool choice choices}} continue
        if {![info exists V($w,$n)]} continue
        if {$V($w,$n) ne [dict get $S($w,seen) $n]} { lappend out $n }
    }
    return $out
}
# Is a parameter a list of files (a text of file names, or files)?
proc ::vmdkit::form::_many {p} {
    set kind [dict get $p kind]
    if {$kind eq "text" && [dict exists $p files] && [string is true -strict [dict get $p files]]} { return 1 }
    if {$kind eq "file" && [dict exists $p list] && [string is true -strict [dict get $p list]]} { return 1 }
    return 0
}

# The widget of a parameter's field (for tips, focus, tests).
proc ::vmdkit::form::field {w n} {
    variable S
    _param "vmdkit form field" $w $n
    dict get $S($w,fields) $n
}
# What a field's message says ("" when its value is right); with no name,
# what the rules across parameters say. (Not named message: Tk's message
# widget, T-NS2.)
proc ::vmdkit::form::why {w {n ""}} {
    variable S
    _of "vmdkit form why" $w
    if {$n eq ""} { return [$w.checks cget -text] }
    _param "vmdkit form why" $w $n
    set m [lindex [dict get $S($w,msgs) $n] 0]
    if {[winfo manager $m] eq ""} { return "" }
    $m cget -text
}
# Show the "more" settings (1) or fold them away (0); returns which.
proc ::vmdkit::form::more {w {show ""}} {
    variable S; variable V
    _of "vmdkit form more" $w
    if {![winfo exists $w.more]} { return 0 }
    if {$show ne ""} {
        if {![string is boolean -strict $show]} { ::vmdkit::fail {FORM USAGE} "vmdkit form more" "show is 1 or 0, not \"$show\"" }
        set V($w,_more) [expr {$show ? 1 : 0}]
        _fold $w
    }
    return $S($w,more)
}

# VMD's molecules, for a molecule field: top, then each as "number: name"
# (a choice puts its number in the field).
proc ::vmdkit::form::_molecules {w n} {
    variable S
    set cb [dict get $S($w,fields) $n]
    set vals [list top]
    foreach {m name} [::vmdkit::molpick::_vmd] { lappend vals "$m: $name" }
    if {[$cb cget -values] ne $vals} { $cb configure -values $vals }
}
proc ::vmdkit::form::_mol_chosen {w n} {
    variable V
    if {[regexp {^(\d+): } $V($w,$n) -> m]} { set V($w,$n) $m }
    commit $w $n
}
# VMD's molecules changed: the lists, and the notes.
proc ::vmdkit::form::_mols_heard {w news} {
    variable S
    if {![winfo exists $w] || ![info exists S($w,mols)]} return
    foreach n $S($w,mols) { _molecules $w $n; _mol_note $w $n }
}
# Under a molecule field with no message: what VMD has not, when its value
# (as kept) names no molecule VMD has now (deleted, not loaded yet).
proc ::vmdkit::form::_mol_note {w n} {
    variable S
    set nl [dict get $S($w,notes) $n]
    lassign [dict get $S($w,msgs) $n] m r
    set v [string trim [dict get $S($w,kept) $n]]
    set text ""
    if {[info commands ::molinfo] ne "" && $v ne "" && $v ne "top"} {
        set mols [::vmdkit::molpick::_vmd]
        if {[string is entier -strict $v]} {
            scan $v %lld id
            if {![dict exists $mols $id]} { set text "VMD has no molecule $id now" }
        } elseif {$v ni [dict values $mols]} {
            set text "VMD has no molecule named $v now"
        }
    }
    if {[$nl cget -text] ne $text} { $nl configure -text $text }
    if {$text eq "" || [winfo manager $m] ne ""} {
        if {[winfo manager $nl] ne ""} { grid remove $nl }
    } elseif {[winfo manager $nl] eq ""} {
        grid $nl -row $r -column 1 -sticky w
    }
}
# The columns a column field may name (the form's -columns).
proc ::vmdkit::form::_column_list {w} {
    variable S
    if {$S($w,columns) eq ""} { return {} }
    if {[catch {{*}$S($w,columns)} cols]} { return {} }
    return $cols
}
proc ::vmdkit::form::_columns {w cb} { $cb configure -values [_column_list $w] }
proc ::vmdkit::form::_columns_menu {w n m} {
    variable V
    $m delete 0 end
    set have $V($w,$n)
    foreach c [_column_list $w] {
        $m add command -label $c -command [list ::vmdkit::form::put $w $n [string trim "$have [list $c]"] 1]
    }
    # (an empty menu's last index: none in Tk 8.6, "" in Tk 9)
    if {[$m index end] in {none ""}} { $m add command -label "(no table)" -state disabled }
}
# A file chosen (to read or to write; several, for a list of files), as
# the field's value.
proc ::vmdkit::form::_browse {w n kind {many 0}} {
    variable S; variable V
    set opts [list -parent [winfo toplevel $w]]
    if {$S($w,folder) ne "" && [file isdirectory $S($w,folder)]} { lappend opts -initialdir $S($w,folder) }
    if {$kind eq "outfile"} {
        set fs [tk_getSaveFile {*}$opts]
        if {$fs ne ""} { set fs [list $fs] }
    } elseif {$many} {
        set fs [tk_getOpenFile -multiple 1 {*}$opts]
    } else {
        set fs [tk_getOpenFile {*}$opts]
        if {$fs ne ""} { set fs [list $fs] }
    }
    if {![llength $fs]} return
    _files_chosen $w $n $fs
}
# Files chosen for a file field as its button's dialog gives them, for
# tests and scripts, which cannot press a dialog (since 0.8.0). Returns
# what put returns: the field's message, "" when right.
proc ::vmdkit::form::choose {w n files} {
    set call "vmdkit form choose"
    variable S
    _param $call $w $n
    set p [dict get $S($w,spec) params $n]
    if {[dict get $p kind] ni {file outfile} && ![_many $p]} {
        ::vmdkit::fail {FORM USAGE} $call "$n is not a file field (a parameter of kind file or outfile, or a text of files)"
    }
    if {[catch {llength $files} k] || $k == 0} { ::vmdkit::fail {FORM USAGE} $call "files is a list of one file or more" }
    if {$k > 1 && ![_many $p]} { ::vmdkit::fail {FORM USAGE} $call "$n takes one file, not $k" }
    _files_chosen $w $n $files
}
# Files chosen in a field: named relative to the form's folder when they
# are inside it (-relative 1), else in full; a list of them for a
# parameter that is one, else the first. Returns what put returns.
proc ::vmdkit::form::_files_chosen {w n files} {
    variable S
    set p [dict get $S($w,spec) params $n]
    set names [lmap f $files { _relative $w $f }]
    if {[_many $p]} { return [put $w $n $names 1] }
    put $w $n [lindex $names 0] 1
}
proc ::vmdkit::form::_relative {w f} {
    variable S
    if {!$S($w,relative) || $S($w,folder) eq ""} { return $f }
    set dir [file split [file normalize $S($w,folder)]]
    set parts [file split [file normalize $f]]
    if {[llength $parts] <= [llength $dir] || [lrange $parts 0 [llength $dir]-1] ne $dir} { return $f }
    set rel [file join {*}[lrange $parts [llength $dir] end]]
    # (a name starting with ~ is a home folder to Tcl 8.6's file join: ./~name)
    if {[string index $rel 0] eq "~"} { set rel ./$rel }
    return $rel
}

package provide vmdkit::form 1.9.0
