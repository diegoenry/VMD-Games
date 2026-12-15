# vmdkit::vmd — VMD borrowed and put back (layer L1: VMD, no Tk). What a
# plugin reads it gives back as it was: every atom selection it borrows is
# freed (vmd sel, release, scope), coordinates it moves for a measure are
# set back exactly (with_coords), the frame shown, the top molecule and the
# views are left as they were. What it changes on purpose (aligned frames,
# a colouring, a map) it records with the script that undoes it, and put
# back undoes them, newest first. Molecules it loaded are its own: kept
# between runs, taken over again when unchanged, removed on request, never
# deleted when the user changed them since. VMD's traps (docs/traps.md
# T-VMD1 to T-VMD11) are guarded here: selections made at the global level,
# events processed only when VMD's input allows it, a new molecule's top and
# views put back, renders checked whole. From the first VMDFlow
# (vmdstate.tcl and the Load and Render nodes of nodes.tcl).
# docs/modules/vmd.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9
package require vmdkit::num 1.9
package require vmdkit::files 1.9
package require vmdkit::job 1.9

namespace eval ::vmdkit::vmd {
    # the selections borrowed: scopes, the innermost last, each {coroutine
    # token selections}; loose, those borrowed outside any scope of their
    # coroutine; a selection {name host} (since 0.7.1: a background run
    # paused in its coroutine, VMDFlow's, and the code the event loop runs
    # meanwhile each have their own)
    variable scopes {}
    variable loose {}
    variable tokens 0
    # coroutines whose state is kept here (hosts, scopes, coordinates kept,
    # a node host's runs): a trace lets it go when one is deleted, also
    # while paused; co_hooks, what else to tell then (the node host)
    variable watched {}
    variable co_hooks {}
    # changes made on purpose: {stamp by molid what undo kind kept host} …,
    # oldest first (host: the plugin whose register it is in, "" for scripts)
    variable changes {}
    variable stamp 0
    # coordinates kept for changes that move atoms (keep_coords): key ->
    # {molid numframes atoms bytes stamp data}, data {frame bytes …}
    variable kept [dict create]
    variable kept_n 0
    variable coords_budget [expr {256 * 1024 * 1024}]
    # the renderers that write a picture themselves; a GPU ray tracer's
    # image size from VMD's environment, read by its render_to_file
    # (OptiXRenderer.C, OSPRayRenderer.C, OSPRay2Renderer.C): no resize
    variable renderers {TachyonInternal snapshot TachyonLOptiXInternal TachyonLOSPRayInternal Tachyon}
    # VMD's external Tachyon programs checked: path -> {stamp ok said}
    variable tachyons {}
    variable size_env {TachyonLOptiXInternal VMDOPTIXIMAGESIZE TachyonLOSPRayInternal VMDOSPRAYIMAGESIZE}
    # molecules a host loaded: host -> key -> {molid stamp look}
    variable owned {}
    variable detached 0
    # the host of the node running (vmdkit node run -host), innermost last,
    # each {host coroutine token}: the register's host when a call names
    # none, in that coroutine only
    variable hosts {}
    # the folder of this file: VMD's commands are listed beside it
    variable here [file dirname [file normalize [info script]]]
    namespace export {[a-z]*}
    namespace ensemble create
}

#---------------------------------------------------------------------------
# VMD itself
#---------------------------------------------------------------------------

# Is VMD here (its molinfo and atomselect)? (The kit's stubs count.)
proc ::vmdkit::vmd::available {} {
    expr {[info commands ::molinfo] ne "" && [info commands ::atomselect] ne ""}
}
proc ::vmdkit::vmd::_need {call} {
    if {![available]} { ::vmdkit::fail {VMD STATE} $call "this needs VMD (molinfo, atomselect): run it inside VMD" }
}

# VMD's own commands: those VMD 2.1a1 defines that plain Tcl does not (its
# C commands and the procedures of its scripts), as vmd_commands.txt lists
# them (made by tests/tools/make_vmd_commands.tcl in VMD). A procedure
# named like one shadows it in its namespace (T-NS2): the rules suite and
# the node host refuse such names, in plain Tcl as in VMD.
proc ::vmdkit::vmd::commands {} {
    variable here
    variable known
    if {![info exists known]} {
        set f [file join $here vmd_commands.txt]
        if {[catch {::vmdkit::files::read_text $f} src]} {
            ::vmdkit::fail {VMD IO} "vmdkit vmd commands" "the list of VMD's commands cannot be read: $src"
        }
        set l {}
        foreach line [split $src \n] {
            set line [string trim $line]
            if {$line eq "" || [string index $line 0] eq "#"} continue
            lappend l $line
        }
        set known [lsort -unique $l]
    }
    return $known
}

# Does VMD draw in a window (OpenGL)? Its text display has one stereo mode
# (Off), in every version, also when a script loaded Tk (T-VMD10).
proc ::vmdkit::vmd::window {} {
    if {[catch {::display get stereomodes} modes]} { return 0 }
    expr {[llength $modes] > 1}
}

# May VMD process its events now (display update ui; display resize does
# it too)? VMD then reads a line of its input, and at the end of it, when
# that is not a terminal (vmd -e script < /dev/null), it sets its exit
# flag: it never prepares a scene again and quits before the script's next
# top-level command (T-VMD2). A terminal is safe; /dev/null or a file is
# not; a pipe is safe in a window only (VMD2.app keeps one open when it has
# no terminal): in text mode a pipe is a script's, perhaps at its end, and
# a line waiting in it would run in the middle of the work. (VMD on Windows
# reads the keyboard, not its input.)
proc ::vmdkit::vmd::events_safe {} {
    if {$::tcl_platform(platform) eq "windows"} { return 1 }
    if {[catch {chan configure stdin} opts]} { return 0 }
    if {[dict exists $opts -mode]} { return 1 }
    if {![window]} { return 0 }
    if {[catch {file stat /dev/fd/0 s}]} { return 0 }
    if {$s(type) eq "file"} { return 0 }
    if {![catch {file stat /dev/null n}] && $n(dev) == $s(dev) && $n(ino) == $s(ino)} { return 0 }
    return 1
}

# Resize VMD's display; 1 when it has that size. Only when events_safe
# (display resize processes VMD's events itself): else 0, nothing done.
# VMD 1.9 may report the old size a moment longer: it waits (2 s at most)
# while it does.
proc ::vmdkit::vmd::resize {w h} {
    set call "vmdkit vmd resize"
    _need $call
    foreach v [list $w $h] {
        if {[catch {::vmdkit::num::whole $v -min 1 -max 100000} d]} { ::vmdkit::fail {VMD USAGE} $call "a size is a whole number of pixels, 1 or more, not \"$v\"" }
    }
    set w [::vmdkit::num::whole $w]; set h [::vmdkit::num::whole $h]
    set old [::display get size]
    if {$old eq [list $w $h]} { return 1 }
    if {![events_safe]} { return 0 }
    catch {::display update}
    ::display resize $w $h
    set t0 [clock milliseconds]
    while {[::display get size] eq $old && [clock milliseconds] - $t0 < 2000} {
        # (never update: with a window it may not return, T-TK4)
        if {![catch {package present Tk}]} { update idletasks }
        catch {::display update ui}
        after 10
    }
    expr {[::display get size] eq [list $w $h]}
}

# What VMD shows, as a value that changes when the picture would: the
# display's size and look, the molecules drawn, their frames (unless
# -frames 0: a picture of a given frame), representations and views, the
# materials drawn with. A picture is stale when it changes.
proc ::vmdkit::vmd::scene {args} {
    set call "vmdkit vmd scene"
    _need $call
    set o [::vmdkit::opts VMD $call {-frames 1} $args]
    if {![string is boolean -strict [dict get $o -frames]]} { ::vmdkit::fail {VMD USAGE} $call "-frames is 1 or 0" }
    set frames [string is true [dict get $o -frames]]
    set out [list [::display get size] [::display get projection] [::display get depthcue]]
    foreach k {shadows ambientocclusion aoambient aodirect dof dof_fnumber dof_focaldist} {
        if {![catch {::display get $k} v]} { lappend out $v }
    }
    catch {lappend out [::color Display Background]}
    catch {lappend out [::axes location]}
    for {set l 0} {$l < 4} {incr l} { catch {lappend out [::light $l status]} }
    set materials {}
    foreach m [::molinfo list] {
        set reps {}
        for {set i 0} {$i < [::molinfo $m get numreps]} {incr i} {
            lappend reps [::molinfo $m get [list [list rep $i] [list selection $i] [list color $i] [list material $i]]] [::mol showrep $m $i]
            dict set materials [lindex [::molinfo $m get [list [list material $i]]] 0] 1
        }
        if {$frames} { set keys {drawn frame} } else { set keys {drawn numframes} }
        lappend out $m [::molinfo $m get $keys] $reps [::molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}]
    }
    foreach mat [dict keys $materials] { catch {lappend out [::material settings $mat]} }
    return $out
}

#---------------------------------------------------------------------------
# Molecules
#---------------------------------------------------------------------------

# Is m a loaded molecule (its number, decimal)?
proc ::vmdkit::vmd::exists {m} {
    if {![available] || [catch {::vmdkit::num::whole $m} n]} { return 0 }
    expr {$n in [::molinfo list]}
}

# A molecule from top, its number (decimal: 010 is molecule 10) or its
# name; an error says why not.
proc ::vmdkit::vmd::molid {spec} {
    set call "vmdkit vmd molid"
    _need $call
    set spec [string trim $spec]
    set ms [::molinfo list]
    if {![llength $ms]} { ::vmdkit::fail {VMD STATE} $call "no molecule is loaded in VMD" }
    if {$spec eq "" || $spec eq "top"} {
        set m [::molinfo top]
        if {$m < 0} { ::vmdkit::fail {VMD STATE} $call "VMD has no top molecule" }
        return $m
    }
    if {![catch {::vmdkit::num::whole $spec} n]} {
        if {$n ni $ms} { ::vmdkit::fail {VMD VALUE} $call "there is no molecule $spec (loaded: [join $ms {, }])" }
        return $n
    }
    foreach m $ms {
        if {[::molinfo $m get name] eq $spec} { return $m }
    }
    ::vmdkit::fail {VMD VALUE} $call "no loaded molecule is named \"$spec\""
}

# m, a molecule still loaded (its number, decimal); an error when it is not.
proc ::vmdkit::vmd::check {m} {
    set call "vmdkit vmd check"
    _need $call
    if {[catch {::vmdkit::num::whole $m} n] || $n ni [::molinfo list]} {
        ::vmdkit::fail {VMD STATE} $call "molecule $m is no longer loaded in VMD"
    }
    return $n
}
proc ::vmdkit::vmd::_check {call m} {
    if {[catch {::vmdkit::num::whole $m} n] || $n ni [::molinfo list]} {
        ::vmdkit::fail {VMD STATE} $call "molecule $m is no longer loaded in VMD"
    }
    return $n
}

# A molecule as a value: {kind mol molid M name N frames F atoms A}.
proc ::vmdkit::vmd::value {m} {
    set call "vmdkit vmd value"
    _need $call
    set m [_check $call $m]
    dict create kind mol molid $m name [::molinfo $m get name] frames [::molinfo $m get numframes] atoms [::molinfo $m get numatoms]
}

# A molecule's frames and atoms ("" when it is not loaded): what reads it
# is stale when they change.
proc ::vmdkit::vmd::shape {m} {
    if {![exists $m]} { return "" }
    ::molinfo $m get {numframes numatoms}
}

# The views of molecules: molid -> their four matrices (center, rotate,
# scale, global); and set back (molecules gone are passed over).
proc ::vmdkit::vmd::views {mols} {
    _need "vmdkit vmd views"
    set out [dict create]
    foreach m $mols {
        if {![exists $m]} continue
        dict set out $m [::molinfo $m get {center_matrix rotate_matrix scale_matrix global_matrix}]
    }
    return $out
}
proc ::vmdkit::vmd::set_views {views} {
    set call "vmdkit vmd set_views"
    _need $call
    if {[catch {dict size $views}]} { ::vmdkit::fail {VMD USAGE} $call "the views are a dict, molid -> matrices (vmdkit vmd views)" }
    dict for {m v} $views {
        if {![exists $m]} continue
        if {[llength $v] != 4} { ::vmdkit::fail {VMD VALUE} $call "molecule $m: a view is four matrices" }
        # (a list of the four values: molinfo set takes a list, T-VMD9)
        ::molinfo $m set {center_matrix rotate_matrix scale_matrix global_matrix} $v
    }
    return
}

# What a molecule looks like, to tell whether the user changed it: its
# name, frames and atoms, its representations (style, selection, colour,
# material) and where its atoms are (their centre at the first and the last
# frame, to 0.001 Å).
proc ::vmdkit::vmd::look {m} {
    set call "vmdkit vmd look"
    _need $call
    set m [_check $call $m]
    set reps {}
    for {set i 0} {$i < [::molinfo $m get numreps]} {incr i} {
        lappend reps [::molinfo $m get [list [list rep $i] [list selection $i] [list color $i] [list material $i]]]
    }
    set nf [::molinfo $m get numframes]
    set at {}
    if {$nf > 0 && [::molinfo $m get numatoms] > 0} {
        # (made and deleted at the global level: never left behind, T-VMD1)
        set s [uplevel #0 [list ::atomselect $m all]]
        try {
            foreach f [lsort -unique -integer [list 0 [expr {$nf - 1}]]] {
                $s frame $f
                lappend at [lmap x [::measure center $s] { format %.3f $x }]
            }
        } finally {
            uplevel #0 [list $s delete]
        }
    }
    list [::molinfo $m get name] $nf [::molinfo $m get numatoms] $reps $at
}

# A molecule loaded from files: structure, and -coordinates (a trajectory)
# read with -first, -last (-1: the end) and -step (with no trajectory, the
# structure file's own frames, as a PDB's models). VMD makes a new molecule
# its top one and reads mol addfile into the top molecule whatever it is
# told (T-VMD5): the top molecule is put back. A file VMD cannot read has
# made the molecule already (T-VMD6): every molecule that was not there
# before is deleted, and the error says why. VMD resets every molecule's
# view when a new one gets its first frame, to show it: -views keep puts
# them back, the new molecule placed as the top one was. Returns the
# molecule's number.
proc ::vmdkit::vmd::load_molecule {structure args} {
    set call "vmdkit vmd load_molecule"
    _need $call
    set o [::vmdkit::opts VMD $call {-coordinates "" -first 0 -last -1 -step 1 -views reset} $args]
    if {[dict get $o -views] ni {reset keep}} { ::vmdkit::fail {VMD USAGE} $call "-views is reset or keep, not \"[dict get $o -views]\"" }
    foreach {k lo} {-first 0 -last -1 -step 1} {
        set v [dict get $o $k]
        if {[catch {::vmdkit::num::whole $v -min $lo} d]} { ::vmdkit::fail {VMD USAGE} $call "$k is a whole number, $lo or more, not \"$v\"" }
        dict set o $k $d
    }
    set s [::vmdkit::files::path $structure]
    if {![file isfile $s]} { ::vmdkit::fail {VMD IO} $call "there is no file $s" }
    set c [dict get $o -coordinates]
    if {$c ne ""} {
        set c [::vmdkit::files::path $c]
        if {![file isfile $c]} { ::vmdkit::fail {VMD IO} $call "there is no file $c" }
    }
    set top [::molinfo top]
    set before [::molinfo list]
    set views {}
    if {[dict get $o -views] eq "keep"} { set views [views $before] }
    # (no trajectory: the frames are the structure file's own, a PDB's
    # models, read with -first, -last and -step)
    set frames {}
    if {$c eq ""} { set frames [list first [dict get $o -first] last [dict get $o -last] step [dict get $o -step]] }
    if {[catch {::mol new $s {*}$frames waitfor all} m] || ![string is integer -strict $m] || $m < 0} {
        _unload $before $top $views
        set why ""
        if {![string is integer -strict $m]} { set why ": [string trim $m]" }
        ::vmdkit::fail {VMD IO} $call "VMD could not read $s$why"
    }
    if {[::molinfo $m get numatoms] == 0} {
        _unload $before $top $views
        ::vmdkit::fail {VMD IO} $call "VMD read no atom from $s"
    }
    if {$c eq "" && [dict get $o -first] > 0 && [::molinfo $m get numframes] == 0} {
        _unload $before $top $views
        ::vmdkit::fail {VMD IO} $call "no frame was read from [file tail $s]: is the first frame, [dict get $o -first], past its end?"
    }
    if {$c ne ""} {
        # (the structure file's own coordinates, a PDB's or a GRO's, are no
        # frame of the trajectory: its frames are the coordinates file's)
        if {[::molinfo $m get numframes] > 0} { ::animate delete all $m }
        ::mol top $m
        if {[catch {::mol addfile $c waitfor all first [dict get $o -first] last [dict get $o -last] step [dict get $o -step] molid $m} err]} {
            _unload $before $top $views
            ::vmdkit::fail {VMD IO} $call "VMD could not read $c: [string trim $err]"
        }
        if {[::molinfo $m get numframes] == 0} {
            _unload $before $top $views
            set why ""
            if {[dict get $o -first] > 0} { set why ": is the first frame, [dict get $o -first], past its end?" }
            ::vmdkit::fail {VMD IO} $call "no frame was read from [file tail $c]$why"
        }
    }
    if {$top >= 0 && [exists $top]} { ::mol top $top }
    if {[dict size $views]} {
        set_views $views
        set like [lindex [dict keys $views] 0]
        if {[dict exists $views $top]} { set like $top }
        set_views [dict create $m [dict get $views $like]]
    }
    return $m
}
# After a load that failed: the molecules made deleted, the top molecule
# and the views put back.
proc ::vmdkit::vmd::_unload {before top views} {
    foreach x [::molinfo list] { if {$x ni $before} { catch {::mol delete $x} } }
    if {$top >= 0 && [exists $top]} { catch {::mol top $top} }
    catch {set_views $views}
}

#---------------------------------------------------------------------------
# Selections, borrowed
#---------------------------------------------------------------------------

# An atom selection of molecule m, borrowed: made at the global level (VMD
# deletes one made in a procedure when the procedure returns, and one moved
# with global cannot be deleted from another, T-VMD1), freed by release or
# at the end of its scope. -frame: now (the frame shown, as VMD's
# atomselect), last, or a frame of the molecule.
proc ::vmdkit::vmd::sel {m text args} {
    set call "vmdkit vmd sel"
    _need $call
    variable scopes; variable loose
    set o [::vmdkit::opts VMD $call {-frame now} $args]
    set m [_check $call $m]
    set nf [::molinfo $m get numframes]
    if {$nf < 1} { ::vmdkit::fail {VMD VALUE} $call "molecule $m has no coordinates (no frames)" }
    set f [dict get $o -frame]
    if {$f ni {now last}} {
        if {[catch {::vmdkit::num::whole $f} d]} { ::vmdkit::fail {VMD USAGE} $call "-frame is now, last or a frame, not \"$f\"" }
        if {$d == -1} {
            set f last
        } else {
            set f [_frame $call $m $d frame]
        }
    }
    if {[catch {uplevel #0 [list ::atomselect $m $text frame $f]} s]} {
        ::vmdkit::fail {VMD VALUE} $call "the selection \"$text\" is not one VMD understands: [string trim $s]"
    }
    set e [list $s [host]]
    set i [_scope_at]
    if {$i < 0} {
        lappend loose $e
    } else {
        lset scopes $i 2 [linsert [lindex $scopes $i 2] end $e]
    }
    return $s
}
# The innermost scope of the code running (its coroutine's), or -1.
proc ::vmdkit::vmd::_scope_at {} {
    variable scopes
    set co [info coroutine]
    for {set i [expr {[llength $scopes] - 1}]} {$i >= 0} {incr i -1} {
        if {[lindex $scopes $i 0] eq $co} { return $i }
    }
    return -1
}

# Free the selections the host borrowed (-host, else the current host's):
# those outside any scope, and those of the scopes of the code running (its
# coroutine's; a paused run's are left to it). How many. Before 0.7.1,
# every selection of every scope, whoever borrowed it.
proc ::vmdkit::vmd::release {args} {
    variable scopes; variable loose
    set call "vmdkit vmd release"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set n 0
    set left {}
    foreach e $loose {
        if {[lindex $e 1] eq $h} { incr n; catch {uplevel #0 [list [lindex $e 0] delete]} } else { lappend left $e }
    }
    set loose $left
    set co [info coroutine]
    for {set i 0} {$i < [llength $scopes]} {incr i} {
        if {[lindex $scopes $i 0] ne $co} continue
        set left {}
        foreach e [lindex $scopes $i 2] {
            if {[lindex $e 1] eq $h} { incr n; catch {uplevel #0 [list [lindex $e 0] delete]} } else { lappend left $e }
        }
        lset scopes $i 2 $left
    }
    return $n
}

# The selections the host borrowed now (-host, else the current host's),
# in every scope.
proc ::vmdkit::vmd::borrowed {args} {
    variable scopes; variable loose
    set call "vmdkit vmd borrowed"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set out {}
    foreach e [concat $loose {*}[lmap sc $scopes { lindex $sc 2 }]] {
        if {[lindex $e 1] eq $h} { lappend out [lindex $e 0] }
    }
    return $out
}

# Run a script (where scope is called); the selections it borrowed are
# freed when it ends, also on an error or a stop. Scopes nest. Returns the
# script's result.
proc ::vmdkit::vmd::scope {script} {
    variable scopes; variable tokens
    set tok [incr tokens]
    lappend scopes [list [_co] $tok {}]
    set code [catch {uplevel 1 $script} r opts]
    # (its own scope, found by its token: another coroutine's may have
    # been opened since, while this one was paused)
    set mine {}
    set i [lsearch -exact -index 1 $scopes $tok]
    if {$i >= 0} {
        set mine [lindex $scopes $i 2]
        set scopes [lreplace $scopes $i $i]
    }
    foreach e $mine { catch {uplevel #0 [list [lindex $e 0] delete]} }
    if {$code == 1} {
        dict incr opts -level
        return -options $opts $r
    }
    return -code $code $r
}

# A selection text naming these atoms (ranges: index 0 to 99 120 to 180):
# the same atoms at every frame, whatever the text that chose them.
proc ::vmdkit::vmd::index_text {indices} {
    set call "vmdkit vmd index_text"
    if {![string is list $indices]} { ::vmdkit::fail {VMD USAGE} $call "the indices are a list of whole numbers" }
    # (since 1.6.0) indices written plainly (digits only, no leading zero:
    # what VMD gives) are taken as they are, which num whole would return;
    # any other is read by num whole (+7, 007, a refusal)
    set idx {}
    if {[regexp {^[0-9 \t\n\r\f\v]*$} $indices] && [lsearch -regexp $indices {^0[0-9]}] < 0} {
        set idx [lsort -integer -unique $indices]
        if {[llength $idx] && [lindex $idx end] > 2147483647} { set idx {} }
    }
    if {![llength $idx]} {
        foreach i $indices {
            if {[catch {::vmdkit::num::whole $i -min 0} d]} { ::vmdkit::fail {VMD VALUE} $call "an index is a whole number, 0 or more, not \"$i\"" }
            lappend idx $d
        }
        set idx [lsort -integer -unique $idx]
    }
    if {![llength $idx]} { return "none" }
    set out {}
    set a [lindex $idx 0]; set b $a
    foreach i [lrange $idx 1 end] {
        if {$i == $b + 1} { set b $i; continue }
        lappend out [_span $a $b]
        set a $i; set b $i
    }
    lappend out [_span $a $b]
    return "index [join $out " "]"
}
proc ::vmdkit::vmd::_span {a b} {
    if {$a == $b} { return $a }
    return "$a to $b"
}

# The residues of a selection: residue -> {chain segname resid insertion
# resname}. A residue is its chain, segname, resid and insertion code
# (T-VMD13: a PSF's segments share chains and resids, a PDB's 184A and 184
# a resid); the insertion code is "" for none (VMD gives a space).
proc ::vmdkit::vmd::residues {s} {
    set call "vmdkit vmd residues"
    _need $call
    if {[info commands $s] eq "" || ![string match atomselect* [namespace tail $s]]} { ::vmdkit::fail {VMD USAGE} $call "\"$s\" is not an atom selection" }
    set out [dict create]
    foreach row [$s get {residue chain segname resid insertion resname}] {
        lassign $row r c g i x n
        if {![dict exists $out $r]} { dict set out $r [list $c $g $i [string trim $x] $n] }
    }
    return $out
}

# Run a script that moves a selection's atoms for a measure (a fit): their
# coordinates, at the selection's frame, are set back exactly afterwards,
# also on an error or a stop, and the selection's frame too.
proc ::vmdkit::vmd::with_coords {s script} {
    set call "vmdkit vmd with_coords"
    _need $call
    if {[info commands $s] eq ""} { ::vmdkit::fail {VMD USAGE} $call "\"$s\" is not an atom selection" }
    set f [$s frame]
    set xyz [$s get {x y z}]
    set code [catch {uplevel 1 $script} r opts]
    if {[info commands $s] ne ""} {
        $s frame $f
        $s set {x y z} $xyz
    }
    if {$code == 1} {
        dict incr opts -level
        return -options $opts $r
    }
    return -code $code $r
}

#---------------------------------------------------------------------------
# Frames
#---------------------------------------------------------------------------

# The frames first..last every step of molecule m (last -1: the last; ""
# for any of them: 0, the last, every frame). Errors name the molecule's
# frames.
proc ::vmdkit::vmd::frames {m args} {
    set call "vmdkit vmd frames"
    _need $call
    set o [::vmdkit::opts VMD $call {-first 0 -last -1 -step 1} $args]
    set m [_check $call $m]
    foreach {k d lo} {-first 0 0 -last -1 -1 -step 1 1} {
        set v [dict get $o $k]
        if {[::vmdkit::num::blank $v]} { dict set o $k $d; continue }
        if {[catch {::vmdkit::num::whole $v -min $lo} n]} { ::vmdkit::fail {VMD USAGE} $call "$k is a whole number, $lo or more, not \"$v\"" }
        dict set o $k $n
    }
    set first [dict get $o -first]; set last [dict get $o -last]; set step [dict get $o -step]
    set nf [::molinfo $m get numframes]
    if {$nf < 1} { ::vmdkit::fail {VMD VALUE} $call "molecule $m has no frames" }
    if {$last < 0} { set last [expr {$nf - 1}] }
    _frame $call $m $last "frame"
    _frame $call $m $first "frame"
    if {$first > $last} { ::vmdkit::fail {VMD VALUE} $call "the first frame ($first) comes after the last ($last)" }
    set out {}
    for {set f $first} {$f <= $last} {incr f $step} { lappend out $f }
    return $out
}
# A frame of molecule m, checked; what: how a message names it ("reference
# frame").
proc ::vmdkit::vmd::check_frame {m f args} {
    set call "vmdkit vmd check_frame"
    _need $call
    set o [::vmdkit::opts VMD $call {-what frame} $args]
    set m [_check $call $m]
    if {[catch {::vmdkit::num::whole $f} d]} { ::vmdkit::fail {VMD USAGE} $call "[dict get $o -what] is a whole number, not \"$f\"" }
    _frame $call $m $d [dict get $o -what]
}
proc ::vmdkit::vmd::_frame {call m f what} {
    set nf [::molinfo $m get numframes]
    if {$f < 0 || $f >= $nf} {
        set s "s"
        if {$nf == 1} { set s "" }
        ::vmdkit::fail {VMD VALUE} $call "$what $f: molecule $m has $nf frame$s (0 to [expr {$nf - 1}])"
    }
    return $f
}

#---------------------------------------------------------------------------
# Time per frame
#---------------------------------------------------------------------------

namespace eval ::vmdkit::vmd {
    # femtoseconds in one AKMA time unit (a DCD header's DELTA)
    variable akma 48.88821
    # the NAMD configurations looked for beside a DCD file
    variable conf_patterns {*.conf *.namd *.inp}
    # the file types that hold a trajectory (a structure's frame has no time)
    variable traj_types {dcd xtc trr netcdf nc dtr stk binpos crd crdbox mdcrd lammpstrj tng}
}

# The time between two frames of molecule m, from what wrote its
# trajectory: a NAMD configuration (-conf, else one beside each DCD file
# that writes it: timestep × dcdfreq; read as data, never evaluated) or the
# DCD file's header (DELTA × NSAVC); times the stride the frames were read
# with (mol addfile … step). A dict {ps timestep steps stride source file
# text why}: ps the picoseconds a frame, timestep in fs, steps between
# frames saved, source config or header; ps "" and why when it cannot be
# told. From DihedralView's timebase.tcl (since 0.9.0).
proc ::vmdkit::vmd::frame_time {m args} {
    set call "vmdkit vmd frame_time"
    _need $call
    variable traj_types
    set o [::vmdkit::opts VMD $call {-conf ""} $args]
    set m [_check $call $m]
    set none [dict create ps "" timestep "" steps "" stride "" source "" file "" text "" why ""]
    # the trajectory files and the strides they were read with
    # (asked together: one key alone comes back wrapped in a list of its own)
    if {[catch {::molinfo $m get {filename filetype filespec}} got]} {
        set got [concat [::molinfo $m get {filename filetype}] [list {}]]
    }
    lassign $got files types specs
    set trajs {}
    foreach f $files t $types sp $specs {
        if {$t ni $traj_types} continue
        set step 1
        if {![catch {dict get $sp step} v] && [::vmdkit::num::isnum $v] && [::vmdkit::num::dec $v] > 0} { set step [::vmdkit::num::dec $v] }
        lappend trajs [list $f $t $step]
    }
    set strides [lsort -unique -integer [lmap t $trajs { lindex $t 2 }]]
    if {[llength $strides] > 1} {
        dict set none why "the trajectory files of molecule $m were read with different strides ([join $strides {, }])"
        return $none
    }
    set stride 1
    if {[llength $strides]} { set stride [lindex $strides 0] }
    dict set none stride $stride
    if {[dict get $o -conf] ne ""} {
        set conf [::vmdkit::files::path [dict get $o -conf]]
        if {![file isfile $conf]} { ::vmdkit::fail {VMD IO} $call "there is no file $conf" }
        set c [_namd_conf $conf]
        if {[dict get $c timestep] == 0} { dict set none why "the timestep of [file tail $conf] could not be read"; return $none }
        if {[dict get $c dcdfreq] == 0} { dict set none why "[file tail $conf] sets no dcdfreq that could be read"; return $none }
        set found [list [dict get $c timestep] [dict get $c dcdfreq] config $conf]
    } else {
        if {![llength $trajs]} { dict set none why "molecule $m has no trajectory file"; return $none }
        set found {}
        foreach t $trajs {
            lassign $t f type
            if {$type ne "dcd"} { dict set none why "[file tail $f] is a $type file: only DCD files and NAMD configurations say their time"; return $none }
            set r [_conf_for $f]
            if {![llength $r] && ![catch {_dcd_header $f} h] && [dict size $h] && [dict get $h timestep] > 0} {
                set r [list [dict get $h timestep] [dict get $h nsavc] header $f]
            }
            if {![llength $r]} {
                dict set none why "no NAMD configuration beside [file tail $f] writes it, and its header records no time step"
                return $none
            }
            if {[llength $found] && [lindex $found 0] * [lindex $found 1] != [lindex $r 0] * [lindex $r 1]} {
                dict set none why "the trajectory files of molecule $m were saved at different intervals"
                return $none
            }
            if {![llength $found]} { set found $r }
        }
    }
    lassign $found ts steps source file
    set ps [format %.10g [expr {$ts * $steps * $stride / 1000.0}]]
    set text "$ps ps = [format %g $ts] fs × $steps steps"
    if {$stride > 1} { append text " × stride $stride" }
    if {$source eq "header"} { append text " (the header of [file tail $file])" } else { append text " ([file tail $file])" }
    dict create ps $ps timestep $ts steps $steps stride $stride source $source file $file text $text why ""
}

# What a NAMD configuration says of its trajectory: {timestep dcdfreq dcd}
# (fs, NAMD's default 1; steps, 0 when none or one that needs evaluating;
# the DCD file it writes, without its folder). Lines read as data:
# `set name value` followed, comments dropped, nothing evaluated.
proc ::vmdkit::vmd::_namd_conf {file} {
    if {[file size $file] > 4000000} { error "[file tail $file] is too large for a NAMD configuration" }
    set text [::vmdkit::files::read_text $file]
    array set kw {timestep 1.0 dcdfreq "" dcdfile "" outputname ""}
    set vars {}
    foreach line [split $text \n] {
        regsub {^\s*#.*$} $line "" line
        regsub {;\s*#.*$} $line "" line
        if {![regexp {^\s*(\S+)\s+(.*?)\s*;?\s*$} $line -> word value]} continue
        if {$word eq "set"} {
            if {[regexp {^(\S+)\s+(.*)$} $value -> name v]} { dict set vars $name [_conf_value $v $vars] }
            continue
        }
        set word [string tolower $word]
        if {[info exists kw($word)]} { set kw($word) [_conf_value $value $vars] }
    }
    set dcd ""
    if {$kw(dcdfile) ne ""} {
        set dcd [file tail $kw(dcdfile)]
    } elseif {$kw(outputname) ne ""} {
        set dcd "[file tail $kw(outputname)].dcd"
    }
    set ts 0
    if {[::vmdkit::num::isnum $kw(timestep)]} {
        set v [::vmdkit::num::dec $kw(timestep)]
        if {$v > 0 && $v <= 1e6} { set ts $v }
    }
    set freq 0
    if {![catch {::vmdkit::num::whole $kw(dcdfreq) -min 1} v]} { set freq $v }
    dict create timestep $ts dcdfreq $freq dcd $dcd
}
# A configuration's value: without its quotes or braces, with the variables
# set so far (the longest names first: $out, $outputname).
proc ::vmdkit::vmd::_conf_value {v vars} {
    set v [string trim $v]
    if {[regexp {^"(.*)"$} $v -> q] || [regexp {^\{(.*)\}$} $v -> q]} { set v $q }
    set map {}
    foreach name [lsort -command {apply {{a b} { expr {[string length $b] - [string length $a]} }}} [dict keys $vars]] {
        lappend map "\${$name}" [dict get $vars $name] "\$$name" [dict get $vars $name]
    }
    string map $map $v
}
# The header of a DCD file: {nset istart nsavc timestep} (timestep in fs, 0
# when the header records none: programs that rewrite trajectories, VMD and
# catdcd, leave NSAVC 1 and a DELTA of 1, which says nothing); {} for a file
# that is not a DCD file. Either byte order; CHARMM and NAMD write DELTA as
# a 4-byte real, X-PLOR as an 8-byte one.
proc ::vmdkit::vmd::_dcd_header {file} {
    variable akma
    set fh [open $file rb]
    try { set b [::read $fh 92] } finally { ::close $fh }
    if {[string length $b] < 92} { return {} }
    binary scan $b i n
    if {$n == 84} {
        lassign {i r q} i r q
    } else {
        binary scan $b I n
        if {$n != 84} { return {} }
        lassign {I R Q} i r q
    }
    binary scan $b "@4a4${i}3" magic c
    if {$magic ne "CORD"} { return {} }
    lassign $c nset istart nsavc
    binary scan $b "@84$i" charmm
    if {$charmm != 0} { binary scan $b "@44$r" delta } else { binary scan $b "@44$q" delta }
    set ts 0
    if {$delta == $delta && $delta > 0 && $nsavc >= 1 && !($nsavc == 1 && abs($delta - 1.0) < 1e-6)} {
        set ts [format %.6g [expr {$delta * $akma}]]
        if {$ts < 0.01 || $ts > 100} { set ts 0 }
    }
    dict create nset $nset istart $istart nsavc $nsavc timestep $ts
}
# The NAMD configuration beside a DCD file that writes it: {timestep steps
# config file}, or {} when none does (or several disagree).
proc ::vmdkit::vmd::_conf_for {dcd} {
    variable conf_patterns
    set found {}
    set files [glob -nocomplain -directory [file dirname $dcd] -types f -- {*}$conf_patterns]
    foreach f [lrange [lsort $files] 0 199] {
        if {[catch {_namd_conf $f} c]} continue
        if {[dict get $c dcd] ne [file tail $dcd] || [dict get $c dcdfreq] == 0 || [dict get $c timestep] == 0} continue
        if {[llength $found] && [lindex $found 0] * [lindex $found 1] != [dict get $c timestep] * [dict get $c dcdfreq]} { return {} }
        if {![llength $found]} { set found [list [dict get $c timestep] [dict get $c dcdfreq] config $f] }
    }
    return $found
}

#---------------------------------------------------------------------------
# Changes made on purpose, and put back
#---------------------------------------------------------------------------

# The register of changes and molecules owned is every plugin's (one copy of
# the kit in VMD): each entry is a host's, a word naming the plugin, "" for
# scripts (since 0.7.0). A call's host is its -host, else the host of the
# node running (vmdkit node run -host) in the code running (its coroutine:
# while a run is paused in its coroutine, the code the event loop runs is
# not the node's, since 0.7.1), else the host of the job running it
# (vmdkit job start -host, since 0.9.0), else "".
proc ::vmdkit::vmd::host {} {
    variable hosts
    set co [info coroutine]
    for {set i [expr {[llength $hosts] - 1}]} {$i >= 0} {incr i -1} {
        if {[lindex $hosts $i 1] eq $co} { return [lindex $hosts $i 0] }
    }
    ::vmdkit::job::host
}
proc ::vmdkit::vmd::_host {call o} {
    set h [dict get $o -host]
    if {$h eq "\0"} { return [host] }
    _host_name $call $h
}
# A host's name checked: "" (scripts), or a letter then letters, digits,
# _ . - (since 0.7.1: before, any one word, as {} or a{).
proc ::vmdkit::vmd::_host_name {call h} {
    if {$h ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $h]} {
        ::vmdkit::fail {VMD USAGE} $call "-host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$h\""
    }
    return $h
}
# Run a script as host h: the kit's calls in it that name no host are h's
# (its selections, changes, molecules and overlays its own), as in h's
# node runs and jobs. For a plugin's code run from a button or the console
# (since 0.9.0: the private _as before). Returns what the script returns;
# an error comes out as it was, and the host is the one before after it.
proc ::vmdkit::vmd::as {h script} {
    if {$h ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $h]} {
        ::vmdkit::fail {VMD USAGE} "vmdkit vmd as" "a host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$h\""
    }
    tailcall ::vmdkit::vmd::_as $h $script
}
# script run with h the host of calls that name none (the node host runs a
# node's code so)
proc ::vmdkit::vmd::_as {h script} {
    variable hosts; variable tokens
    set tok [incr tokens]
    lappend hosts [list $h [_co] $tok]
    set code [catch {uplevel 1 $script} r opts]
    set i [lsearch -exact -index 2 $hosts $tok]
    if {$i >= 0} { set hosts [lreplace $hosts $i $i] }
    # (as scope: an error with its trace, any other code as it came)
    if {$code == 1} {
        dict incr opts -level
        return -options $opts $r
    }
    return -code $code $r
}
# The coroutine of the code running, watched: when it is deleted (it ended,
# or was deleted while paused), what it left here goes.
proc ::vmdkit::vmd::_co {} {
    variable watched
    set co [info coroutine]
    if {$co ne "" && ![dict exists $watched $co]} {
        dict set watched $co 1
        trace add command $co delete [list ::vmdkit::vmd::_co_gone $co]
    }
    return $co
}
proc ::vmdkit::vmd::_co_gone {co args} {
    variable watched; variable hosts; variable scopes; variable kept; variable co_hooks
    dict unset watched $co
    set hosts [lmap e $hosts { if {[lindex $e 1] eq $co} continue; set e }]
    set left {}
    foreach sc $scopes {
        if {[lindex $sc 0] ne $co} { lappend left $sc; continue }
        foreach e [lindex $sc 2] { catch {uplevel #0 [list [lindex $e 0] delete]} }
    }
    set scopes $left
    dict for {k e} $kept {
        if {[dict get $e co] eq $co && [dict get $e stamp] eq ""} { dict unset kept $k }
    }
    foreach h $co_hooks { catch {{*}$h $co} }
}
# A host's molecules owned (key -> entry), and them stored back.
proc ::vmdkit::vmd::_mine {h} {
    variable owned
    if {[dict exists $owned $h]} { return [dict get $owned $h] }
    dict create
}
proc ::vmdkit::vmd::_keep {h d} {
    variable owned
    if {[dict size $d]} { dict set owned $h $d } else { dict unset owned $h }
}

# A change made to molecule m: what, in words, and the script that undoes
# it (run at the global level). -by: who made it (a node, a plugin);
# -kind coords when it moves atoms (what reads the molecule's coordinates
# depends on it), else other; -kept: the key of the coordinates kept for
# its undo (keep_coords), let go when the change goes (put back, pruned,
# its molecule retired or removed); -host: whose register it is in.
# Returns its stamp.
proc ::vmdkit::vmd::change {m what undo args} {
    set call "vmdkit vmd change"
    _need $call
    variable changes; variable stamp; variable kept
    set o [::vmdkit::opts VMD $call {-by "" -kind other -kept "" -host "\0"} $args]
    set h [_host $call $o]
    if {[dict get $o -kind] ni {coords other}} { ::vmdkit::fail {VMD USAGE} $call "-kind is coords or other, not \"[dict get $o -kind]\"" }
    if {![info complete $undo] || [string trim $undo] eq ""} { ::vmdkit::fail {VMD USAGE} $call "the undo script is not complete Tcl" }
    set m [_check $call $m]
    set k [dict get $o -kept]
    if {$k ne ""} {
        if {![dict exists $kept $k]} { ::vmdkit::fail {VMD USAGE} $call "nothing is kept under \"$k\" (keep_coords and keep_field give the key)" }
        # (coordinates for a change that moves atoms, a field for any other:
        # since 0.9.0)
        if {[dict exists $kept $k field]} {
            if {[dict get $o -kind] ne "other"} { ::vmdkit::fail {VMD USAGE} $call "$k keeps a field: its change moves no atoms (-kind other)" }
        } elseif {[dict get $o -kind] ne "coords"} {
            ::vmdkit::fail {VMD USAGE} $call "-kept is for a change that moves atoms (-kind coords)"
        }
        if {[dict get $kept $k molid] != $m} { ::vmdkit::fail {VMD USAGE} $call "$k keeps what molecule [dict get $kept $k molid] had, not molecule $m" }
        if {[dict get $kept $k stamp] ne ""} { ::vmdkit::fail {VMD USAGE} $call "$k is given to change [dict get $kept $k stamp] already" }
    }
    incr stamp
    lappend changes [list $stamp [dict get $o -by] $m $what $undo [dict get $o -kind] $k $h]
    if {$k ne ""} { dict set kept $k stamp $stamp }
    return $stamp
}

# A representation added to molecule m as a host's change (since 0.9.1):
# mol addrep, then its style, colouring, selection and material set on the
# new representation only (mol modstyle, modcolor, modselect, modmaterial).
# Never through mol representation, color, selection or material: those
# change what every later mol addrep takes, and VMD cannot say what they
# were (the sandbox's next_rep). -what: the change in words; -by, -host as
# change has them. Its undo deletes the representation by its name.
# Returns {name stamp}.
proc ::vmdkit::vmd::addrep {m args} {
    set call "vmdkit vmd addrep"
    _need $call
    set o [::vmdkit::opts VMD $call {-style "" -color "" -selection "" -material "" -what "a representation" -by "" -host "\0"} $args]
    set m [_check $call $m]
    foreach k {-style -color} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {VMD USAGE} $call "$k is a list (as mol modstyle and mol modcolor take it), not \"[dict get $o $k]\"" }
    }
    # (the host first, so that a wrong -host adds nothing)
    set h [_host $call $o]
    ::mol addrep $m
    set r [expr {[::molinfo $m get numreps] - 1}]
    set name [::mol repname $m $r]
    # (VMD takes a style, colouring, selection or material it does not know
    # without an error, and keeps the one before: read back, each compared
    # with what was asked by its first word)
    if {[catch {
        if {[dict get $o -style] ne ""} { ::mol modstyle $r $m {*}[dict get $o -style] }
        if {[dict get $o -color] ne ""} { ::mol modcolor $r $m {*}[dict get $o -color] }
        if {[dict get $o -selection] ne ""} { ::mol modselect $r $m [dict get $o -selection] }
        if {[dict get $o -material] ne ""} { ::mol modmaterial $r $m [dict get $o -material] }
        lassign [::molinfo $m get [list [list rep $r] [list color $r] [list selection $r] [list material $r]]] gs gc gsel gm
        foreach {k got} [list -style $gs -color $gc -material $gm] {
            set want [dict get $o $k]
            if {$want ne "" && ![string equal -nocase [lindex $want 0] [lindex $got 0]]} { error "it did not take $k \"$want\" (it kept \"$got\")" }
        }
        if {[dict get $o -selection] ne "" && [string trim $gsel] ne [string trim [dict get $o -selection]]} {
            error "it did not take -selection \"[dict get $o -selection]\" (it kept \"$gsel\")"
        }
    } err]} {
        catch {::mol delrep $r $m}
        ::vmdkit::fail {VMD VALUE} $call "VMD refused the representation: $err"
    }
    set stamp [change $m [dict get $o -what] [list ::vmdkit::vmd::_delrep $m $name] -by [dict get $o -by] -host $h]
    list $name $stamp
}
# A representation deleted by its name (an addrep's undo): nothing when it
# or its molecule is gone.
proc ::vmdkit::vmd::_delrep {m name} {
    if {![exists $m]} return
    set r [::mol repindex $m $name]
    if {$r >= 0} { ::mol delrep $r $m }
}

# The changes in place of a host, oldest first: {stamp by molid what kind}
# each (-by: one maker's only).
proc ::vmdkit::vmd::changes {args} {
    variable changes
    set call "vmdkit vmd changes"
    set o [::vmdkit::opts VMD $call {-by "\0" -host "\0"} $args]
    set h [_host $call $o]
    set out {}
    foreach c $changes {
        lassign $c st by m what undo kind k ch
        if {$ch ne $h} continue
        if {[dict get $o -by] ne "\0" && $by ne [dict get $o -by]} continue
        lappend out [list $st $by $m $what $kind]
    }
    return $out
}

# The stamp of a maker's latest change still in place (of the host's), or "".
proc ::vmdkit::vmd::stamp_of {by args} {
    variable changes
    set call "vmdkit vmd stamp_of"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set s ""
    foreach c $changes { if {[lindex $c 1] eq $by && [lindex $c 7] eq $h} { set s [lindex $c 0] } }
    return $s
}

# The stamps of the coordinate changes in place on molecules mols made by
# the makers of `by`, or by makers detached (#…), of the host's; with
# -others 1, every other host's too (atoms another plugin moved: since
# 0.7.1).
proc ::vmdkit::vmd::coord_stamps {mols by args} {
    variable changes
    set call "vmdkit vmd coord_stamps"
    set o [::vmdkit::opts VMD $call {-host "\0" -others 0} $args]
    set h [_host $call $o]
    set others [string is true -strict [dict get $o -others]]
    set out {}
    foreach c $changes {
        lassign $c st n m what undo kind k ch
        if {$kind ne "coords" || $m ni $mols} continue
        if {$ch eq $h} {
            if {$n in $by || [string match #* $n]} { lappend out $st }
        } elseif {$others} {
            lappend out $st
        }
    }
    return $out
}

# Undo a host's changes, newest first: all of them; or, with -by (a maker
# about to run again), its changes and those of the makers -also on its
# molecules (-mols, and those it changed). Every change made after the
# oldest of them on those molecules is undone too (an undo script expects
# the molecule as it was); another host's change, only when it came after
# the first of them on its own molecule (since 0.7.1; in 0.7.0, after the
# first on any). Changes on other molecules stay. A dict {by others messages
# done}: the host's makers whose changes were undone, the other hosts'
# ({host maker} each), what could not be undone, how many were.
proc ::vmdkit::vmd::putback {args} {
    variable changes
    set call "vmdkit vmd putback"
    set o [::vmdkit::opts VMD $call {-by "\0" -mols {} -also {} -host "\0"} $args]
    set h [_host $call $o]
    set node [dict get $o -by]; set ms [dict get $o -mols]; set also [dict get $o -also]
    # (the host's graphics: its makers', or every one; since 0.9.0)
    set erased 0
    if {[info commands ::graphics] ne ""} {
        if {$node eq "\0"} {
            set erased [erase -host $h]
        } else {
            foreach n [concat [list $node] $also] { incr erased [erase $n -host $h] }
        }
    }
    set none [dict create by {} others {} messages {} done 0 erased $erased]
    # the molecules, and the oldest change from which on they are undone
    if {$node ne "\0"} {
        foreach c $changes { if {[lindex $c 7] eq $h && [lindex $c 1] eq $node} { lappend ms [lindex $c 2] } }
        set mine [list apply {{node also c} { expr {[lindex $c 1] eq $node || [lindex $c 1] in $also} }} $node $also]
    } else {
        set ms {}
        foreach c $changes { if {[lindex $c 7] eq $h} { lappend ms [lindex $c 2] } }
        set mine [list apply {{node also c} { return 1 }} $node $also]
    }
    set upto -1
    set i 0
    foreach c $changes {
        if {[lindex $c 7] eq $h && [lindex $c 2] in $ms && [{*}$mine $c]} { set upto $i; break }
        incr i
    }
    if {$upto < 0} { return $none }
    # (each molecule's first change of those put back: another host's change
    # on it is undone only when it came after, since 0.7.1)
    set first [dict create]
    set i 0
    foreach c $changes {
        set m [lindex $c 2]
        if {[lindex $c 7] eq $h && $m in $ms && [{*}$mine $c] && ![dict exists $first $m]} { dict set first $m $i }
        incr i
    }
    set nodes {}; set others {}; set msgs {}; set done 0
    set kept {}
    while {[llength $changes] > $upto} {
        set i [expr {[llength $changes] - 1}]
        set c [lindex $changes end]
        set changes [lrange $changes 0 end-1]
        lassign $c st n m what undo kind k ch
        if {$m ni $ms} { set kept [linsert $kept 0 $c]; continue }
        if {$ch ne $h && (![dict exists $first $m] || $i < [dict get $first $m])} { set kept [linsert $kept 0 $c]; continue }
        if {$ch eq $h} {
            if {$n ni $nodes} { lappend nodes $n }
        } elseif {[list $ch $n] ni $others} {
            lappend others [list $ch $n]
        }
        if {[catch {uplevel #0 $undo} err]} { lappend msgs "$what: not undone ($err)" } else { incr done }
    }
    lappend changes {*}$kept
    _kept_gc
    dict create by $nodes others $others messages $msgs done $done erased $erased
}

# Forget the changes of molecules no longer loaded (nothing to put back),
# and the molecules owned that are gone: every host's.
proc ::vmdkit::vmd::prune {} {
    variable changes; variable owned
    if {![available]} return
    # (a change on no molecule, VMD's colour scale, stays)
    set changes [lmap c $changes { if {[lindex $c 2] ne "" && ![exists [lindex $c 2]]} continue; set c }]
    variable drawings
    foreach k [dict keys $drawings] { if {![exists [lindex $k 2]]} { dict unset drawings $k } }
    foreach h [dict keys $owned] {
        set own [_mine $h]
        dict for {k e} $own { if {![exists [lindex $e 0]]} { dict unset own $k } }
        _keep $h $own
    }
    _kept_gc
    return
}

# The host's work was replaced (a new document): its changes and molecules
# stay (put back and remove_owned still work on them) but belong to no
# maker of the new one, whose names may be the same: each maker becomes
# #k:name, k counting the replacements. Other hosts' stay as they are.
proc ::vmdkit::vmd::detach {args} {
    variable changes; variable detached
    set call "vmdkit vmd detach"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    incr detached
    set changes [lmap c $changes {
        if {[lindex $c 7] eq $h && ![string match #* [lindex $c 1]]} { lset c 1 "#$detached:[lindex $c 1]" }
        set c
    }]
    set o [dict create]
    dict for {k e} [_mine $h] {
        if {[string match #* $k]} { dict set o $k $e } else { dict set o "#$detached:$k" $e }
    }
    _keep $h $o
    variable drawings
    set d [dict create]
    dict for {k e} $drawings {
        lassign $k kh kk km
        if {$kh eq $h && ![string match #* $kk]} { set k [list $kh "#$detached:$kk" $km] }
        dict set d $k $e
    }
    set drawings $d
    return $detached
}

# The undo of an alignment: with -kept, the coordinates kept before it
# (keep_coords) set back exactly; else (or when none are kept under that
# key) frames moved back by matrices (mats: frame matrix …, in the order
# they are applied), exact to about 1e-4 Å only (T-VMD19); -frames: how
# many the molecule had when it was aligned (frames deleted or added since:
# the matrices would move the wrong frames, an error).
proc ::vmdkit::vmd::undo_moves {m mats args} {
    set call "vmdkit vmd undo_moves"
    _need $call
    set o [::vmdkit::opts VMD $call {-frames "" -kept ""} $args]
    if {[dict get $o -kept] ne "" && [set_coords [dict get $o -kept]]} return
    set m [_check $call $m]
    set nf [dict get $o -frames]
    if {$nf ne "" && [::molinfo $m get numframes] != $nf} {
        ::vmdkit::fail {VMD STATE} $call "molecule $m had $nf frames when it was aligned and has [::molinfo $m get numframes] now: its atoms stay where they are"
    }
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        foreach {f M} $mats {
            if {$f >= [::molinfo $m get numframes]} continue
            $all frame $f
            $all move $M
        }
    } finally {
        uplevel #0 [list $all delete]
    }
    return
}

#---------------------------------------------------------------------------
# Coordinates kept for a change that moves atoms
#---------------------------------------------------------------------------

# Keep the coordinates of molecule m's atoms at frames (every frame when
# none are given), exactly as VMD has them (single precision: 12 bytes an
# atom a frame), so that the undo of a change that moves them sets them
# back bit for bit (set_coords, undo_moves -kept). Give the key to the
# change (change -kept): it is let go when the change goes. Returns the
# key, or "" when they would take what is kept past the budget
# (coords_budget): undo by other means then (undo_moves by matrices), and
# say so.
proc ::vmdkit::vmd::keep_coords {m {frames ""}} {
    set call "vmdkit vmd keep_coords"
    _need $call
    variable kept; variable kept_n; variable coords_budget
    set m [_check $call $m]
    set nf [::molinfo $m get numframes]
    if {$frames eq ""} {
        set frames {}
        for {set f 0} {$f < $nf} {incr f} { lappend frames $f }
    }
    set fs {}
    foreach f $frames {
        if {[catch {::vmdkit::num::whole $f -min 0} w] || $w >= $nf} {
            ::vmdkit::fail {VMD USAGE} $call "molecule $m has frames 0 to [expr {$nf - 1}], not \"$f\""
        }
        lappend fs $w
    }
    set fs [lsort -integer -unique $fs]
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        set na [$all num]
        set bytes [expr {12 * $na * [llength $fs]}]
        set used 0
        dict for {k e} $kept { incr used [dict get $e bytes] }
        if {$used + $bytes > $coords_budget} { return "" }
        set data {}
        foreach f $fs {
            $all frame $f
            lappend data $f [binary format f*f*f* [$all get x] [$all get y] [$all get z]]
        }
    } finally {
        uplevel #0 [list $all delete]
    }
    set key kc[incr kept_n]
    dict set kept $key [dict create molid $m numframes $nf atoms $na bytes $bytes stamp "" data $data co [_co]]
    return $key
}

# The coroutine whose code kept the coordinates under key ("" outside any),
# or "" when none are kept under it.
proc ::vmdkit::vmd::_kept_co {key} {
    variable kept
    if {![dict exists $kept $key]} { return "" }
    dict get $kept $key co
}

# The coordinates kept under key set back, exactly, and let go: 1; 0 when
# none are kept under it (let go already, or the budget was reached: "").
# An error, the atoms where they are, when the molecule is gone or has
# other frames or atoms now (the key is let go).
proc ::vmdkit::vmd::set_coords {key} {
    set call "vmdkit vmd set_coords"
    _need $call
    variable kept
    if {$key eq "" || ![dict exists $kept $key]} { return 0 }
    set e [dict get $kept $key]
    if {[dict exists $e field]} { ::vmdkit::fail {VMD USAGE} $call "$key keeps a field, not coordinates (set_field)" }
    dict unset kept $key
    set m [dict get $e molid]
    if {![exists $m]} { ::vmdkit::fail {VMD STATE} $call "molecule $m is not loaded: its coordinates cannot be set back" }
    set nf [::molinfo $m get numframes]
    if {$nf != [dict get $e numframes]} {
        ::vmdkit::fail {VMD STATE} $call "molecule $m had [dict get $e numframes] frames when its coordinates were kept and has $nf now: its atoms stay where they are"
    }
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        set n [$all num]
        if {$n != [dict get $e atoms]} {
            ::vmdkit::fail {VMD STATE} $call "molecule $m had [dict get $e atoms] atoms when its coordinates were kept and has $n now: its atoms stay where they are"
        }
        foreach {f b} [dict get $e data] {
            binary scan $b f${n}f${n}f${n} xs ys zs
            $all frame $f
            $all set x $xs
            $all set y $ys
            $all set z $zs
        }
    } finally {
        uplevel #0 [list $all delete]
    }
    return 1
}

# Let the coordinates kept under key go: 1, or 0 when none were.
proc ::vmdkit::vmd::free_coords {key} {
    variable kept
    if {$key eq "" || ![dict exists $kept $key]} { return 0 }
    if {[dict exists $kept $key field]} { ::vmdkit::fail {VMD USAGE} "vmdkit vmd free_coords" "$key keeps a field, not coordinates (free_field)" }
    dict unset kept $key
    return 1
}

# The coordinates kept: {key molid frames bytes stamp} each (stamp: the
# change they were given to, "" for none yet).
proc ::vmdkit::vmd::kept_coords {} {
    variable kept
    set out {}
    dict for {k e} $kept {
        if {[dict exists $e field]} continue
        lappend out [list $k [dict get $e molid] [expr {[llength [dict get $e data]] / 2}] [dict get $e bytes] [dict get $e stamp]]
    }
    return $out
}

# The budget of the coordinates kept, in bytes (256 MB at first); with a
# value, set (what is kept already stays).
proc ::vmdkit::vmd::coords_budget {args} {
    variable coords_budget
    set call "vmdkit vmd coords_budget"
    if {[llength $args] > 1} { ::vmdkit::fail {VMD USAGE} $call "give one number of bytes, or none" }
    if {[llength $args]} {
        if {[catch {::vmdkit::num::whole [lindex $args 0] -min 0} b]} { ::vmdkit::fail {VMD USAGE} $call "a budget is a whole number of bytes, 0 or more, not \"[lindex $args 0]\"" }
        set coords_budget $b
    }
    return $coords_budget
}

# The coordinates kept for changes no longer in place let go, and those
# given to none whose molecule is gone.
proc ::vmdkit::vmd::_kept_gc {} {
    variable kept; variable changes
    if {![dict size $kept]} return
    set live [lmap c $changes { lindex $c 0 }]
    dict for {k e} $kept {
        set st [dict get $e stamp]
        if {$st ne ""} {
            if {$st ni $live} { dict unset kept $k }
        } elseif {[available] && ![exists [dict get $e molid]]} {
            dict unset kept $k
        }
    }
}

#---------------------------------------------------------------------------
# Atom fields kept for a change that writes them
#---------------------------------------------------------------------------

namespace eval ::vmdkit::vmd {
    # VMD keeps user, user2, user3 and user4 per frame, beta, occupancy,
    # charge, mass and radius per atom, all in single precision (measured,
    # VMD 2.1a1: a field written at one frame is 0.0 at the others; with no
    # frame a user field is not kept at all)
    variable frame_fields {user user2 user3 user4}
    variable atom_fields {beta occupancy charge mass radius}
}

# Keep atom field `field` of molecule m's atoms exactly as VMD has it, so
# that a change that writes it (a colouring by values, every frame) can be
# undone bit for bit (set_field): a per-frame field (user … user4) at
# -frames (every frame when none are given), a per-atom one (beta …) once.
# Give the key to the change (change -kept): it is let go when the change
# goes. Kept with the coordinates, within their budget (coords_budget):
# "" past it. Returns the key (since 0.9.0).
proc ::vmdkit::vmd::keep_field {m field args} {
    set call "vmdkit vmd keep_field"
    _need $call
    variable kept; variable kept_n; variable coords_budget; variable frame_fields; variable atom_fields
    set o [::vmdkit::opts VMD $call {-frames ""} $args]
    if {$field ni [concat $frame_fields $atom_fields]} {
        ::vmdkit::fail {VMD USAGE} $call "a field kept is one of [join [concat $frame_fields $atom_fields] {, }], not \"$field\""
    }
    set m [_check $call $m]
    set nf [::molinfo $m get numframes]
    set fs {""}
    if {$field in $frame_fields} {
        set fs {}
        if {[dict get $o -frames] eq ""} {
            for {set f 0} {$f < $nf} {incr f} { lappend fs $f }
        } else {
            foreach f [dict get $o -frames] {
                if {[catch {::vmdkit::num::whole $f -min 0} w] || $w >= $nf} {
                    ::vmdkit::fail {VMD USAGE} $call "molecule $m has frames 0 to [expr {$nf - 1}], not \"$f\""
                }
                lappend fs $w
            }
            set fs [lsort -integer -unique $fs]
        }
    } elseif {[dict get $o -frames] ne ""} {
        ::vmdkit::fail {VMD USAGE} $call "$field is an atom's, not a frame's: -frames is for [join $frame_fields {, }]"
    }
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        set na [$all num]
        set bytes [expr {4 * $na * [llength $fs]}]
        set used 0
        dict for {k e} $kept { incr used [dict get $e bytes] }
        if {$used + $bytes > $coords_budget} { return "" }
        set data {}
        foreach f $fs {
            if {$f ne ""} { $all frame $f }
            lappend data $f [binary format f* [$all get $field]]
        }
    } finally {
        uplevel #0 [list $all delete]
    }
    set key kf[incr kept_n]
    dict set kept $key [dict create molid $m numframes $nf atoms $na bytes $bytes stamp "" data $data co [_co] field $field]
    return $key
}

# The field kept under key set back, exactly, and let go: 1; 0 when none
# is kept under it. An error, the field as it is, when the molecule is gone
# or has other frames or atoms now (the key is let go) (since 0.9.0).
proc ::vmdkit::vmd::set_field {key} {
    set call "vmdkit vmd set_field"
    _need $call
    variable kept
    if {$key eq "" || ![dict exists $kept $key]} { return 0 }
    set e [dict get $kept $key]
    if {![dict exists $e field]} { ::vmdkit::fail {VMD USAGE} $call "$key keeps coordinates, not a field (set_coords)" }
    dict unset kept $key
    set m [dict get $e molid]
    set field [dict get $e field]
    if {![exists $m]} { ::vmdkit::fail {VMD STATE} $call "molecule $m is not loaded: its $field cannot be set back" }
    set nf [::molinfo $m get numframes]
    if {$nf != [dict get $e numframes]} {
        ::vmdkit::fail {VMD STATE} $call "molecule $m had [dict get $e numframes] frames when its $field was kept and has $nf now: it stays as it is"
    }
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        set n [$all num]
        if {$n != [dict get $e atoms]} {
            ::vmdkit::fail {VMD STATE} $call "molecule $m had [dict get $e atoms] atoms when its $field was kept and has $n now: it stays as it is"
        }
        foreach {f b} [dict get $e data] {
            binary scan $b f$n vs
            if {$f ne ""} { $all frame $f }
            $all set $field $vs
        }
    } finally {
        uplevel #0 [list $all delete]
    }
    return 1
}

# Let the field kept under key go: 1, or 0 when none was (since 0.9.0).
proc ::vmdkit::vmd::free_field {key} {
    variable kept
    if {$key eq "" || ![dict exists $kept $key]} { return 0 }
    if {![dict exists $kept $key field]} { ::vmdkit::fail {VMD USAGE} "vmdkit vmd free_field" "$key keeps coordinates, not a field (free_coords)" }
    dict unset kept $key
    return 1
}

# The fields kept: {key molid field frames bytes stamp} each (frames: how
# many, 0 for a field of the atoms; stamp: the change they were given to,
# "" for none yet) (since 0.9.0).
proc ::vmdkit::vmd::kept_fields {} {
    variable kept
    set out {}
    dict for {k e} $kept {
        if {![dict exists $e field]} continue
        set nf [expr {[llength [dict get $e data]] / 2}]
        if {[lindex [dict get $e data] 0] eq ""} { set nf 0 }
        lappend out [list $k [dict get $e molid] [dict get $e field] $nf [dict get $e bytes] [dict get $e stamp]]
    }
    return $out
}

# Every key kept, coordinates and fields: {key stamp} each; and one let go
# (the node host frees what a node's code kept and gave to no change).
proc ::vmdkit::vmd::_kept_keys {} {
    variable kept
    set out {}
    dict for {k e} $kept { lappend out [list $k [dict get $e stamp]] }
    return $out
}
proc ::vmdkit::vmd::_kept_free {key} {
    variable kept
    if {[dict exists $kept $key]} { dict unset kept $key; return 1 }
    return 0
}

# A PDB file of a selection at its frame, written by VMD (writepdb), placed
# whole (a file half written is never left) and noted as the kit's; never
# over a file the kit did not write, unless -replace 1. -field and -values:
# the atoms' beta or occupancy (a PDB's columns) hold these values in the
# file only: the molecule's are set back exactly when it is written. -beta
# and -occupancy (since 1.3.0): values for that column, both in one file if
# both are given (with -field, the other column only). -by: who wrote it.
# Returns the file (since 0.9.0).
proc ::vmdkit::vmd::write_pdb {s file args} {
    set call "vmdkit vmd write_pdb"
    _need $call
    set o [::vmdkit::opts VMD $call {-field "" -values {} -beta {} -occupancy {} -replace 0 -by ""} $args]
    if {[catch {$s num} n] || [catch {$s molid}]} { ::vmdkit::fail {VMD USAGE} $call "\"$s\" is not an atom selection" }
    set field [dict get $o -field]
    set vals [dict get $o -values]
    # the columns given their values: {field values} each
    set cols [dict create]
    if {$field eq ""} {
        if {[llength $vals]} { ::vmdkit::fail {VMD USAGE} $call "-values needs -field (beta or occupancy)" }
    } else {
        if {$field ni {beta occupancy}} { ::vmdkit::fail {VMD USAGE} $call "-field is beta or occupancy (a PDB's columns of values), not \"$field\"" }
        if {[llength $vals] != $n} { ::vmdkit::fail {VMD USAGE} $call "-values: one for each of the selection's $n atoms, not [llength $vals]" }
        dict set cols $field [_pdb_values $call $field $vals]
    }
    # (the options given: a selection of no atom may be given -beta {})
    set given [dict create]
    foreach {k v} $args { dict set given $k 1 }
    foreach f {beta occupancy} {
        set v [dict get $o -$f]
        if {![dict exists $given -$f]} continue
        if {[dict exists $cols $f]} { ::vmdkit::fail {VMD USAGE} $call "$f is given twice: -field $f and -$f" }
        if {[llength $v] != $n} { ::vmdkit::fail {VMD USAGE} $call "-$f: one for each of the selection's $n atoms, not [llength $v]" }
        dict set cols $f [_pdb_values $call $f $v]
    }
    if {![string is boolean -strict [dict get $o -replace]]} { ::vmdkit::fail {VMD USAGE} $call "-replace is 1 or 0" }
    set file [::vmdkit::files::path $file]
    if {![file isdirectory [file dirname $file]]} { ::vmdkit::fail {VMD IO} $call "there is no folder [file dirname $file]" }
    if {![dict get $o -replace]} {
        set why [::vmdkit::files::may_replace $file]
        if {$why ne ""} { ::vmdkit::fail {VMD EXISTS} $call $why }
    }
    set tmp [file join [file dirname $file] ".[file tail $file].vmdkit[pid][clock clicks]"]
    try {
        set old [dict create]
        try {
            dict for {f v} $cols {
                dict set old $f [$s get $f]
                $s set $f $v
            }
            if {[catch {$s writepdb $tmp} err]} { ::vmdkit::fail {VMD IO} $call "VMD did not write the PDB file: [string trim $err]" }
        } finally {
            dict for {f v} $old { $s set $f $v }
        }
        if {![file isfile $tmp] || [file size $tmp] == 0} { ::vmdkit::fail {VMD IO} $call "VMD wrote no PDB file" }
        file rename -force -- $tmp $file
        ::vmdkit::files::wrote $file -by [dict get $o -by]
    } finally {
        if {[file exists $tmp]} { catch {file delete -- $tmp} }
    }
    return $file
}
# Values a PDB's column holds (-99.99 to 999.99: VMD would write past it),
# made decimal.
proc ::vmdkit::vmd::_pdb_values {call field vals} {
    set i 0
    foreach v $vals {
        if {![::vmdkit::num::isnum $v] || [::vmdkit::num::dec $v] < -99.99 || [::vmdkit::num::dec $v] > 999.99} {
            ::vmdkit::fail {VMD VALUE} $call "value $i is not a number a PDB's $field holds (-99.99 to 999.99): \"$v\""
        }
        incr i
    }
    lmap v $vals { ::vmdkit::num::dec $v }
}

# The undo of a colouring by values: an atom field (user, beta …) set back
# for the atoms idx, to old, where it still holds what was written
# (-wrote: an atom the user changed since keeps the user's value); -rep: a
# representation, by its name (mol repname), deleted first.
proc ::vmdkit::vmd::undo_field {m field idx old args} {
    set call "vmdkit vmd undo_field"
    _need $call
    set o [::vmdkit::opts VMD $call {-wrote "" -rep ""} $args]
    set m [_check $call $m]
    if {[llength $idx] != [llength $old]} { ::vmdkit::fail {VMD USAGE} $call "one old value for each atom: [llength $idx] atoms, [llength $old] values" }
    set wrote [dict get $o -wrote]
    if {$wrote ne "" && [llength $wrote] != [llength $idx]} { ::vmdkit::fail {VMD USAGE} $call "-wrote: one value for each atom" }
    if {[dict get $o -rep] ne ""} {
        set r [::mol repindex $m [dict get $o -rep]]
        if {$r >= 0} { ::mol delrep $r $m }
    }
    set all [uplevel #0 [list ::atomselect $m all]]
    try {
        set vals [$all get $field]
        foreach i $idx v $old w $wrote {
            if {$wrote eq "" || [lindex $vals $i] == $w} { lset vals $i $v }
        }
        $all set $field $vals
    } finally {
        uplevel #0 [list $all delete]
    }
    return
}

# What tells a molecule's volume i apart: its size, origin and range (VMD
# gives a volume no name a script can read); "" without voltool.
proc ::vmdkit::vmd::volume_print {m i} {
    if {[info commands ::voltool] eq ""} { return "" }
    lmap w {xsize ysize zsize origin minmax} { ::voltool info $w -mol $m -vol $i }
}

# The undo of a map put on a molecule: the volume, found by its print (at
# the index it had, else wherever it is now: a volume before it was
# deleted; one gone already stays gone), deleted; -rep: its surface, by its
# representation's name, deleted first.
proc ::vmdkit::vmd::undo_volume {m vol args} {
    set call "vmdkit vmd undo_volume"
    _need $call
    set o [::vmdkit::opts VMD $call {-print "" -rep ""} $args]
    set m [_check $call $m]
    if {[dict get $o -rep] ne ""} {
        set r [::mol repindex $m [dict get $o -rep]]
        if {$r >= 0} { ::mol delrep $r $m }
    }
    set print [dict get $o -print]
    set nv [::molinfo $m get numvolumedata]
    set at ""
    if {$vol < $nv && ($print eq "" || [volume_print $m $vol] eq $print)} {
        set at $vol
    } elseif {$print ne ""} {
        for {set i [expr {$nv - 1}]} {$i >= 0} {incr i -1} {
            if {[volume_print $m $i] eq $print} { set at $i; break }
        }
    }
    if {$at ne ""} { ::mol voldelete $m $at }
    return
}

#---------------------------------------------------------------------------
# Graphics drawn by a host, and erased
#---------------------------------------------------------------------------

namespace eval ::vmdkit::vmd {
    # graphics drawn: {host key molid} -> {ids first last}, the ids a key
    # drew in a molecule's graphics list, oldest first, and what VMD said
    # the first and the last hold (graphics m info) when they were drawn:
    # VMD numbers a list's objects from 0 again after delete all (measured,
    # VMD 2.1a1), so an id kept may come to name another's object; an erase
    # deletes only while those two still hold what was drawn
    variable drawings {}
}

# An overlay drawn in molecule m's graphics list, as key's (a plugin's
# 3D overlay, a node's marks): items, each one graphics command and its words ({color red}
# {cylinder {0 0 0} {1 0 0} radius 0.2} …), each run as graphics m …, never
# evaluated as a script. What key drew in m before is erased first (a
# redraw), unless -add 1. An item VMD refuses erases what this call drew
# and fails, naming it. Returns how many objects key has in m (since 0.9.0).
proc ::vmdkit::vmd::overlay {m key items args} {
    set call "vmdkit vmd overlay"
    _need $call
    variable drawings
    set o [::vmdkit::opts VMD $call {-add 0 -host "\0"} $args]
    set h [_host $call $o]
    if {![string is boolean -strict [dict get $o -add]]} { ::vmdkit::fail {VMD USAGE} $call "-add is 1 or 0" }
    if {[catch {llength $key} n] || $n != 1 || [string trim $key] eq ""} { ::vmdkit::fail {VMD USAGE} $call "a key is one word, not \"$key\"" }
    if {[info commands ::graphics] eq ""} { ::vmdkit::fail {VMD STATE} $call "this VMD has no graphics command" }
    set m [_check $call $m]
    if {[catch {llength $items}]} { ::vmdkit::fail {VMD USAGE} $call "items is a list of graphics commands" }
    set i 0
    foreach it $items {
        if {[catch {llength $it} n] || $n == 0} { ::vmdkit::fail {VMD USAGE} $call "item $i is a graphics command and its words, not \"$it\"" }
        if {[lindex $it 0] in {delete list info exists replace}} {
            ::vmdkit::fail {VMD USAGE} $call "item $i: \"[lindex $it 0]\" draws nothing (vmdkit vmd erase deletes what a key drew)"
        }
        incr i
    }
    set k [list $h $key $m]
    if {![string is true -strict [dict get $o -add]]} {
        _erase_entry $k
    } elseif {[dict exists $drawings $k] && ![_drawn_holds $k]} {
        dict unset drawings $k
    }
    set ids {}
    set i 0
    foreach it $items {
        if {[catch {::graphics $m {*}$it} id]} {
            foreach g $ids { catch {::graphics $m delete $g} }
            ::vmdkit::fail {VMD VALUE} $call "item $i ([string range $it 0 80]): [string trim $id]"
        }
        lappend ids $id
        incr i
    }
    if {[dict exists $drawings $k]} {
        lassign [dict get $drawings $k] old first last
        set ids [concat $old $ids]
    }
    if {![llength $ids]} {
        dict unset drawings $k
        return 0
    }
    dict set drawings $k [list $ids [::graphics $m info [lindex $ids 0]] [::graphics $m info [lindex $ids end]]]
    llength $ids
}

# Do the first and the last id of a drawing still hold what was drawn?
proc ::vmdkit::vmd::_drawn_holds {k} {
    variable drawings
    lassign [dict get $drawings $k] ids first last
    set m [lindex $k 2]
    if {![exists $m]} { return 0 }
    expr {[::graphics $m info [lindex $ids 0]] eq $first && [::graphics $m info [lindex $ids end]] eq $last}
}
# A drawing erased and forgotten: how many objects were deleted (none when
# its molecule is gone, or its list was cleared and drawn again since).
proc ::vmdkit::vmd::_erase_entry {k} {
    variable drawings
    if {![dict exists $drawings $k]} { return 0 }
    set ok [_drawn_holds $k]
    lassign [dict get $drawings $k] ids
    dict unset drawings $k
    if {!$ok} { return 0 }
    set m [lindex $k 2]
    # (one delete all when every object in the list is the drawing's: each
    # delete costs VMD about 12 µs, DihedralView's viz3d.tcl measured)
    if {[::graphics $m list] eq $ids} {
        ::graphics $m delete all
    } else {
        foreach g $ids { ::graphics $m delete $g }
    }
    llength $ids
}

# Erase what a host drew: key's (every key's when none is given), in every
# molecule or -mol m's. Returns how many objects were deleted (since 0.9.0).
proc ::vmdkit::vmd::erase {args} {
    set call "vmdkit vmd erase"
    variable drawings
    if {[llength $args] % 2} { set key [lindex $args 0]; set args [lrange $args 1 end] } else { set key "\0" }
    set o [::vmdkit::opts VMD $call {-mol "" -host "\0"} $args]
    set h [_host $call $o]
    set mol [dict get $o -mol]
    if {$mol ne "" && [catch {::vmdkit::num::whole $mol -min 0} mol]} { ::vmdkit::fail {VMD USAGE} $call "-mol is a molecule's number, not \"[dict get $o -mol]\"" }
    if {![dict size $drawings]} { return 0 }
    if {![available]} { set drawings {}; return 0 }
    set n 0
    foreach k [dict keys $drawings] {
        lassign $k kh kk km
        if {$kh ne $h || ($key ne "\0" && $kk ne $key) || ($mol ne "" && $km != $mol)} continue
        incr n [_erase_entry $k]
    }
    return $n
}

# What a host has drawn: {key molid objects} each, by key then molecule
# (since 0.9.0).
proc ::vmdkit::vmd::drawn {args} {
    set call "vmdkit vmd drawn"
    variable drawings
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set out {}
    dict for {k e} $drawings {
        lassign $k kh kk km
        if {$kh ne $h} continue
        lappend out [list $kk $km [llength [lindex $e 0]]]
    }
    lsort -index 0 [lsort -index 1 -integer $out]
}

# The drawings of the molecules ms (every host's) erased, or forgotten when
# the molecule is gone (retire, remove_owned, prune).
proc ::vmdkit::vmd::_erase_on {ms} {
    variable drawings
    foreach k [dict keys $drawings] {
        if {[lindex $k 2] in $ms} { _erase_entry $k }
    }
}

#---------------------------------------------------------------------------
# VMD's colour scale, set and put back
#---------------------------------------------------------------------------

# VMD's colour scale is global: one for every molecule and plugin. With no
# option, how it is: {method M midpoint x min y max z}. With -method, set,
# and recorded as a change of the host's (-by: its maker), on no molecule
# (molid ""): put back, or retire, set the method back. Its midpoint, min
# and max are not set: VMD 2.1a1's color scale midpoint (min, max) sets
# that value and the other two to 0 (cmd_color.C), and no call of VMD's
# gives them back (trap T-VMD26). Returns the change's stamp, "" when
# nothing changed (since 0.9.0).
proc ::vmdkit::vmd::color_scale {args} {
    set call "vmdkit vmd color_scale"
    _need $call
    variable changes; variable stamp
    if {[info commands ::colorinfo] eq "" || [info commands ::color] eq ""} { ::vmdkit::fail {VMD STATE} $call "this VMD has no colour scale (colorinfo, color)" }
    foreach k {-midpoint -min -max} {
        if {$k in $args} {
            ::vmdkit::fail {VMD USAGE} $call "$k is not set: VMD's color scale [string range $k 1 end] sets the other two of midpoint, min and max to 0, and nothing puts them back (T-VMD26); set the method only"
        }
    }
    set o [::vmdkit::opts VMD $call {-method "\0" -by "" -host "\0"} $args]
    set h [_host $call $o]
    set now [_scale_now]
    if {[dict get $o -method] eq "\0"} { return $now }
    set meth [dict get $o -method]
    set all [::colorinfo scale methods]
    if {$meth ni $all} { ::vmdkit::fail {VMD USAGE} $call "-method is one of VMD's colour scales ([join $all {, }]), not \"$meth\"" }
    if {$meth eq [dict get $now method]} { return "" }
    ::color scale method $meth
    incr stamp
    lappend changes [list $stamp [dict get $o -by] "" "colour scale $meth" [list ::color scale method [dict get $now method]] other "" $h]
    return $stamp
}
proc ::vmdkit::vmd::_scale_now {} {
    set out [dict create]
    foreach k {method midpoint min max} { dict set out $k [::colorinfo scale $k] }
    return $out
}

#---------------------------------------------------------------------------
# Molecules a host loaded
#---------------------------------------------------------------------------

# Molecule m is key's (a node, a plugin's document), loaded with files of
# -stamp (what tells them apart: their names and dates); how it looks now
# is kept, to tell later whether the user changed it.
proc ::vmdkit::vmd::own {key m args} {
    set call "vmdkit vmd own"
    _need $call
    variable owned
    set o [::vmdkit::opts VMD $call {-stamp "" -host "\0"} $args]
    set h [_host $call $o]
    set m [_check $call $m]
    # (a molecule is one host's: another's would delete it under it; a key
    # owning another molecule still there would leave that one no one's)
    dict for {oh d} $owned {
        if {$oh eq $h} continue
        dict for {k e} $d {
            if {[lindex $e 0] == $m && [exists $m]} { ::vmdkit::fail {VMD STATE} $call "molecule $m is owned by another host (\"$oh\", key $k)" }
        }
    }
    set own [_mine $h]
    if {[dict exists $own $key]} {
        set was [lindex [dict get $own $key] 0]
        if {$was != $m && [exists $was]} { ::vmdkit::fail {VMD STATE} $call "$key owns molecule $was already: retire it first (vmdkit vmd retire)" }
    }
    dict set own $key [list $m [dict get $o -stamp] [look $m]]
    _keep $h $own
    return $m
}

# The molecule key owns (with -stamp: loaded with those files), if it is
# still there; else "".
proc ::vmdkit::vmd::owned {key args} {
    set call "vmdkit vmd owned"
    set o [::vmdkit::opts VMD $call {-stamp "\0" -host "\0"} $args]
    set h [_host $call $o]
    set own [_mine $h]
    if {![dict exists $own $key]} { return "" }
    lassign [dict get $own $key] m st
    if {![exists $m]} { dict unset own $key; _keep $h $own; return "" }
    if {[dict get $o -stamp] ne "\0" && $st ne [dict get $o -stamp]} { return "" }
    return $m
}

# {key molid …} of the host's molecules owned that are there.
proc ::vmdkit::vmd::owned_all {args} {
    set call "vmdkit vmd owned_all"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set out {}
    dict for {k e} [_mine $h] { if {[exists [lindex $e 0]]} { lappend out $k [lindex $e 0] } }
    return $out
}

# The entry of key moves to another key (as loaded: its look is kept).
proc ::vmdkit::vmd::move_owned {from to args} {
    set call "vmdkit vmd move_owned"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set own [_mine $h]
    if {![dict exists $own $from]} { ::vmdkit::fail {VMD VALUE} $call "no molecule is owned by \"$from\"" }
    if {$to ne $from && [dict exists $own $to] && [exists [lindex [dict get $own $to] 0]]} {
        ::vmdkit::fail {VMD STATE} $call "$to owns molecule [lindex [dict get $own $to] 0] already: retire it first"
    }
    dict set own $to [dict get $own $from]
    if {$to ne $from} { dict unset own $from }
    _keep $h $own
    return
}

# A molecule loaded with these files (stamp) by a key no longer there
# (alive: a command given a key's first part, before any /, returning 1
# when it is; keys detached, #…, are never there), or by another member of
# the same set (key/k), unchanged since (no change recorded on it, as it
# looked when loaded): it becomes key's. The molecule key owned before
# (another) goes: taken from another member of the same set, to that
# member's place (for it to take); else as retire has it (since 0.6.1:
# before, it was no one's, left in VMD). A dict {molid from said} (from:
# the key it was; said: what was done to the one before, in words, or
# ""), or "" when there is none. Only the host's molecules are taken.
proc ::vmdkit::vmd::adopt {key stamp alive args} {
    variable changes
    set call "vmdkit vmd adopt"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set own [_mine $h]
    set mine [lindex [split $key /] 0]
    dict for {n e} $own {
        lassign $e m st lk
        if {$n eq $key || $st ne $stamp || ![exists $m]} continue
        set who [lindex [split $n /] 0]
        if {![string match #* $n] && $who ne $mine && [{*}$alive $who]} continue
        if {[lsearch -exact -index 2 $changes $m] >= 0} continue
        if {$lk ne "" && [look $m] ne $lk} continue
        set said ""
        set before ""
        if {[dict exists $own $key]} { set before [dict get $own $key] }
        dict unset own $n
        if {$before ne "" && [lindex $before 0] != $m && [exists [lindex $before 0]]} {
            if {![string match #* $n] && $who eq $mine} {
                dict set own $n $before
            } else {
                dict unset own $key
                set said [_retire $before $h]
            }
        }
        dict set own $key $e
        _keep $h $own
        return [dict create molid $m from $n said $said]
    }
    return ""
}

# The molecule key owns goes: the changes recorded on it undone, then
# deleted, unless the user changed it (as it looks: representations, name,
# frames, coordinates): then it stays, as the user's. The entry is
# forgotten. Returns what was done, in words ("" when it was gone).
proc ::vmdkit::vmd::retire {key args} {
    set call "vmdkit vmd retire"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set own [_mine $h]
    if {![dict exists $own $key]} { return "" }
    set e [dict get $own $key]
    dict unset own $key
    _keep $h $own
    _retire $e $h
}
# (an entry {molid stamp look} no longer in owned)
proc ::vmdkit::vmd::_retire {e {h "\0"}} {
    variable changes
    lassign $e m st lk
    if {![exists $m]} { return "" }
    # (graphics drawn on it, every host's, erased: since 0.9.0)
    _erase_on [list $m]
    set left {}; set others {}; set failed {}
    for {set i [expr {[llength $changes] - 1}]} {$i >= 0} {incr i -1} {
        set c [lindex $changes $i]
        if {[lindex $c 2] != $m} { set left [linsert $left 0 $c]; continue }
        if {[catch {uplevel #0 [lindex $c 4]} err]} { lappend failed "[lindex $c 3] ($err)" }
        if {$h ne "\0" && [lindex $c 7] ne $h} { lappend others "[lindex $c 3] (host \"[lindex $c 7]\")" }
    }
    set changes $left
    _kept_gc
    # (said only when there is something to say: since 0.7.1)
    set also ""
    if {[llength $others]} { append also "; another host's changes on it undone: [join $others {, }]" }
    if {[llength $failed]} { append also "; not undone: [join $failed {, }]" }
    if {$lk ne "" && [look $m] ne $lk} {
        return "molecule $m was changed in VMD: it is kept, as yours$also"
    }
    ::mol delete $m
    return "molecule $m deleted$also"
}

# The members key/k with k >= first go (a set grown smaller), as retire
# has it. Returns what was done, a line each.
proc ::vmdkit::vmd::remove_owned_from {key first args} {
    set call "vmdkit vmd remove_owned_from"
    set h [_host $call [::vmdkit::opts VMD $call {-host "\0"} $args]]
    set said {}
    foreach n [dict keys [_mine $h]] {
        if {[string first $key/ $n] != 0} continue
        set k [string range $n [string length $key/] end]
        if {![regexp {^[0-9]+$} $k] || [::vmdkit::num::dec $k] < $first} continue
        set s [retire $n -host $h]
        if {$s ne ""} { lappend said $s }
    }
    return $said
}

# Delete the host's molecules owned (-key: one key's, and its members
# key/k unless -exact 1; -earlier 0: not those of keys detached); returns
# their numbers. The changes recorded on them are forgotten (every
# host's: the molecules are gone).
proc ::vmdkit::vmd::remove_owned {args} {
    set call "vmdkit vmd remove_owned"
    _need $call
    variable changes
    set o [::vmdkit::opts VMD $call {-key "" -exact 0 -earlier 1 -host "\0"} $args]
    set h [_host $call $o]
    set key [dict get $o -key]
    set own [_mine $h]
    set out {}
    dict for {n e} $own {
        if {$key ne "" && $n ne $key && ([dict get $o -exact] || [string first $key/ $n] != 0)} continue
        if {![dict get $o -earlier] && [string match #* $n]} continue
        set m [lindex $e 0]
        if {[exists $m]} { ::mol delete $m; lappend out $m }
        dict unset own $n
    }
    _keep $h $own
    set changes [lmap c $changes { if {[lindex $c 2] in $out} continue; set c }]
    variable drawings
    foreach k [dict keys $drawings] { if {[lindex $k 2] in $out} { dict unset drawings $k } }
    _kept_gc
    return $out
}

#---------------------------------------------------------------------------
# Pictures
#---------------------------------------------------------------------------

# A picture of what VMD shows, rendered to file (.ppm, .tga or .bmp: VMD
# writes no PNG, its TachyonInternal writes a TGA under that name,
# T-VMD11). -renderer TachyonInternal (works in text mode), snapshot (a
# window's), or a GPU ray tracer this VMD has, TachyonLOptiXInternal or
# TachyonLOSPRayInternal (they write the format of the file's extension,
# as VMD's ImageIO.C does), or Tachyon, VMD's external program, run by the
# kit at any size with no resize (since 0.9.0); -size {w h}: a GPU ray tracer takes it from
# VMD's environment (VMDOPTIXIMAGESIZE, VMDOSPRAYIMAGESIZE: no resize, put
# back after); for the others the display is resized for it, then put
# back, only when events_safe (else it is rendered at the display's size,
# and the notes say why); -frame: every molecule shows that frame (its last
# when it has fewer), then the frames shown are put back; -background: a
# colour of VMD's for this picture only (a gradient off meanwhile), put back
# after (since 0.9.2). The picture is rendered
# to a file of its own beside it, checked whole, then put in its place: a
# file named is never left half written. A file the kit did not write is
# replaced only with -replace 1. A dict {file width height renderer notes}.
proc ::vmdkit::vmd::picture {file args} {
    set call "vmdkit vmd picture"
    _need $call
    set o [::vmdkit::opts VMD $call {-renderer TachyonInternal -size {} -frame "" -background "" -replace 0 -by ""} $args]
    variable renderers; variable size_env
    set r [dict get $o -renderer]
    if {$r ni $renderers} { ::vmdkit::fail {VMD USAGE} $call "-renderer is [join [lrange $renderers 0 end-1] {, }] or [lindex $renderers end] (the renderers that write a picture themselves), not \"$r\"" }
    if {$r ni [::render list]} { ::vmdkit::fail {VMD STATE} $call "this VMD cannot render with $r (it can: [join [::render list] {, }])" }
    if {$r eq "snapshot" && ![window]} { ::vmdkit::fail {VMD STATE} $call "a snapshot needs VMD's window (in text mode there is none): render with TachyonInternal" }
    if {$r eq "Tachyon" && [tachyon] eq ""} { ::vmdkit::fail {VMD STATE} $call "VMD's Tachyon program does not run here ([_tachyon_why]): set TACHYON_BIN to one that does, or render with TachyonInternal" }
    set file [::vmdkit::files::path $file]
    set ext [string tolower [file extension $file]]
    if {$ext eq ".png"} { ::vmdkit::fail {VMD USAGE} $call "VMD writes no PNG (its TachyonInternal writes a TGA under that name): render to .ppm, .tga or .bmp" }
    if {$ext ni {.ppm .tga .bmp}} { ::vmdkit::fail {VMD USAGE} $call "a picture is .ppm, .tga or .bmp, not \"$ext\"" }
    if {![file isdirectory [file dirname $file]]} { ::vmdkit::fail {VMD IO} $call "there is no folder [file dirname $file]" }
    if {![string is boolean -strict [dict get $o -replace]]} { ::vmdkit::fail {VMD USAGE} $call "-replace is 1 or 0" }
    if {![dict get $o -replace]} {
        set why [::vmdkit::files::may_replace $file]
        if {$why ne ""} { ::vmdkit::fail {VMD EXISTS} $call $why }
    }
    set size [dict get $o -size]
    if {$size ne ""} {
        if {[llength $size] != 2} { ::vmdkit::fail {VMD USAGE} $call "-size is {width height}" }
        foreach v $size {
            if {[catch {::vmdkit::num::whole $v -min 1 -max 100000}]} { ::vmdkit::fail {VMD USAGE} $call "a size is a whole number of pixels, 1 or more, not \"$v\"" }
        }
        set size [lmap v $size { ::vmdkit::num::whole $v }]
    }
    set frame [dict get $o -frame]
    if {$frame ne "" && [catch {::vmdkit::num::whole $frame -min 0} frame]} { ::vmdkit::fail {VMD USAGE} $call "-frame is a frame, 0 or more, not \"[dict get $o -frame]\"" }
    # (another background for this picture only: a colour of VMD's, by its
    # name or number; since 0.9.2)
    set bg [dict get $o -background]
    if {$bg ne ""} {
        set names [::colorinfo colors]
        if {[string is integer -strict $bg] && $bg >= 0 && $bg < [llength $names]} { set bg [lindex $names $bg] }
        if {$bg ni $names} { ::vmdkit::fail {VMD USAGE} $call "-background is a colour of VMD's (colorinfo colors: [join [lrange $names 0 7] {, }] …), by its name or number, not \"[dict get $o -background]\"" }
    }
    set notes {}
    set oldsize [::display get size]
    set shown [dict create]
    foreach m [::molinfo list] { dict set shown $m [::molinfo $m get frame] }
    set stem [file join [file dirname $file] ".[file rootname [file tail $file]].vmdkit[pid][clock clicks]"]
    set tmp $stem$ext
    # (VMD 2.1a1 quits, saying nothing, rendering to a path of 256
    # characters or more: T-VMD29. The picture is rendered to tmp, beside
    # the file, its name longer: refused before anything is changed)
    if {[string length [file normalize $tmp]] >= 256} {
        ::vmdkit::fail {VMD USAGE} $call "the picture's path is too long for VMD: [string length [file normalize $file]] characters, and VMD 2.1a1 quits rendering to a path of 256 or more with the kit's temporary name beside it (T-VMD29): write it to a shorter path"
    }
    set resized 0
    # (environment variables set for the render: name -> {had value})
    set envs [dict create]
    set oldbg ""; set oldgrad ""
    try {
        if {$bg ne ""} {
            set oldbg [::colorinfo category Display Background]
            if {$oldbg ne $bg} { ::color Display Background $bg }
            # (a gradient would show instead of the colour: off meanwhile)
            if {![catch {::display get backgroundgradient} g] && $g in {on 1}} { set oldgrad $g; ::display backgroundgradient off }
        }
        if {[llength $size] && [dict exists $size_env $r]} {
            # (a GPU ray tracer's size: read by its render_to_file)
            _env_set envs [dict get $size_env $r] [join $size " "]
        } elseif {[llength $size] && $size ne $oldsize && $r ne "Tachyon"} {
            if {![events_safe]} {
                lappend notes "rendered at the display's size, [join $oldsize ×], not [join $size ×]: VMD's input is closed or a pipe, and a resize would make VMD read it (at its end VMD stops drawing anew and quits; T-VMD2). Start VMD with -size [join $size { }], which rounds up to 16, or run it in a terminal."
            } else {
                set resized 1
                if {![resize {*}$size]} { lappend notes "VMD's display cannot be [join $size ×] (larger than the screen?): rendered at [join [::display get size] ×]" }
            }
        }
        if {$frame ne ""} {
            dict for {m f} $shown {
                set nf [::molinfo $m get numframes]
                if {$nf > 0} { ::molinfo $m set frame [expr {min($frame, $nf - 1)}] }
            }
        }
        # (OptiX with VMDOPTIXWRITEALPHA writes RGBA, which only PNG holds)
        if {$r eq "TachyonLOptiXInternal"} { _env_unset envs VMDOPTIXWRITEALPHA }
        # (what a script changed just before is drawn first; never display
        # update ui, which reads VMD's input, T-VMD2)
        catch {::display update}
        if {$r eq "Tachyon"} {
            # (the external program, at any size: no resize)
            _tachyon $call $tmp $size
        } elseif {[catch {::render $r $tmp} err]} { ::vmdkit::fail {VMD IO} $call "VMD did not render the picture: [string trim $err]" }
        set why [_whole $tmp]
        if {$why ne ""} { ::vmdkit::fail {VMD IO} $call "VMD did not render the picture: $why" }
        # (its size as written: a GPU ray tracer's may not be the display's)
        set wh [_size $tmp]
        if {[llength $wh] != 2} { set wh [::display get size] }
        lassign $wh w h
        file rename -force -- $tmp $file
        ::vmdkit::files::wrote $file -by [dict get $o -by]
    } finally {
        _env_back $envs
        if {$oldbg ne "" && [::colorinfo category Display Background] ne $oldbg} { catch {::color Display Background $oldbg} }
        if {$oldgrad ne ""} { catch {::display backgroundgradient on} }
        if {$resized} { catch {resize {*}$oldsize} }
        dict for {m f} $shown { if {[exists $m] && $f >= 0} { catch {::molinfo $m set frame $f} } }
        if {[file exists $tmp]} { catch {file delete -- $tmp} }
    }
    dict create file $file width $w height $h renderer $r notes $notes
}

# VMD's external Tachyon program, when it runs here: $TACHYON_BIN (VMD sets
# it when it starts: the one beside it), else the program VMD's Tachyon
# renderer is set to run (render options Tachyon), else tachyon on the
# PATH; "" when none runs. Each is run once with no arguments (it prints
# its options and ends), its answer kept while the file is as it was: a
# program can be there and not start (on macOS 26, VMD 2.1a1's own stops
# at a library whose signature macOS refuses). Since 0.9.0.
proc ::vmdkit::vmd::tachyon {} {
    variable tachyons
    set cands {}
    if {[info exists ::env(TACHYON_BIN)] && $::env(TACHYON_BIN) ne ""} { lappend cands $::env(TACHYON_BIN) }
    if {[llength [info commands ::render]] && ![catch {::render options Tachyon} opt]} {
        # (its first word, quoted or not)
        if {[regexp {^\s*"([^"]+)"} $opt -> b] || [regexp {^\s*(\S+)} $opt -> b]} { lappend cands $b }
    }
    set a [auto_execok tachyon]
    if {$a ne ""} { lappend cands [lindex $a 0] }
    foreach c $cands {
        if {![file isfile $c] || ![file executable $c]} continue
        set st [list [file mtime $c] [file size $c]]
        if {![dict exists $tachyons $c] || [lindex [dict get $tachyons $c] 0] ne $st} {
            catch {exec $c << "" 2>@1} said
            set ok [expr {[string match -nocase "*tachyon*" $said] && [string match "*Valid options*" $said]}]
            dict set tachyons $c [list $st $ok [string range [string trim $said] 0 300]]
        }
        if {[lindex [dict get $tachyons $c] 1]} { return $c }
    }
    return ""
}
# Why no Tachyon runs: the programs tried and what they said.
proc ::vmdkit::vmd::_tachyon_why {} {
    variable tachyons
    if {![dict size $tachyons]} { return "there is none: no TACHYON_BIN, no tachyon on the PATH" }
    set out {}
    dict for {c e} $tachyons {
        set said [lindex [split [lindex $e 2] \n] 0]
        lappend out "$c did not start: $said"
    }
    join $out "; "
}
# Render with the external Tachyon into file (its format by its extension:
# .ppm PPM, .tga TARGA, .bmp BMP), at size {w h} (by default the
# display's): VMD writes the scene, Tachyon renders it at that size. In a
# folder of the kit's own, with plain names: Tachyon writes nothing to a
# path with a space in it (DihedralView's figures.tcl).
proc ::vmdkit::vmd::_tachyon {call file size} {
    set bin [tachyon]
    switch -- [string tolower [file extension $file]] {
        .ppm { set fmt PPM }
        .tga { set fmt TARGA }
        .bmp { set fmt BMP }
    }
    set ext [string tolower [file extension $file]]
    if {![llength $size]} { set size [::display get size] }
    lassign $size w h
    set aa 12
    catch {set aa [::render aasamples Tachyon]}
    set dir [file join [::vmdkit::files::home] tmp "tachyon-[pid]-[clock clicks]"]
    file mkdir $dir
    set here [pwd]
    try {
        if {[catch {::render Tachyon [file join $dir scene.dat]} err]} { ::vmdkit::fail {VMD IO} $call "VMD did not write the scene for Tachyon: [string trim $err]" }
        cd $dir
        catch {exec $bin -aasamples $aa -res $w $h scene.dat -format $fmt -o image$ext << "" 2>@1} said
        cd $here
        if {![file isfile [file join $dir image$ext]]} {
            ::vmdkit::fail {VMD IO} $call "Tachyon did not render the picture: [string range [string trim $said] 0 300]"
        }
        file rename -force -- [file join $dir image$ext] $file
    } finally {
        cd $here
        foreach f [list scene.dat image$ext] { catch {file delete -- [file join $dir $f]} }
        catch {file delete -- $dir}
    }
}

# Environment variables set for a while: the variable (in the caller) of a
# dict name -> {had value} of what they were, and back.
proc ::vmdkit::vmd::_env_set {var name value} {
    upvar 1 $var saved
    if {![dict exists $saved $name]} {
        if {[info exists ::env($name)]} { dict set saved $name [list 1 $::env($name)] } else { dict set saved $name [list 0 ""] }
    }
    set ::env($name) $value
}
proc ::vmdkit::vmd::_env_unset {var name} {
    upvar 1 $var saved
    if {![dict exists $saved $name]} {
        if {[info exists ::env($name)]} { dict set saved $name [list 1 $::env($name)] } else { dict set saved $name [list 0 ""] }
    }
    unset -nocomplain ::env($name)
}
proc ::vmdkit::vmd::_env_back {saved} {
    dict for {name e} $saved {
        lassign $e had v
        if {$had} { set ::env($name) $v } else { unset -nocomplain ::env($name) }
    }
}

# The size {w h} a picture file's header gives (PPM P6, TGA, BMP), or {}.
proc ::vmdkit::vmd::_size {f} {
    if {[catch {open $f rb} fh]} { return {} }
    try { set head [read $fh 64] } finally { close $fh }
    switch -- [string tolower [file extension $f]] {
        .ppm {
            if {[regexp {^P6\s+(?:#[^\n]*\n\s*)*([0-9]+)\s+([0-9]+)\s} $head -> w h]} { return [list $w $h] }
        }
        .tga {
            if {[string length $head] >= 18} {
                binary scan $head @12s@14s w h
                return [list [expr {$w & 0xffff}] [expr {$h & 0xffff}]]
            }
        }
        .bmp {
            if {[string length $head] >= 26 && [string range $head 0 1] eq "BM"} {
                binary scan $head @18i@22i w h
                return [list $w [expr {abs($h)}]]
            }
        }
    }
    return {}
}

# "" when a picture file is whole, else what is wrong: the header's size
# against the file's (PPM P6, uncompressed TGA, BMP).
proc ::vmdkit::vmd::_whole {f} {
    if {![file exists $f] || [file size $f] == 0} { return "no picture was written" }
    set size [file size $f]
    set fh [open $f rb]
    try { set head [read $fh 64] } finally { close $fh }
    switch -- [string tolower [file extension $f]] {
        .ppm {
            if {![regexp {^P6\s+(?:#[^\n]*\n\s*)*([0-9]+)\s+([0-9]+)\s+([0-9]+)\s} $head all w h mx]} { return "not a PPM picture" }
            if {$w == 0 || $h == 0} { return "an empty picture (${w}×${h})" }
            set bytes 3
            if {$mx > 255} { set bytes 6 }
            set need [expr {[string length $all] + $w * $h * $bytes}]
            if {$size < $need} { return "the picture was not written whole ($size of $need bytes)" }
        }
        .tga {
            if {[string length $head] < 18} { return "not a TGA picture" }
            binary scan $head @2c@12s@14s@16c type w h bits
            set w [expr {$w & 0xffff}]; set h [expr {$h & 0xffff}]; set bits [expr {$bits & 0xff}]
            if {$w == 0 || $h == 0} { return "an empty picture (${w}×${h})" }
            # (uncompressed only: a compressed one has no fixed size)
            if {$type == 2 && $size < 18 + $w * $h * ($bits / 8)} { return "the picture was not written whole" }
        }
        .bmp {
            if {[string length $head] < 26 || [string range $head 0 1] ne "BM"} { return "not a BMP picture" }
            binary scan $head @2i@18i@22i need w h
            if {$w == 0 || $h == 0} { return "an empty picture (${w}×[expr {abs($h)}])" }
            if {$need > 0 && $size < $need} { return "the picture was not written whole ($size of $need bytes)" }
        }
    }
    return ""
}

#---------------------------------------------------------------------------
# VMD's news: its molecules and frames changed
#---------------------------------------------------------------------------

namespace eval ::vmdkit::vmd {
    # listeners: token -> {command frames}; the news heard since the last
    # call (molecules, frames); the idle call pending; the variables traced
    variable news_listeners {}
    variable news_tokens 0
    variable news_due {}
    variable news_pending ""
    variable news_traced {}
    # molecules' frames followed (follow): token -> {molid cmd every}; the
    # last call's time (ms), the timer pending, the frame last said
    variable news_follows {}
    variable news_last {}
    variable news_timers {}
    variable news_sent {}
}

# Hear VMD's molecules change: cmd is called with what changed, a list of
# molecules (loaded, deleted, renamed, made top) and frames (a molecule's
# frame shown or read; with -frames 1 only), once the event loop is idle
# after VMD said so. Returns a token for unlisten. Nothing is heard
# outside VMD unless the kit's stubs write VMD's variables (since 0.8.0;
# what VMD 2.1a1 writes: tests/conformance.tcl).
proc ::vmdkit::vmd::listen {cmd args} {
    set call "vmdkit vmd listen"
    variable news_listeners; variable news_tokens
    set o [::vmdkit::opts VMD $call {-frames 0} $args]
    if {![string is list $cmd] || [llength $cmd] == 0} { ::vmdkit::fail {VMD USAGE} $call "cmd is a command prefix" }
    if {![string is boolean -strict [dict get $o -frames]]} { ::vmdkit::fail {VMD USAGE} $call "-frames is 1 or 0, not \"[dict get $o -frames]\"" }
    set t [incr news_tokens]
    dict set news_listeners $t [list $cmd [string is true -strict [dict get $o -frames]]]
    _news_retrace
    return $t
}
proc ::vmdkit::vmd::unlisten {token} {
    variable news_listeners
    if {![dict exists $news_listeners $token]} { return 0 }
    dict unset news_listeners $token
    _news_retrace
    return 1
}
# The variables of VMD traced now (none when nobody listens).
proc ::vmdkit::vmd::traced {} {
    variable news_traced
    return $news_traced
}

# Follow molecule m's frame: cmd is called with the frame shown, when it
# changes, at most every -every ms (100), the last one always said: while
# VMD plays, a plugin redraws as often as it can afford, not at every
# frame (DihedralView's plots: a repaint costs ~35 ms on macOS). When m is
# deleted, cmd is called once with "" and the follow ends. Returns a token
# for unfollow (since 0.9.0).
proc ::vmdkit::vmd::follow {m cmd args} {
    set call "vmdkit vmd follow"
    _need $call
    variable news_follows; variable news_tokens; variable news_last; variable news_sent
    set o [::vmdkit::opts VMD $call {-every 100} $args]
    if {![string is list $cmd] || [llength $cmd] == 0} { ::vmdkit::fail {VMD USAGE} $call "cmd is a command prefix" }
    if {[catch {::vmdkit::num::whole [dict get $o -every] -min 0 -max 60000} every]} {
        ::vmdkit::fail {VMD USAGE} $call "-every is a whole number of milliseconds, 0 to 60000, not \"[dict get $o -every]\""
    }
    set m [_check $call $m]
    set t [incr news_tokens]
    dict set news_follows $t [list $m $cmd $every]
    dict set news_last $t 0
    dict set news_sent $t [::molinfo $m get frame]
    _news_retrace
    return $t
}
# Stop following: 1 when token was a follow, 0 otherwise (since 0.9.0).
proc ::vmdkit::vmd::unfollow {token} {
    variable news_follows; variable news_last; variable news_timers; variable news_sent
    if {![dict exists $news_follows $token]} { return 0 }
    if {[dict exists $news_timers $token]} { after cancel [dict get $news_timers $token] }
    foreach v {news_follows news_last news_timers news_sent} { dict unset $v $token }
    _news_retrace
    return 1
}
# A frame shown changed: the follows of its molecule called now (once the
# event loop is idle) or when their -every has passed since their last call.
proc ::vmdkit::vmd::_follow_due {m} {
    variable news_follows; variable news_last; variable news_timers
    set now [clock milliseconds]
    dict for {t f} $news_follows {
        if {[lindex $f 0] != $m || [dict exists $news_timers $t]} continue
        set wait [expr {[lindex $f 2] - ($now - [dict get $news_last $t])}]
        if {$wait > 0} {
            dict set news_timers $t [after $wait [list ::vmdkit::vmd::_follow_tell $t]]
        } else {
            dict set news_timers $t [after idle [list ::vmdkit::vmd::_follow_tell $t]]
        }
    }
}
proc ::vmdkit::vmd::_follow_tell {t} {
    variable news_follows; variable news_last; variable news_timers; variable news_sent
    dict unset news_timers $t
    if {![dict exists $news_follows $t]} return
    lassign [dict get $news_follows $t] m cmd
    if {![exists $m]} { _follow_gone $t; return }
    set f [::molinfo $m get frame]
    dict set news_last $t [clock milliseconds]
    if {$f eq [dict get $news_sent $t]} return
    dict set news_sent $t $f
    if {[catch {{*}$cmd $f} err]} { ::vmdkit::log warning "vmdkit vmd follow: its command failed: $err" }
}
# Molecule m's follows ended (it was deleted): each command told once, "".
proc ::vmdkit::vmd::_follow_gone {t} {
    variable news_follows
    if {![dict exists $news_follows $t]} return
    set cmd [lindex [dict get $news_follows $t] 1]
    unfollow $t
    if {[catch {{*}$cmd ""} err]} { ::vmdkit::log warning "vmdkit vmd follow: its command failed: $err" }
}

# Trace VMD's variables while someone listens or follows (vmd_frame only
# while a listener wants frames or a molecule is followed), and no longer
# after.
proc ::vmdkit::vmd::_news_retrace {} {
    variable news_listeners; variable news_traced; variable news_pending; variable news_due; variable news_follows
    set want {}
    if {[dict size $news_listeners] || [dict size $news_follows]} { lappend want vmd_molecule vmd_initialize_structure }
    dict for {t l} $news_listeners { if {[lindex $l 1]} { lappend want vmd_frame; break } }
    if {[dict size $news_follows] && "vmd_frame" ni $want} { lappend want vmd_frame }
    foreach v $news_traced {
        if {$v ni $want} { catch {trace remove variable ::$v write ::vmdkit::vmd::_news_trace} }
    }
    foreach v $want {
        if {$v ni $news_traced} { trace add variable ::$v write ::vmdkit::vmd::_news_trace }
    }
    set news_traced $want
    if {![llength $want] && $news_pending ne ""} { after cancel $news_pending; set news_pending ""; set news_due {} }
}
# A write by VMD (a trace hears the name as written, with or without ::):
# noted, the listeners called once the event loop is idle.
proc ::vmdkit::vmd::_news_trace {name1 name2 op} {
    variable news_due; variable news_pending; variable news_listeners; variable news_follows
    if {[string match *vmd_frame $name1]} { set k frames } else { set k molecules }
    if {[dict size $news_follows]} {
        if {$k eq "frames"} {
            _follow_due $name2
        } elseif {[string match *vmd_initialize_structure $name1] && ![catch {set ::vmd_initialize_structure($name2)} v] && $v == 0} {
            # (a molecule deleted: its follows told once the event loop is idle)
            dict for {t f} $news_follows {
                if {[lindex $f 0] == $name2} { after idle [list ::vmdkit::vmd::_follow_gone $t] }
            }
        }
    }
    if {![dict size $news_listeners]} return
    if {$k ni $news_due} { lappend news_due $k }
    if {$news_pending eq ""} { set news_pending [after idle ::vmdkit::vmd::_news_tell] }
    return
}
proc ::vmdkit::vmd::_news_tell {} {
    variable news_due; variable news_pending; variable news_listeners
    set news_pending ""
    set news $news_due
    set news_due {}
    dict for {t l} $news_listeners {
        lassign $l cmd frames
        set heard $news
        if {!$frames} { set heard [lsearch -all -inline -exact $news molecules] }
        if {![llength $heard]} continue
        # (a listener may unlisten another: it is not called then)
        if {![dict exists $news_listeners $t]} continue
        if {[catch {{*}$cmd $heard} err]} { ::vmdkit::log warning "vmdkit vmd listen: a listener failed: $err" }
    }
}

package provide vmdkit::vmd 1.9.0
