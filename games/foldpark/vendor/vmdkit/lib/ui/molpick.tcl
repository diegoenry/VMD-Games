# vmdkit::molpick — a molecule chooser that follows VMD: a list of VMD's
# molecules ("top" first when asked), kept as molecules are loaded,
# renamed, made top and deleted, with a command that hears the value when
# it changes. VMD 2.1a1 says so through global arrays it writes at once,
# inside mol new, mol rename, mol top and mol delete: vmd_molecule(m) (4:
# m became top, 1: made, 2: renamed, 0: deleted; when the top molecule is
# deleted, the new top, or -1, is written first) and
# vmd_initialize_structure(m) (1: made, 0: deleted); vmd_frame(m) is the
# frame shown, written for each frame read and when it moves. The chooser
# never reads VMD while VMD writes them (a molecule half made): it hears
# them and looks after the event loop is idle, and it binds no widget to a
# variable VMD writes (that crashes VMD during mol new). It hears them
# through vmdkit vmd listen, as the form's molecule fields and the frames
# field do.
# docs/modules/molpick.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::ui 1.9
package require vmdkit::vmd 1.9

namespace eval ::vmdkit::molpick {
    # per chooser: command, top (1: "top" is a choice), prefix, value,
    # choices (label -> value), token (its listener)
    variable S
    array set S {}
    # the text a chooser shows: its own variable, never one VMD writes
    variable D
    array set D {}
    namespace export {[a-z]*}
    namespace ensemble create
}

# Make a chooser w (a new read-only ttk::combobox). -command: a command
# prefix called with the value when it changes (chosen, put with notify,
# or the molecule chosen deleted); -top: "top" is a choice (it follows
# VMD's top molecule); -value: the first value (by default top, else the
# top molecule, else none); -prefix: the plugin whose fonts its tip takes;
# -width: in characters. Returns w.
proc ::vmdkit::molpick::make {w args} {
    set call "vmdkit molpick make"
    variable S; variable D
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts MOLPICK $call {-command "" -top 1 -value "\0" -prefix "" -width 24} $args]
    if {![string is boolean -strict [dict get $o -top]]} { ::vmdkit::fail {MOLPICK USAGE} $call "-top is 1 or 0, not \"[dict get $o -top]\"" }
    if {![string is list [dict get $o -command]]} { ::vmdkit::fail {MOLPICK USAGE} $call "-command is a command prefix" }
    if {![string is integer -strict [dict get $o -width]] || [dict get $o -width] < 4} { ::vmdkit::fail {MOLPICK USAGE} $call "-width is a whole number of characters, 4 or more" }
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    if {[winfo exists $w]} { ::vmdkit::fail {MOLPICK USAGE} $call "$w is there already: a chooser is a new window" }
    set top [string is true -strict [dict get $o -top]]
    set v [dict get $o -value]
    if {$v eq "\0"} {
        if {$top} { set v top } else { set v [_top_molecule] }
    } else {
        set why [_why $v $top]
        if {$why ne ""} { ::vmdkit::fail {MOLPICK VALUE} $call $why }
        set v [_canon $v]
    }
    ttk::combobox $w -state readonly -width [dict get $o -width] -textvariable ::vmdkit::molpick::D($w)
    array set S [list $w,command [dict get $o -command] $w,top $top $w,prefix [dict get $o -prefix] $w,value $v $w,choices {}]
    set D($w) ""
    bind $w <<ComboboxSelected>> [list ::vmdkit::molpick::_chosen $w]
    bind $w <Destroy> [list ::vmdkit::molpick::_gone $w %W]
    set S($w,token) [::vmdkit::vmd::listen [list ::vmdkit::molpick::_heard $w]]
    _sync $w
    return $w
}

# The value: a molecule's number, top, or "" when there is no molecule. A
# molecule chosen and deleted since (the event loop not yet idle) is seen
# now.
proc ::vmdkit::molpick::get {w} {
    variable S
    _of "vmdkit molpick get" $w
    _sync $w
    return $S($w,value)
}

# Put a value: a molecule VMD has, top (when it is a choice), or "" (none).
# notify 1: the command hears it when it changed. Returns the value.
proc ::vmdkit::molpick::put {w value {notify 0}} {
    set call "vmdkit molpick put"
    variable S
    _of $call $w
    if {![string is boolean -strict $notify]} { ::vmdkit::fail {MOLPICK USAGE} $call "notify is 1 or 0, not \"$notify\"" }
    set why [_why $value $S($w,top)]
    if {$why ne ""} { ::vmdkit::fail {MOLPICK VALUE} $call $why }
    _sync $w
    _set $w [_canon $value] [string is true -strict $notify]
    return $S($w,value)
}

# The molecules the chooser lists, by number, in VMD's order.
proc ::vmdkit::molpick::molecules {w} {
    variable S
    _of "vmdkit molpick molecules" $w
    _sync $w
    set out {}
    foreach {lab v} $S($w,choices) { if {$v ne "top"} { lappend out $v } }
    return $out
}

# What a chooser shows for a value, by default its own ("0: protein.psf",
# "top (0: protein.psf)", "(no molecule)"). (Not named label: Tk's label,
# T-NS2.)
proc ::vmdkit::molpick::shown {w {value "\0"}} {
    variable S
    _of "vmdkit molpick shown" $w
    _sync $w
    if {$value eq "\0"} { set value $S($w,value) }
    _label_of $value [_vmd]
}

#---------------------------------------------------------------------------
# A chooser
#---------------------------------------------------------------------------

proc ::vmdkit::molpick::_of {call w} {
    variable S
    if {![info exists S($w,value)]} { ::vmdkit::fail {MOLPICK USAGE} $call "$w is not a molecule chooser (vmdkit molpick make)" }
}
# VMD's molecules now, {molid name} each ({} outside VMD).
proc ::vmdkit::molpick::_vmd {} {
    if {[info commands ::molinfo] eq ""} { return {} }
    set out {}
    foreach m [::molinfo list] {
        if {[catch {::molinfo $m get name} name]} continue
        lappend out $m $name
    }
    return $out
}
proc ::vmdkit::molpick::_top_molecule {} {
    if {[info commands ::molinfo] eq ""} { return "" }
    set t [::molinfo top]
    if {$t < 0} { return "" }
    return $t
}
# What is wrong with a value ("" when right).
proc ::vmdkit::molpick::_why {v top} {
    if {$v eq ""} { return "" }
    if {$v eq "top"} {
        if {$top} { return "" }
        return "top is not a choice here (-top 0): give a molecule's number"
    }
    if {![string is entier -strict [string trim $v]]} { return "a molecule is its number, top or \"\", not \"$v\"" }
    set m [_canon $v]
    if {![dict exists [_vmd] $m]} { return "VMD has no molecule $m" }
    return ""
}
proc ::vmdkit::molpick::_canon {v} {
    if {$v eq "" || $v eq "top"} { return $v }
    # (a number as VMD gives it: 010 is ten)
    scan [string trim $v] %lld n
    return $n
}
proc ::vmdkit::molpick::_label_of {v mols} {
    if {$v eq "top"} {
        set t [_top_molecule]
        if {$t ne "" && [dict exists $mols $t]} { return "top ($t: [dict get $mols $t])" }
        return "top"
    }
    if {$v eq ""} { return "(no molecule)" }
    if {[dict exists $mols $v]} { return "$v: [dict get $mols $v]" }
    return "$v: (deleted)"
}
# The list and the text shown made again from VMD; the value kept unless
# its molecule is gone: then top when it is a choice, else VMD's top
# molecule, else none. With loaded 1 (VMD said a molecule came) a chooser
# that had none takes the top molecule. The command hears a new value.
proc ::vmdkit::molpick::_sync {w {loaded 0}} {
    variable S
    set mols [_vmd]
    set choices {}
    if {$S($w,top)} { lappend choices [_label_of top $mols] top }
    dict for {m name} $mols { lappend choices "$m: $name" $m }
    set S($w,choices) $choices
    set v $S($w,value)
    set nv $v
    if {$v ne "top" && $v ne "" && ![dict exists $mols $v]} {
        if {$S($w,top)} { set nv top } else { set nv [_top_molecule] }
    } elseif {$v eq "" && $loaded} {
        set nv [_top_molecule]
    }
    if {$nv ne $v} {
        _set $w $nv 1 $mols
    } else {
        _show $w $mols
    }
}
proc ::vmdkit::molpick::_show {w mols} {
    variable S; variable D
    set lab [_label_of $S($w,value) $mols]
    # (a widget is touched only when what it shows differs: on macOS any
    # change draws the window again)
    if {$D($w) ne $lab} { set D($w) $lab }
    set labels [dict keys $S($w,choices)]
    if {[$w cget -values] ne $labels} { $w configure -values $labels }
}
proc ::vmdkit::molpick::_set {w v notify {mols "\0"}} {
    variable S
    if {$mols eq "\0"} { set mols [_vmd] }
    set old $S($w,value)
    set S($w,value) $v
    _show $w $mols
    if {$notify && $v ne $old && $S($w,command) ne ""} {
        if {[catch {{*}$S($w,command) $v} err]} { ::vmdkit::log warning "vmdkit molpick: the command of $w failed: $err" }
    }
}
proc ::vmdkit::molpick::_chosen {w} {
    variable S; variable D
    set lab $D($w)
    set v ""
    foreach {l val} $S($w,choices) {
        if {$l eq $lab} { set v $val; break }
    }
    if {$v eq "" && ![llength $S($w,choices)]} return
    _set $w $v 1
}
proc ::vmdkit::molpick::_heard {w news} {
    if {![winfo exists $w]} return
    _sync $w 1
}
proc ::vmdkit::molpick::_gone {w W} {
    variable S; variable D
    if {$W ne $w} return
    if {[info exists S($w,token)]} { ::vmdkit::vmd::unlisten $S($w,token) }
    array unset S $w,*
    array unset D $w
}

package provide vmdkit::molpick 1.9.0
