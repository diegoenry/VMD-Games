# vmdkit::sandbox — VMD left as found: VMD's state as a value, the
# differences between two states, and a check that a script leaves VMD as
# it found it (the testkit's VMD part: it needs VMD). Molecules made from
# data, for tests. From the first VMDKit (lib/vmd/sandbox.tcl), which
# generalised the first VMDFlow's tests/tools/check_node.tcl; what VMD lets
# a script read was measured in VMD 2.1a1. docs/modules/sandbox.md
# describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::testkit 1.9

namespace eval ::vmdkit::sandbox {
    # what VMD gives an atom that was told nothing (measured, VMD 2.1a1)
    variable defaults {name X type X resname UNK resid 0 chain X segname {} element X mass 12.0 charge 0.0
                       beta 0.0 occupancy 1.0 radius 1.5 altloc {}}
    namespace export {[a-z]*}
    namespace ensemble create
}

proc ::vmdkit::sandbox::_need {call} {
    if {[info commands ::molinfo] eq "" || [info commands ::atomselect] eq ""} {
        ::vmdkit::fail {SANDBOX STATE} $call "this needs VMD, to read its state"
    }
}

# VMD's state: a dict {atomselect molecules top mol display defaults
# colorscale next_rep traces after}. mol: per molecule looked into
# (-molecules all, or ids), {frame numframes numatoms drawn volumes reps
# graphics views coords}: reps {name style color selection material shown}
# each, coords a CRC-32 of each frame's x, y and z (-coords 0: not read, for
# a trajectory too large to read twice). next_rep: the settings the next mol
# addrep would use (they have no getter: a representation is added to the
# first molecule that takes one, read and deleted; -next_rep 0: not read).
proc ::vmdkit::sandbox::state {args} {
    set call "vmdkit sandbox state"
    _need $call
    set o [::vmdkit::opts SANDBOX $call {-molecules all -coords 1 -next_rep 1} $args]
    foreach k {-coords -next_rep} {
        if {![string is boolean -strict [dict get $o $k]]} { ::vmdkit::fail {SANDBOX USAGE} $call "$k is 1 or 0" }
    }
    set which [dict get $o -molecules]
    set st [dict create]
    dict set st atomselect [lsort -dictionary [::atomselect list]]
    set ids [::molinfo list]
    dict set st molecules $ids
    dict set st top [::molinfo top]
    set per [dict create]
    foreach m $ids {
        if {$which ne "all" && $m ni $which} continue
        lassign [::molinfo $m get {frame numframes numatoms numreps drawn numvolumedata}] frame nf na nr drawn nv
        set reps {}
        for {set i 0} {$i < $nr} {incr i} {
            lassign [::molinfo $m get [list [list rep $i] [list color $i] [list selection $i] [list material $i]]] style color sel material
            lappend reps [list [::mol repname $m $i] $style $color $sel $material [::mol showrep $m $i]]
        }
        set crcs {}
        if {[dict get $o -coords] && $na > 0 && $nf > 0} {
            # (one checksum per frame; the selection made for it is deleted,
            # whatever happens)
            set s [uplevel #0 [list ::atomselect $m all]]
            try {
                for {set f 0} {$f < $nf} {incr f} {
                    $s frame $f
                    lappend crcs [zlib crc32 [binary format f*f*f* [$s get x] [$s get y] [$s get z]]]
                }
            } finally {
                uplevel #0 [list $s delete]
            }
        }
        dict set per $m [dict create frame $frame numframes $nf numatoms $na drawn $drawn volumes $nv reps $reps \
            graphics [::graphics $m list] views [::molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}] coords $crcs]
    }
    dict set st mol $per
    set disp [dict create]
    foreach k {size projection depthcue} { if {![catch {::display get $k} v]} { dict set disp $k $v } }
    if {![catch {::axes location} v]} { dict set disp axes $v }
    dict set st display $disp
    set next {}
    if {[dict get $o -next_rep]} {
        foreach m $ids {
            set n [::molinfo $m get numreps]
            if {[catch {::mol addrep $m}]} continue
            if {[::molinfo $m get numreps] == $n + 1} {
                lassign [::molinfo $m get [list [list rep $n] [list color $n] [list selection $n] [list material $n]]] style color sel material
                set next [dict create style $style color $color selection $sel material $material]
                ::mol delrep $n $m
                break
            }
        }
    }
    dict set st next_rep $next
    set defs [dict create]
    foreach k {style color selection material} { if {![catch {::mol default $k} v]} { dict set defs $k $v } }
    dict set st defaults $defs
    set scale [dict create]
    foreach k {method midpoint min max} { if {![catch {::colorinfo scale $k} v]} { dict set scale $k $v } }
    dict set st colorscale $scale
    # traces on the two arrays VMD writes, and on their elements: each one
    # there, and each molecule id up to 32 past the highest (a molecule
    # deleted may have left one)
    set traces [dict create]
    foreach var {vmd_frame vmd_molecule} {
        set names [list ::$var]
        set hi -1
        foreach m $ids { if {$m > $hi} { set hi $m } }
        for {set i 0} {$i <= $hi + 32} {incr i} { lappend names ::${var}($i) }
        if {[array exists ::$var]} { foreach e [array names ::$var] { if {"::${var}($e)" ni $names} { lappend names ::${var}($e) } } }
        foreach name $names {
            if {![catch {trace info variable $name} t] && [llength $t]} { dict set traces [string range $name 2 end] $t }
        }
    }
    dict set st traces $traces
    set pending {}
    foreach id [after info] { if {![catch {after info $id} what]} { lappend pending $what } }
    dict set st after [lsort $pending]
    return $st
}

# The differences between two states: a list of {kind message}. Kinds:
# atomselect molecules top frame frames atoms drawn volumes
# representations graphics views coordinates display next_rep defaults
# colorscale traces after.
proc ::vmdkit::sandbox::diff {before after} {
    set call "vmdkit sandbox diff"
    foreach v [list $before $after] {
        foreach k {atomselect molecules top mol display next_rep defaults colorscale traces after} {
            if {[catch {dict get $v $k}]} { ::vmdkit::fail {SANDBOX USAGE} $call "not a state of VMD (vmdkit sandbox state): no $k" }
        }
    }
    set out {}
    set a [dict get $before atomselect]; set b [dict get $after atomselect]
    foreach s $b { if {$s ni $a} { lappend out [list atomselect "$s left behind"] } }
    foreach s $a { if {$s ni $b} { lappend out [list atomselect "$s, made before, deleted"] } }
    set a [dict get $before molecules]; set b [dict get $after molecules]
    foreach m $b { if {$m ni $a} { lappend out [list molecules "molecule $m added"] } }
    foreach m $a { if {$m ni $b} { lappend out [list molecules "molecule $m deleted"] } }
    if {[dict get $before top] ne [dict get $after top]} { lappend out [list top "the top molecule: [dict get $before top], now [dict get $after top]"] }
    dict for {m x} [dict get $before mol] {
        if {![dict exists $after mol $m]} continue
        set y [dict get $after mol $m]
        foreach {k kind what} {frame frame "the frame shown" numframes frames "frames" numatoms atoms "atoms" drawn drawn "drawn" volumes volumes "volumes"} {
            if {[dict get $x $k] ne [dict get $y $k]} { lappend out [list $kind "molecule $m: $what: [dict get $x $k], now [dict get $y $k]"] }
        }
        if {[dict get $x reps] ne [dict get $y reps]} {
            lappend out [list representations "molecule $m: representations [list [dict get $x reps]], now [list [dict get $y reps]]"]
        }
        if {[dict get $x graphics] ne [dict get $y graphics]} { lappend out [list graphics "molecule $m: graphics [dict get $x graphics], now [dict get $y graphics]"] }
        if {[dict get $x views] ne [dict get $y views]} { lappend out [list views "molecule $m: its view moved"] }
        # (the frames both have: frames added or deleted are said above)
        set cx [dict get $x coords]; set cy [dict get $y coords]
        set nf [expr {min([llength $cx], [llength $cy])}]
        set cx [lrange $cx 0 [expr {$nf - 1}]]; set cy [lrange $cy 0 [expr {$nf - 1}]]
        if {$nf && $cx ne $cy} {
            set fs {}
            set f 0
            foreach p $cx q $cy {
                if {$p ne $q} { lappend fs $f }
                incr f
            }
            if {[llength $fs] > 10} { set fs "[join [lrange $fs 0 9] {, }] … ([llength $fs] frames)" } else { set fs [join $fs {, }] }
            lappend out [list coordinates "molecule $m: coordinates changed at frames $fs"]
        }
    }
    foreach {k kind} {display display next_rep next_rep defaults defaults colorscale colorscale traces traces} {
        if {[dict get $before $k] ne [dict get $after $k]} { lappend out [list $kind "$k: [list [dict get $before $k]], now [list [dict get $after $k]]"] }
    }
    set a [dict get $before after]; set b [dict get $after after]
    foreach e $b { if {$e ni $a} { lappend out [list after "an event left pending: [string range $e 0 120]"] } }
    return $out
}

# One check of the harness: the script (run where check is called) leaves
# VMD as found. -changes: the kinds of difference it is meant to make (an
# alignment: coordinates); it passes when exactly those are seen. A script
# that fails fails the check. Outside VMD: a named skip. Returns the
# differences.
proc ::vmdkit::sandbox::check {name script args} {
    set call "vmdkit sandbox check"
    set o [::vmdkit::opts SANDBOX $call {-changes {} -molecules all -coords 1 -next_rep 1} $args]
    if {[info commands ::molinfo] eq "" || [info commands ::atomselect] eq ""} {
        ::vmdkit::testkit::skip $name "no VMD here"
        return {}
    }
    set opts [list -molecules [dict get $o -molecules] -coords [dict get $o -coords] -next_rep [dict get $o -next_rep]]
    set before [state {*}$opts]
    set code [catch {uplevel 1 $script} r]
    set after [state {*}$opts]
    set diffs [diff $before $after]
    set declared [dict get $o -changes]
    set problems {}
    if {$code == 1} { lappend problems "the script failed: $r" }
    set seen {}
    foreach d $diffs {
        lassign $d kind msg
        if {$kind ni $seen} { lappend seen $kind }
        if {$kind ni $declared} { lappend problems $msg }
    }
    foreach k $declared { if {$k ni $seen} { lappend problems "no $k changed, as it was meant to" } }
    foreach p $problems { ::vmdkit::testkit::note "$name: $p" }
    ::vmdkit::testkit::same $name $problems {}
    return $diffs
}

# A molecule made in VMD from data: {name N atoms {{key value …} …} frames
# {{{x y z} …} …} bonds {{i j} …}}. atoms: one dict per atom, any of VMD's
# atom fields that can be set (name type resname resid chain segname
# element mass charge beta occupancy radius altloc …; not insertion, which
# VMD does not let a script set); a field an atom does not give is VMD's
# default. frames: one list of positions per frame. bonds: pairs of atom
# indices. The molecule is reanalysed (a molecule made from atoms and never
# analysed crashes VMD when asked for its fragments, T-VMD18; without
# bonds each atom is a residue of its own). Returns its number.
proc ::vmdkit::sandbox::new_molecule {spec} {
    set call "vmdkit sandbox new_molecule"
    _need $call
    variable defaults
    if {[catch {dict size $spec}]} { ::vmdkit::fail {SANDBOX USAGE} $call "a molecule is {name … atoms {…} frames {…} bonds {…}}" }
    dict for {k v} $spec {
        if {$k ni {name atoms frames bonds}} { ::vmdkit::fail {SANDBOX USAGE} $call "no key \"$k\"; the keys are name, atoms, frames and bonds" }
    }
    if {![dict exists $spec atoms] || ![llength [dict get $spec atoms]]} { ::vmdkit::fail {SANDBOX USAGE} $call "it needs atoms: one {key value …} for each" }
    set atoms [dict get $spec atoms]
    set n [llength $atoms]
    set keys {}
    set i 0
    foreach a $atoms {
        if {[catch {dict size $a}]} { ::vmdkit::fail {SANDBOX USAGE} $call "atom $i is not {key value …}" }
        foreach k [dict keys $a] {
            if {$k in {index serial residue fragment x y z insertion}} { ::vmdkit::fail {SANDBOX USAGE} $call "atom $i: $k is not set from data (VMD makes it, or does not let a script set it)" }
            if {$k ni $keys} { lappend keys $k }
        }
        incr i
    }
    set frames {}
    if {[dict exists $spec frames]} { set frames [dict get $spec frames] }
    set f 0
    foreach fr $frames {
        if {[llength $fr] != $n} { ::vmdkit::fail {SANDBOX USAGE} $call "frame $f has [llength $fr] positions for $n atoms" }
        foreach p $fr {
            if {[llength $p] != 3} { ::vmdkit::fail {SANDBOX USAGE} $call "frame $f: a position is {x y z}" }
            foreach x $p { if {![string is double -strict $x]} { ::vmdkit::fail {SANDBOX USAGE} $call "frame $f: \"$x\" is not a number" } }
        }
        incr f
    }
    set bonds {}
    if {[dict exists $spec bonds]} { set bonds [dict get $spec bonds] }
    foreach b $bonds {
        if {[llength $b] != 2 || ![string is integer -strict [lindex $b 0]] || ![string is integer -strict [lindex $b 1]] ||
                [lindex $b 0] < 0 || [lindex $b 1] < 0 || [lindex $b 0] >= $n || [lindex $b 1] >= $n} {
            ::vmdkit::fail {SANDBOX USAGE} $call "a bond is {i j}, two atoms' indices from 0 to [expr {$n - 1}], not \"$b\""
        }
    }
    set m [::mol new atoms $n]
    if {[catch {
        foreach fr $frames { ::animate dup $m }
        set s [uplevel #0 [list ::atomselect $m all]]
        try {
            foreach k $keys {
                set vals {}
                foreach a $atoms {
                    if {[dict exists $a $k]} {
                        lappend vals [dict get $a $k]
                    } elseif {[dict exists $defaults $k]} {
                        lappend vals [dict get $defaults $k]
                    } else {
                        error "atom field $k: give it for every atom (VMD's default for it is not known here)"
                    }
                }
                $s set $k $vals
            }
            set f 0
            foreach fr $frames {
                $s frame $f
                $s set {x y z} $fr
                incr f
            }
            if {[llength $bonds]} {
                set per [lrepeat $n {}]
                foreach b $bonds {
                    lassign $b x y
                    lset per $x [linsert [lindex $per $x] end $y]
                    lset per $y [linsert [lindex $per $y] end $x]
                }
                $s setbonds $per
            }
        } finally {
            uplevel #0 [list $s delete]
        }
        ::mol reanalyze $m
        if {[dict exists $spec name] && [dict get $spec name] ne ""} { ::mol rename $m [dict get $spec name] }
        if {[llength $frames]} { ::molinfo $m set frame 0 }
    } err]} {
        catch {::mol delete $m}
        ::vmdkit::fail {SANDBOX VALUE} $call $err
    }
    return $m
}

package provide vmdkit::sandbox 1.9.0
