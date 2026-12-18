# vmdkit::framefield — the frames of a molecule to use: first, last and
# step, each blank for its default (frame 0, the last frame, every frame),
# last -1 for the last frame, as the spec's frames statement and vmdkit node
# run -frames have them. Each is checked as it is committed (Return,
# leaving it, 600 ms after the last key), in a form's words; the frames
# they give for the molecule are counted beside them ("50 frames"), and
# counted again as VMD reads frames or the molecule goes (vmdkit molpick
# listen). The command hears the three values when they change and are
# right. From the first VMDFlow's frames box and DihedralView's frame
# window, made one field. docs/modules/framefield.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::spec 1.9
package require vmdkit::ui 1.9
package require vmdkit::tip 1.9
package require vmdkit::molpick 1.9
package require vmdkit::vmd 1.9

namespace eval ::vmdkit::framefield {
    # per field: command, prefix, molid, kept (first last step as kept),
    # pending (name -> after id), token (its listener), why (name ->
    # message), count (the frames counted, "" when none)
    variable S
    array set S {}
    # the entries' text: V(field,name)
    variable V
    array set V {}
    variable delay 600
    # the three values: what they are, their words (a form's: First frame
    # must be at least 0)
    variable spec ""
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::framefield::_spec {} {
    variable spec
    if {$spec eq ""} {
        set spec [::vmdkit::spec::parse {name frames
title "Frames"
help {The frames of a molecule to use.}
param first int "" "First frame" {The first frame used. Empty: frame 0.} min 0
param last int "" "Last frame" {The last frame used; -1: the molecule's last. Empty: the last.} min -1
param step int "" "Step" {Every n-th frame from the first. Empty: every frame.} min 1
check {last == -1 or first <= last} "The first frame must not come after the last."}]
    }
    return $spec
}

# Make a frames field w (a new frame of three entries and a count).
# -molid: the molecule whose frames are counted (a number, top, or "");
# -command: a command prefix called with first, last and step when they
# change and are right; -first, -last, -step: the values to begin with
# (blank: the defaults); -prefix: the plugin whose fonts its tips take.
# Returns w.
proc ::vmdkit::framefield::make {w args} {
    set call "vmdkit framefield make"
    variable S; variable V
    ::vmdkit::ui::_need_tk $call
    set o [::vmdkit::opts FRAMEFIELD $call {-molid "" -command "" -first "" -last "" -step "" -prefix ""} $args]
    if {![string is list [dict get $o -command]]} { ::vmdkit::fail {FRAMEFIELD USAGE} $call "-command is a command prefix" }
    if {[dict get $o -prefix] ne ""} { ::vmdkit::ui::_prefix $call [dict get $o -prefix] }
    set m [_molid $call [dict get $o -molid]]
    set s [_spec]
    set P [dict create]
    foreach n {first last step} {
        set v [dict get $o -$n]
        set why [::vmdkit::spec::why $s $n $v]
        if {$why ne ""} { ::vmdkit::fail {FRAMEFIELD VALUE} $call "-$n: [dict get $s params $n title] $why" }
        dict set P $n [::vmdkit::spec::_norm [dict get $s params $n] $v]
    }
    _rule $call $P
    if {[winfo exists $w]} { ::vmdkit::fail {FRAMEFIELD USAGE} $call "$w is there already: a frames field is a new window" }
    ttk::frame $w -style Holder.TFrame
    array set S [list $w,command [dict get $o -command] $w,prefix [dict get $o -prefix] $w,molid $m \
        $w,kept $P $w,pending {} $w,why {} $w,count ""]
    set c 0
    foreach n {first last step} lab {First Last Step} width {6 6 4} {
        set V($w,$n) [dict get $P $n]
        ttk::label $w.l_$n -text $lab
        ttk::entry $w.$n -textvariable ::vmdkit::framefield::V($w,$n) -width $width
        grid $w.l_$n -row 0 -column $c -sticky w -padx {0 3}
        grid $w.$n -row 0 -column [expr {$c + 1}] -sticky w -padx {0 8}
        incr c 2
        bind $w.$n <Return> [list ::vmdkit::framefield::commit $w $n]
        bind $w.$n <FocusOut> [list ::vmdkit::framefield::commit $w $n]
        bind $w.$n <KeyRelease> [list ::vmdkit::framefield::_later $w $n %K]
        _tip $w $w.$n [dict get $s params $n help]
        _tip $w $w.l_$n [dict get $s params $n help]
    }
    ttk::label $w.count -text "" -style Muted.TLabel
    grid $w.count -row 0 -column $c -sticky w
    ttk::label $w.msg -text "" -style Problem.TLabel -wraplength 320 -justify left
    grid columnconfigure $w $c -weight 1
    bind $w <Destroy> [list ::vmdkit::framefield::_gone $w %W]
    set S($w,token) [::vmdkit::vmd::listen [list ::vmdkit::framefield::_heard $w] -frames 1]
    _recount $w
    return $w
}

# The values as kept: {first last step}, each "" for its default.
proc ::vmdkit::framefield::get {w} {
    variable S
    _of "vmdkit framefield get" $w
    set P $S($w,kept)
    list [dict get $P first] [dict get $P last] [dict get $P step]
}

# Put the three values and commit them (notify 1: the command hears them
# when they changed). Returns what is wrong ("" when they are right).
proc ::vmdkit::framefield::put {w first last step {notify 0}} {
    set call "vmdkit framefield put"
    variable S; variable V
    _of $call $w
    if {![string is boolean -strict $notify]} { ::vmdkit::fail {FRAMEFIELD USAGE} $call "notify is 1 or 0, not \"$notify\"" }
    foreach n {first last step} { if {$V($w,$n) ne [set $n]} { set V($w,$n) [set $n] } }
    set cmd $S($w,command)
    if {![string is true -strict $notify]} { set S($w,command) "" }
    try {
        set why [_commit_all $w]
    } finally {
        if {[info exists S($w,command)]} { set S($w,command) $cmd }
    }
    return $why
}

# Commit an entry's text now (or all three): checked, its message shown or
# cleared, kept when right, the command called when the values changed.
# Returns "" or what is wrong.
proc ::vmdkit::framefield::commit {w {name ""}} {
    set call "vmdkit framefield commit"
    variable S
    _of $call $w
    if {$name eq ""} { return [_commit_all $w] }
    if {$name ni {first last step}} { ::vmdkit::fail {FRAMEFIELD USAGE} $call "name is first, last or step, not \"$name\"" }
    _commit $w $name
    _settle $w
}
proc ::vmdkit::framefield::_commit_all {w} {
    foreach n {first last step} { _commit $w $n }
    _settle $w
}
# One entry's text, checked; kept (in a copy) when right.
proc ::vmdkit::framefield::_commit {w n} {
    variable S; variable V
    if {[dict exists $S($w,pending) $n]} {
        after cancel [dict get $S($w,pending) $n]
        dict unset S($w,pending) $n
    }
    set s [_spec]
    set p [dict get $s params $n]
    set raw $V($w,$n)
    set why [::vmdkit::spec::why $s $n $raw]
    if {$why ne ""} {
        dict set S($w,why) $n "[dict get $p title] $why"
        catch {$w.$n state invalid}
        return
    }
    dict unset S($w,why) $n
    catch {$w.$n state !invalid}
    dict set S($w,next) $n [::vmdkit::spec::_norm $p $raw]
}
# After commits: the rule across the three, the values kept when all are
# right and changed (the command told), the message and the count shown.
proc ::vmdkit::framefield::_settle {w} {
    variable S
    set why [join [dict values $S($w,why)] "; "]
    if {$why eq "" && [info exists S($w,next)]} {
        set P [dict merge $S($w,kept) $S($w,next)]
        set rule [_rule_why $P]
        if {$rule ne ""} {
            set why $rule
        } elseif {$P ne $S($w,kept)} {
            set S($w,kept) $P
            if {$S($w,command) ne ""} {
                if {[catch {{*}$S($w,command) [dict get $P first] [dict get $P last] [dict get $P step]} err]} {
                    ::vmdkit::log warning "vmdkit framefield: the command of $w failed: $err"
                }
            }
        }
    }
    if {$why eq ""} { unset -nocomplain S($w,next) }
    _message $w $why
    _recount $w
    return $why
}
proc ::vmdkit::framefield::_rule_why {P} {
    foreach pr [::vmdkit::spec::problems [_spec] $P] {
        if {[lindex $pr 0] eq ""} { return [lindex $pr 1] }
    }
    return ""
}
proc ::vmdkit::framefield::_rule {call P} {
    set why [_rule_why $P]
    if {$why ne ""} { ::vmdkit::fail {FRAMEFIELD VALUE} $call $why }
}
proc ::vmdkit::framefield::_message {w why} {
    if {[$w.msg cget -text] ne $why} { $w.msg configure -text $why }
    if {$why eq ""} {
        if {[winfo manager $w.msg] ne ""} { grid remove $w.msg }
    } else {
        grid $w.msg -row 1 -column 0 -columnspan 7 -sticky w -pady {2 0}
    }
}

# How many frames the values give for the molecule now ("" when there is
# no molecule, or they give none: why says why).
proc ::vmdkit::framefield::count {w} {
    variable S
    _of "vmdkit framefield count" $w
    _recount $w
    return $S($w,count)
}

# What is wrong ("" when the values are right and give frames of the
# molecule): a value refused, the rule across them, or the molecule's
# frames ("frame 60: molecule 0 has 50 frames (0 to 49)").
proc ::vmdkit::framefield::why {w} {
    variable S
    _of "vmdkit framefield why" $w
    _recount $w
    set why [$w.msg cget -text]
    if {$why ne ""} { return $why }
    return $S($w,counted)
}

# The molecule whose frames are counted (a number, top, or ""); with one
# given, it becomes the field's. Returns it.
proc ::vmdkit::framefield::molid {w {molid "\0"}} {
    set call "vmdkit framefield molid"
    variable S
    _of $call $w
    if {$molid ne "\0"} {
        set S($w,molid) [_molid $call $molid]
        _recount $w
    }
    return $S($w,molid)
}

#---------------------------------------------------------------------------

proc ::vmdkit::framefield::_of {call w} {
    variable S
    if {![info exists S($w,kept)]} { ::vmdkit::fail {FRAMEFIELD USAGE} $call "$w is not a frames field (vmdkit framefield make)" }
}
proc ::vmdkit::framefield::_molid {call m} {
    if {$m eq "" || $m eq "top"} { return $m }
    if {![string is entier -strict [string trim $m]] || [string trim $m] < 0} {
        ::vmdkit::fail {FRAMEFIELD USAGE} $call "-molid is a molecule's number, top or \"\", not \"$m\""
    }
    scan [string trim $m] %lld n
    return $n
}
proc ::vmdkit::framefield::_tip {w widget text} {
    variable S
    if {$S($w,prefix) ne ""} { ::vmdkit::tip::add $widget $text -prefix $S($w,prefix) } else { ::vmdkit::tip::add $widget $text }
}
proc ::vmdkit::framefield::_later {w n key} {
    variable S; variable delay
    if {$key in {Return Tab ISO_Left_Tab Shift_L Shift_R Control_L Control_R Alt_L Alt_R Meta_L Meta_R}} return
    if {[dict exists $S($w,pending) $n]} { after cancel [dict get $S($w,pending) $n] }
    dict set S($w,pending) $n [after $delay [list ::vmdkit::framefield::commit $w $n]]
}
# The frames counted for the molecule and the values kept: the count's
# text ("50 frames"), or why there are none, shown beside the entries.
proc ::vmdkit::framefield::_recount {w} {
    variable S
    set m $S($w,molid)
    set n ""
    set said ""
    if {[info commands ::molinfo] eq ""} {
        set text ""
    } else {
        if {$m eq "top"} { set m [::molinfo top] }
        if {$m eq "" || $m < 0 || $m ni [::molinfo list]} {
            set text "no molecule"
        } else {
            set P $S($w,kept)
            if {[catch {_frames $m [dict get $P first] [dict get $P last] [dict get $P step]} fs]} {
                set said $fs
                set text $fs
            } else {
                set n [llength $fs]
                if {$n == 1} { set text "1 frame" } else { set text "$n frames" }
            }
        }
    }
    set S($w,count) $n
    set S($w,counted) $said
    if {$said ne ""} { set style Problem.TLabel } else { set style Muted.TLabel }
    if {[$w.count cget -text] ne $text} { $w.count configure -text $text }
    # (the logical style, which vmdkit theme track maps to the plugin's look)
    _restyle $w.count $style
}
proc ::vmdkit::framefield::_restyle {lab style} {
    # (a tracked window's label has its look's style, MpF.Muted.TLabel:
    # keep the look, change the role)
    set cur [$lab cget -style]
    set want $style
    regexp {^(.*\.)?(?:Muted|Problem)\.TLabel$} $cur -> lead
    if {[info exists lead]} { set want $lead$style }
    if {$cur ne $want} { $lab configure -style $want }
}
# The frames from first to last, every step, of molecule m (VMD's
# numframes; messages as vmdkit vmd frames words them).
proc ::vmdkit::framefield::_frames {m first last step} {
    if {$first eq ""} { set first 0 }
    if {$last eq ""} { set last -1 }
    if {$step eq ""} { set step 1 }
    set nf [::molinfo $m get numframes]
    if {$nf < 1} { error "molecule $m has no frames" }
    if {$last < 0} { set last [expr {$nf - 1}] }
    foreach {f what} [list $first "first frame" $last "last frame"] {
        if {$f >= $nf} {
            if {$nf == 1} { set has "1 frame (0)" } else { set has "$nf frames (0 to [expr {$nf - 1}])" }
            error "$what $f: molecule $m has $has"
        }
    }
    if {$first > $last} { error "the first frame ($first) comes after the last ($last)" }
    set out {}
    for {set f $first} {$f <= $last} {incr f $step} { lappend out $f }
    return $out
}
proc ::vmdkit::framefield::_heard {w news} {
    if {![winfo exists $w]} return
    _recount $w
}
proc ::vmdkit::framefield::_gone {w W} {
    variable S; variable V
    if {$W ne $w} return
    if {[info exists S($w,pending)]} { dict for {n id} $S($w,pending) { after cancel $id } }
    if {[info exists S($w,token)]} { ::vmdkit::vmd::unlisten $S($w,token) }
    array unset S $w,*
    array unset V $w,*
}

package provide vmdkit::framefield 1.9.0
