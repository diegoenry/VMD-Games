# vmdkit::stubs — fake VMD commands for plain Tcl, so that code written
# for VMD can be tested in tclsh: atomselect, molinfo, mol, measure,
# animate, vmd_install_extension and tk_messageBox, over molecules made
# from data. What they answer is VMD's: tests/conformance.tcl holds the
# calls and their answers, run in VMD 2.1a1 (tests/t1/stubs.tcl) and
# against the stubs (tests/t0/stubs.tcl). Where a fake knows less than
# VMD, or is stricter, it fails with a message saying so; it never answers
# "all" for a selection it cannot read. They write VMD's callback
# variables as VMD 2.1a1 does (vmd_molecule, vmd_initialize_structure,
# vmd_frame), so that code following VMD can be tested too. Since 0.9.0
# also graphics (a molecule's graphics list, its ids numbered as VMD's),
# the colour scale (color scale, colorinfo scale), the per-frame atom
# fields user to user4 (single precision, as VMD keeps them) and a
# selection's writepdb. From the first
# VMDKit (lib/testkit/stubs/stubs.tcl, after ten projects' own stubs).
# docs/modules/stubs.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9

namespace eval ::vmdkit::stubs {
    variable mols [dict create]   ;# id -> {name n atoms {{key value …} …} frames {{{x y z} …} …} frame f}
    variable next 0               ;# ids are never used twice, as in VMD
    variable top -1
    variable sels [dict create]   ;# handle -> {mol id text t frame now|last|n idx {…} global 0|1}
    variable selseq 0
    variable calls {}
    variable answers [dict create]
    variable macros [dict create]
    variable installed 0
    variable saved {}
    # the command each fake stands for: the global name, the procedure here
    variable commands {atomselect _atomselect molinfo _molinfo mol _mol measure _measure animate _animate
                       vmd_install_extension _install_extension tk_messageBox _message_box
                       graphics _graphics color _color colorinfo _colorinfo}
    # what VMD gives an atom that was told nothing (measured)
    variable defaults {name X type X resname UNK resid 0 chain X segname {} element X mass 12.0 charge 0.0
                       beta 0.0 occupancy 1.0 radius 1.5 altloc {} insertion { } segid {} residue 0}
    variable floats {x y z mass charge beta occupancy radius user user2 user3 user4}
    # the atom fields VMD keeps per frame (its timestep), in single precision
    variable per_frame {user user2 user3 user4}
    # VMD's colour scale (VMD 2.1a1's defaults, as it reads them back) and its methods
    variable scale {method RWB midpoint 0.5 min 0.05999999865889549 max 1.0}
    variable scale_methods {RWB BWR RGryB BGryR RGB BGR RWG GWR GWB BWG BlkW WBlk cividis viridis magma plasma
                            inferno CET_L3 CET_L8 CET_L9 CET_L16 CET_L17 CET_L18 CET_L19 CET_L20 CET_C2 CET_C4
                            CET_C6 CET_C7 CET_I1 CET_I2 CET_I3 CET_D11 CET_D12 turbo CET_R2}
    # what graphics draws (VMD 2.1a1's MoleculeGraphics; resolution is not one)
    variable shapes {point pickpoint line cylinder cone sphere triangle trinorm tricolor text color material materials}
    variable ints {resid index serial residue}
    # mol subcommands that change what is drawn: recorded, nothing done
    variable quiet {addrep delrep representation rep color selection material modstyle modcolor modselect
                    modmaterial on off show hide showrep fix free active inactive scaleminmax
                    smoothrep selupdate colupdate reanalyze ssrecalc bondsrecalc}
    namespace export {[a-z]*}
    namespace ensemble create
}

# A number as VMD keeps it, in single precision (0.1 is 0.10000000149011612).
proc ::vmdkit::stubs::_f32 {v} {
    binary scan [binary format f $v] f r
    return $r
}
# An error as the faked command itself raises it.
proc ::vmdkit::stubs::_err {msg} {
    return -code error -level 2 $msg
}
proc ::vmdkit::stubs::_record {args} {
    variable calls
    lappend calls $args
    return
}
# One of VMD's callback variables written, as VMD writes it: a global
# array element named without ::, which is the name a trace hears; an
# error of a trace on it ignored, as VMD ignores it.
proc ::vmdkit::stubs::_fire {name id value} {
    catch {uplevel #0 [list set ${name}($id) $value]}
    return
}

#---------------------------------------------------------------------------
# The commands of the package
#---------------------------------------------------------------------------

# Define the fake commands (an error inside VMD, where the real ones are).
proc ::vmdkit::stubs::install {} {
    variable installed; variable commands; variable saved
    if {$installed} return
    foreach c {atomselect molinfo mol measure animate} {
        if {[info commands ::$c] ne ""} {
            ::vmdkit::fail {STUBS STATE} "vmdkit stubs install" "VMD is here (the command $c exists): the stubs are for plain Tcl"
        }
    }
    foreach {c target} $commands {
        # (a tk_messageBox that is there, with Tk loaded, is put back by remove)
        if {[info commands ::$c] ne ""} { rename ::$c ::vmdkit::stubs::_real_$c; lappend saved $c }
        interp alias {} ::$c {} ::vmdkit::stubs::$target
    }
    set installed 1
    return
}

# Forget the molecules, selections, calls, answers and macros.
proc ::vmdkit::stubs::reset {} {
    variable mols [dict create]; variable top -1; variable next 0
    variable scale [dict create method RWB midpoint 0.5 min 0.05999999865889549 max 1.0]
    variable sels; variable selseq 0
    variable calls {}; variable answers [dict create]; variable macros [dict create]
    foreach h [dict keys $sels] { catch {rename ::$h {}} }
    set sels [dict create]
    return
}

# Reset, and take the fake commands away (the real tk_messageBox back).
proc ::vmdkit::stubs::remove {} {
    variable installed; variable commands; variable saved
    reset
    if {!$installed} return
    foreach {c target} $commands {
        catch {rename ::$c {}}
        if {$c in $saved} { rename ::vmdkit::stubs::_real_$c ::$c }
    }
    set saved {}
    set installed 0
    return
}

# The selections alive (a test asserts none is left).
proc ::vmdkit::stubs::selections {} {
    variable sels
    lsort -dictionary [dict keys $sels]
}

# The calls made to mol, measure, animate, vmd_install_extension and
# tk_messageBox, in order (a command's name: its calls only).
proc ::vmdkit::stubs::calls {{command ""}} {
    variable calls
    if {$command eq ""} { return $calls }
    lsearch -all -inline -exact -index 0 $calls $command
}

# What a call returns that the stubs do not compute: answer command
# ?subcommand? value (molinfo key, mol sub, measure sub, tk_messageBox).
proc ::vmdkit::stubs::answer {args} {
    variable answers
    if {[llength $args] ni {2 3}} { ::vmdkit::fail {STUBS USAGE} "vmdkit stubs answer" "give a command, a subcommand if it has one, and the value" }
    dict set answers [lrange $args 0 end-1] [lindex $args end]
    return
}

# A molecule from data: {name N atoms {{key value …} …} frames {{{x y z}
# …} …}}, atoms with any of VMD's atom fields; residue, when not given,
# counted anew each time resid, chain, segname or insertion changes (an
# approximation: VMD decides from the bonds). Returns its id.
proc ::vmdkit::stubs::new_molecule {spec} {
    variable floats
    set call "vmdkit stubs new_molecule"
    if {[catch {dict size $spec}]} { ::vmdkit::fail {STUBS USAGE} $call "a molecule is {name … atoms {…} frames {…}}" }
    dict for {k v} $spec {
        if {$k ni {name atoms frames}} { ::vmdkit::fail {STUBS USAGE} $call "no key \"$k\"; the keys are name, atoms and frames" }
    }
    if {![dict exists $spec atoms]} { ::vmdkit::fail {STUBS USAGE} $call "it needs atoms: one {key value …} for each" }
    set atoms {}
    set residue -1; set last "\0"
    foreach a [dict get $spec atoms] {
        if {[catch {dict size $a}]} { ::vmdkit::fail {STUBS USAGE} $call "atom [llength $atoms] is not {key value …}" }
        foreach k $floats {
            if {[dict exists $a $k]} {
                if {![string is double -strict [dict get $a $k]]} { ::vmdkit::fail {STUBS USAGE} $call "atom [llength $atoms]: $k is not a number" }
                dict set a $k [expr {double([dict get $a $k])}]
            }
        }
        set key {}
        foreach k {resid chain segname insertion} {
            if {[dict exists $a $k]} { lappend key [dict get $a $k] } else { lappend key "" }
        }
        if {$key ne $last} { incr residue; set last $key }
        if {![dict exists $a residue]} { dict set a residue $residue }
        lappend atoms $a
    }
    set frames {}
    if {[dict exists $spec frames]} {
        foreach f [dict get $spec frames] {
            if {[llength $f] != [llength $atoms]} { ::vmdkit::fail {STUBS USAGE} $call "frame [llength $frames] has [llength $f] positions for [llength $atoms] atoms" }
            set frame {}
            foreach p $f {
                if {[llength $p] != 3 || ![string is double -strict [lindex $p 0]] || ![string is double -strict [lindex $p 1]] || ![string is double -strict [lindex $p 2]]} {
                    ::vmdkit::fail {STUBS USAGE} $call "frame [llength $frames]: a position is {x y z}, three numbers"
                }
                lappend frame [lmap v $p { expr {double($v)} }]
            }
            lappend frames $frame
        }
    }
    set name ""
    if {[dict exists $spec name]} { set name [dict get $spec name] }
    set id [_newmol $name $atoms $frames]
    # (as VMD reading a file: the molecule made top, its structure, then a
    # frame shown as each is read)
    _fire vmd_molecule $id 4
    _fire vmd_initialize_structure $id 1
    for {set f 0} {$f < [llength $frames]} {incr f} { _fire vmd_frame $id $f }
    return $id
}

proc ::vmdkit::stubs::_newmol {name atoms frames} {
    variable mols; variable next; variable top
    set id $next
    incr next
    if {$name eq ""} { set name molecule$id }
    set shown -1
    if {[llength $frames]} { set shown 0 }
    dict set mols $id [dict create name $name atoms $atoms frames $frames frame $shown user [dict create] \
        graphics [dict create next 0 objs [dict create] replace ""]]
    set top $id
    return $id
}

# The id a word names: a number, or top.
proc ::vmdkit::stubs::_molid {word} {
    variable top
    if {$word eq "top"} { return $top }
    return $word
}

#---------------------------------------------------------------------------
# molinfo and mol
#---------------------------------------------------------------------------

proc ::vmdkit::stubs::_molinfo {args} {
    variable mols; variable top; variable answers
    set a0 [lindex $args 0]
    if {[llength $args] == 1} {
        switch -- $a0 {
            top { return $top }
            list { return [dict keys $mols] }
            num { return [dict size $mols] }
        }
    }
    if {$a0 eq "index" && [llength $args] == 2} { return [lindex [dict keys $mols] [lindex $args 1]] }
    lassign $args - what keys value
    if {$what ni {get set}} { _err "the stub's molinfo takes: top, list, num, index i, <molid> get {keys}, <molid> set frame f." }
    set id [_molid $a0]
    if {![dict exists $mols $id]} { _err "molinfo: $what: no molecule exists with id $a0" }
    set mol [dict get $mols $id]
    if {$what eq "set"} {
        if {$keys ne "frame"} { _err "the stub's molinfo sets only the frame." }
        set n [llength [dict get $mol frames]]
        # (VMD takes a frame outside the molecule without an error; the stub is stricter)
        if {![string is integer -strict $value] || $value < 0 || $value >= $n} { _err "the stub's molinfo: frame $value is outside the molecule's $n frames (VMD would not say so)." }
        dict set mols $id frame $value
        _fire vmd_frame $id $value
        return
    }
    set out {}
    foreach k $keys {
        switch -- $k {
            numframes { lappend out [llength [dict get $mol frames]] }
            frame { lappend out [dict get $mol frame] }
            numatoms { lappend out [llength [dict get $mol atoms]] }
            name { lappend out [dict get $mol name] }
            id { lappend out $id }
            default {
                if {![dict exists $answers [list molinfo $k]]} { _err "molinfo: cannot find molinfo attribute '$k'" }
                lappend out [dict get $answers [list molinfo $k]]
            }
        }
    }
    if {[llength $keys] == 1} { return [lindex $out 0] }
    return $out
}

proc ::vmdkit::stubs::_mol {args} {
    variable mols; variable top; variable answers; variable quiet
    _record mol {*}$args
    set sub [lindex $args 0]
    switch -- $sub {
        new {
            if {[llength $args] == 3 && [lindex $args 1] eq "atoms" && [string is integer -strict [lindex $args 2]] && [lindex $args 2] >= 0} {
                set id [_newmol "" [lrepeat [lindex $args 2] {}] {}]
                # (VMD 2.1a1 writes top, then new, then the structure)
                _fire vmd_molecule $id 4
                _fire vmd_molecule $id 1
                _fire vmd_initialize_structure $id 1
                return $id
            }
            _err "the stub's mol reads no file: make the molecule with \"vmdkit stubs new_molecule\", or \"mol new atoms n\"."
        }
        addfile - load - urlload - pdbload {
            _err "the stub's mol reads no file: make the molecule with \"vmdkit stubs new_molecule\"."
        }
        delete {
            set which [lindex $args 1]
            if {$which eq "all"} { set ids [dict keys $mols] } else { set ids [list [_molid $which]] }
            foreach id $ids {
                if {![dict exists $mols $id]} continue
                dict unset mols $id
                # (the top molecule deleted: the last one left becomes top,
                # said first; then the molecule's end, as VMD says it)
                if {$id == $top} {
                    set top -1
                    if {[dict size $mols]} { set top [lindex [dict keys $mols] end] }
                    _fire vmd_molecule $top 4
                }
                _fire vmd_initialize_structure $id 0
                _fire vmd_molecule $id 0
            }
            return
        }
        top {
            set id [_molid [lindex $args 1]]
            if {![dict exists $mols $id]} { _err "mol top: no molecule exists with id [lindex $args 1]" }
            set top $id
            _fire vmd_molecule $id 4
            return
        }
        rename {
            if {[llength $args] != 3} { _err "usage: mol rename <molid> <name>" }
            set id [_molid [lindex $args 1]]
            if {![dict exists $mols $id]} { _err "mol rename: no molecule exists with id [lindex $args 1]" }
            dict set mols $id name [lindex $args 2]
            _fire vmd_molecule $id 2
            return
        }
        default {
            if {[dict exists $answers [list mol $sub]]} { return [dict get $answers [list mol $sub]] }
            if {$sub in $quiet} return
            _err "the stub's mol does not answer \"$sub\"; give its answer with: vmdkit stubs answer mol $sub value"
        }
    }
}

#---------------------------------------------------------------------------
# Selections
#---------------------------------------------------------------------------

# One field of one atom of a molecule, at a frame (-1: no frame).
proc ::vmdkit::stubs::_attr {mol i key frame} {
    variable defaults
    switch -- $key {
        index { return $i }
        x - y - z {
            if {$frame < 0} { return 0.0 }
            return [lindex [dict get $mol frames] $frame $i [lsearch -exact {x y z} $key]]
        }
        user - user2 - user3 - user4 {
            # (a frame's, as VMD keeps them; none without a frame: 0.0)
            if {$frame < 0} { return 0.0 }
            if {[dict exists $mol user $key]} {
                set vs [lindex [dict get $mol user $key] $frame]
                if {[llength $vs]} { return [lindex $vs $i] }
            }
            set atom [lindex [dict get $mol atoms] $i]
            if {[dict exists $atom $key]} { return [dict get $atom $key] }
            return 0.0
        }
    }
    set atom [lindex [dict get $mol atoms] $i]
    if {[dict exists $atom $key]} { return [dict get $atom $key] }
    if {$key eq "serial"} { return [expr {$i + 1}] }
    if {[dict exists $defaults $key]} { return [dict get $defaults $key] }
    return -code error "cannot find attribute '$key'"
}

# The atoms a selection text names, in a molecule: their indices, ascending.
proc ::vmdkit::stubs::_select {id text} {
    variable mols
    set mol [dict get $mols $id]
    set tokens [regexp -all -inline {\(|\)|"[^"]*"|[^\s()]+} $text]
    set pos 0
    if {![llength $tokens] || [catch {_parse_or $mol $tokens pos 0} mask] || $pos != [llength $tokens]} {
        return -code error "atomselect: cannot parse selection text: $text"
    }
    set idx {}
    set i 0
    foreach bit $mask { if {$bit} { lappend idx $i }; incr i }
    return $idx
}

proc ::vmdkit::stubs::_parse_or {mol tokens posv depth} {
    upvar 1 $posv pos
    set mask [_parse_and $mol $tokens pos $depth]
    while {[lindex $tokens $pos] eq "or"} {
        incr pos
        set more [_parse_and $mol $tokens pos $depth]
        set mask [lmap a $mask b $more { expr {$a || $b} }]
    }
    return $mask
}

proc ::vmdkit::stubs::_parse_and {mol tokens posv depth} {
    upvar 1 $posv pos
    set mask [_parse_not $mol $tokens pos $depth]
    while {[lindex $tokens $pos] eq "and"} {
        incr pos
        set more [_parse_not $mol $tokens pos $depth]
        set mask [lmap a $mask b $more { expr {$a && $b} }]
    }
    return $mask
}

proc ::vmdkit::stubs::_parse_not {mol tokens posv depth} {
    upvar 1 $posv pos
    if {[lindex $tokens $pos] eq "not"} {
        incr pos
        return [lmap a [_parse_not $mol $tokens pos $depth] { expr {!$a} }]
    }
    _parse_one $mol $tokens pos $depth
}

# a <op> b, for numbers
proc ::vmdkit::stubs::_compare {a op b} {
    switch -- $op {
        < { return [expr {$a < $b}] }
        <= { return [expr {$a <= $b}] }
        > { return [expr {$a > $b}] }
        >= { return [expr {$a >= $b}] }
        = - == { return [expr {$a == $b}] }
        != { return [expr {$a != $b}] }
    }
    error "no comparison \"$op\""
}

proc ::vmdkit::stubs::_parse_one {mol tokens posv depth} {
    variable macros; variable defaults; variable floats; variable ints
    upvar 1 $posv pos
    set n [llength [dict get $mol atoms]]
    if {$pos >= [llength $tokens]} { error "the text ends too soon" }
    set word [lindex $tokens $pos]
    incr pos
    switch -- $word {
        ( {
            set mask [_parse_or $mol $tokens pos $depth]
            if {[lindex $tokens $pos] ne ")"} { error "a ( is not closed" }
            incr pos
            return $mask
        }
        all { return [lrepeat $n 1] }
        none { return [lrepeat $n 0] }
    }
    if {[dict exists $macros $word]} {
        if {$depth > 20} { error "a macro names itself" }
        set inner [regexp -all -inline {\(|\)|"[^"]*"|[^\s()]+} [dict get $macros $word]]
        set p 0
        set mask [_parse_or $mol $inner p [expr {$depth + 1}]]
        if {$p != [llength $inner]} { error "the macro $word cannot be read" }
        return $mask
    }
    # a keyword and its values (protein, water, backbone and the like are
    # not known: VMD decides them from the structure; a test says what it
    # means: atomselect macro protein {…})
    if {$word ni {index serial x y z} && ![dict exists $defaults $word] && $word ni $floats} { error "unknown word $word" }
    set numeric [expr {$word in $ints || $word in $floats || $word in {mass charge beta occupancy radius}}]
    set frame [dict get $mol frame]
    set have {}
    for {set i 0} {$i < $n} {incr i} { lappend have [_attr $mol $i $word $frame] }
    set next [lindex $tokens $pos]
    if {$next in {< <= > >= = == !=}} {
        set ref [lindex $tokens [expr {$pos + 1}]]
        if {!$numeric || ![string is double -strict $ref]} { error "a comparison needs numbers" }
        incr pos 2
        return [lmap v $have { _compare $v $next $ref }]
    }
    set exact {}; set ranges {}; set patterns {}
    set count 0
    while {$pos < [llength $tokens] && [lindex $tokens $pos] ni {and or not ( )}} {
        set v [lindex $tokens $pos]
        incr pos; incr count
        if {$numeric && [lindex $tokens $pos] eq "to"} {
            set hi [lindex $tokens [expr {$pos + 1}]]
            if {![string is double -strict $v] || ![string is double -strict $hi]} { error "a range needs numbers" }
            lappend ranges $v $hi
            incr pos 2
        } elseif {$numeric} {
            if {![string is double -strict $v]} { error "$word needs numbers" }
            lappend exact $v
        } elseif {[string match {"*"} $v]} {
            # (a quoted value is a pattern for the whole name)
            lappend patterns "^(?:[string range $v 1 end-1])\$"
        } else {
            lappend exact $v
        }
    }
    if {!$count} { error "$word needs a value" }
    set mask {}
    foreach v $have {
        set hit 0
        if {$numeric} {
            foreach e $exact { if {$v == $e} { set hit 1; break } }
            foreach {lo hi} $ranges { if {$v >= $lo && $v <= $hi} { set hit 1; break } }
        } else {
            if {$v in $exact} { set hit 1 }
            foreach p $patterns { if {[regexp -- $p $v]} { set hit 1; break } }
        }
        lappend mask $hit
    }
    return $mask
}

proc ::vmdkit::stubs::_atomselect {args} {
    variable mols; variable top; variable sels; variable selseq; variable macros
    set a0 [lindex $args 0]
    if {$a0 eq "list" && [llength $args] == 1} { return [lsort -dictionary [dict keys $sels]] }
    if {$a0 eq "macro"} {
        switch -- [llength $args] {
            1 { return [dict keys $macros] }
            2 {
                if {![dict exists $macros [lindex $args 1]]} { _err "No macro exists for '[lindex $args 1]'" }
                return [dict get $macros [lindex $args 1]]
            }
            3 { dict set macros [lindex $args 1] [lindex $args 2]; return }
        }
        _err "usage: atomselect macro ?name? ?selection text?"
    }
    if {[llength $args] ni {2 4} || ([llength $args] == 4 && [lindex $args 2] ne "frame")} {
        _err "usage: atomselect <molId> <selection text> ?frame <n>?"
    }
    lassign $args - text - frame
    if {$a0 eq "top" && $top < 0} { _err "There is no 'top' molecule  in atomselect's 'molId'" }
    set id [_molid $a0]
    if {![dict exists $mols $id]} { _err "Cannot find molecule $a0 in atomselect's 'molId'" }
    if {[catch {_select $id $text} idx]} { _err $idx }
    if {[llength $args] == 2} { set frame now }
    if {[catch {_check_frame $id $frame} why]} { _err $why }
    set h atomselect$selseq
    incr selseq
    dict set sels $h [dict create mol $id text $text frame $frame idx $idx global 0]
    interp alias {} ::$h {} ::vmdkit::stubs::_sel $h
    # VMD deletes a selection made in a procedure when the procedure
    # returns: it leaves a variable upproc_var_<name> there and watches it
    # go (T-VMD1). The same is done here.
    if {[uplevel 1 {info level}] > 0} {
        uplevel 1 [list set upproc_var_$h 1]
        uplevel 1 [list trace add variable upproc_var_$h unset [list ::vmdkit::stubs::_gone $h]]
    }
    return $h
}

proc ::vmdkit::stubs::_gone {h args} {
    variable sels
    if {[dict exists $sels $h] && ![dict get $sels $h global]} {
        dict unset sels $h
        catch {rename ::$h {}}
    }
    return
}

# A frame a selection may be at: now, last, or a number inside the molecule.
proc ::vmdkit::stubs::_check_frame {id frame} {
    variable mols
    if {$frame in {now last}} return
    set n [llength [dict get $mols $id frames]]
    # (VMD takes a frame outside the molecule without an error; the stub is stricter)
    if {![string is integer -strict $frame] || $frame < 0 || $frame >= $n} {
        error "the stub's atomselect: frame $frame is outside the molecule's $n frames (VMD would not say so)."
    }
    return
}

# The frame number a selection reads: -1 when the molecule has no frame.
proc ::vmdkit::stubs::_frame_of {mol frame} {
    switch -- $frame {
        now { return [dict get $mol frame] }
        last { return [expr {[llength [dict get $mol frames]] - 1}] }
    }
    return $frame
}

proc ::vmdkit::stubs::_sel {h args} {
    variable sels; variable mols; variable floats; variable per_frame
    if {![dict exists $sels $h]} { _err "invalid command name \"$h\"" }
    set args [lassign $args method]
    set s [dict get $sels $h]
    set id [dict get $s mol]
    set idx [dict get $s idx]
    switch -- $method {
        num { return [llength $idx] }
        list { return $idx }
        text { return [dict get $s text] }
        molid { return $id }
        global { dict set sels $h global 1; return }
        delete {
            dict unset sels $h
            rename ::$h {}
            return
        }
    }
    if {$method ni {frame update get set moveby move writepdb}} { _err "atomselection: improper method: $method" }
    if {![dict exists $mols $id]} { _err "the stub's atomselect: the molecule of $h was deleted." }
    set mol [dict get $mols $id]
    switch -- $method {
        frame {
            if {![llength $args]} { return [dict get $s frame] }
            if {[catch {_check_frame $id [lindex $args 0]} why]} { _err $why }
            dict set sels $h frame [lindex $args 0]
            return
        }
        "update" {
            if {[catch {_select $id [dict get $s text]} idx]} { _err $idx }
            dict set sels $h idx $idx
            return
        }
        get {
            set keys [lindex $args 0]
            set frame [_frame_of $mol [dict get $s frame]]
            set out {}
            foreach i $idx {
                set row {}
                foreach k $keys {
                    if {[catch {_attr $mol $i $k $frame} v]} { _err "$v: in atomsel: get:" }
                    lappend row $v
                }
                if {[llength $keys] == 1} { lappend out [lindex $row 0] } else { lappend out $row }
            }
            return $out
        }
        set {
            lassign $args keys values
            set n [llength $idx]
            if {[llength $values] == $n} {
                set rows $values
            } elseif {[llength $values] == 1} {
                set rows [lrepeat $n [lindex $values 0]]
            } else {
                _err "atomselect set: [llength $values] data items doesn't match $n selected atoms."
            }
            set frame [_frame_of $mol [dict get $s frame]]
            set atoms [dict get $mol atoms]
            set frames [dict get $mol frames]
            foreach i $idx row $rows {
                if {[llength $keys] == 1} { set row [list $row] }
                foreach k $keys v $row {
                    if {$k in $floats} {
                        if {![string is double -strict $v]} { _err "atomsel: set: $k needs a number, not \"$v\"" }
                        set v [expr {double($v)}]
                    }
                    if {$k in {x y z}} {
                        # (with no frame VMD sets nothing and says nothing)
                        if {$frame >= 0} { lset frames $frame $i [lsearch -exact {x y z} $k] $v }
                    } elseif {$k in $per_frame} {
                        # (a frame's, single precision; with no frame VMD sets nothing)
                        if {$frame >= 0} { _uset $id $k $frame $i [_f32 $v] }
                    } elseif {$k ni {index}} {
                        set a [lindex $atoms $i]
                        dict set a $k $v
                        lset atoms $i $a
                    }
                }
            }
            dict set mols $id atoms $atoms
            dict set mols $id frames $frames
            return
        }
        writepdb {
            # (a PDB of the selection at its frame: VMD's columns, not its
            # every detail; nothing changed in the molecule)
            if {[llength $args] != 1} { _err "atomselect: writepdb: give one file" }
            set frame [_frame_of $mol [dict get $s frame]]
            set lines [list "CRYST1    0.000    0.000    0.000  90.00  90.00  90.00 P 1           1"]
            set n 0
            foreach i $idx {
                incr n
                set xyz {0.0 0.0 0.0}
                if {$frame >= 0} { set xyz [lindex [dict get $mol frames] $frame $i] }
                lassign $xyz x y z
                set name [_attr $mol $i name $frame]
                if {[string length $name] < 4} { set name " $name" }
                lappend lines [format "ATOM  %5d %-4s %-3s %1s%4d    %8.3f%8.3f%8.3f%6.2f%6.2f      %-4s" $n $name \
                    [_attr $mol $i resname $frame] [string index [_attr $mol $i chain $frame] 0] [_attr $mol $i resid $frame] \
                    $x $y $z [_attr $mol $i occupancy $frame] [_attr $mol $i beta $frame] [_attr $mol $i segname $frame]]
            }
            lappend lines END
            if {[catch {
                set fh [open [lindex $args 0] w]
                puts $fh [join $lines \n]
                close $fh
            } err]} { _err "atomselect: writepdb: $err" }
            return
        }
        moveby - move {
            set frame [_frame_of $mol [dict get $s frame]]
            if {$frame < 0} return
            set frames [dict get $mol frames]
            set arg [lindex $args 0]
            foreach i $idx {
                lassign [lindex $frames $frame $i] x y z
                if {$method eq "moveby"} {
                    lassign $arg dx dy dz
                    set p [list [expr {$x + $dx}] [expr {$y + $dy}] [expr {$z + $dz}]]
                } else {
                    # (a 4 by 4 matrix, as four rows)
                    set p {}
                    foreach r [lrange $arg 0 2] {
                        lassign $r a b c d
                        lappend p [expr {$a * $x + $b * $y + $c * $z + $d}]
                    }
                }
                lset frames $frame $i $p
            }
            dict set mols $id frames $frames
            return
        }
    }
}

# A per-frame field's value of atom i at a frame set (the frames' lists made
# as long as the molecule's frames, {} for a frame told nothing).
proc ::vmdkit::stubs::_uset {id key frame i v} {
    variable mols
    set nf [llength [dict get $mols $id frames]]
    set na [llength [dict get $mols $id atoms]]
    set vs {}
    if {[dict exists $mols $id user $key]} { set vs [dict get $mols $id user $key] }
    while {[llength $vs] < $nf} { lappend vs {} }
    set row [lindex $vs $frame]
    if {![llength $row]} {
        set mol [dict get $mols $id]
        set row {}
        for {set j 0} {$j < $na} {incr j} {
            set atom [lindex [dict get $mol atoms] $j]
            if {[dict exists $atom $key]} { lappend row [dict get $atom $key] } else { lappend row 0.0 }
        }
    }
    lset row $i $v
    lset vs $frame $row
    dict set mols $id user $key $vs
}

#---------------------------------------------------------------------------
# graphics, color and colorinfo (since 0.9.0)
#---------------------------------------------------------------------------

# A molecule's graphics list: objects numbered from 0, each new one the
# next number, the numbers starting again at 0 after delete all (VMD
# 2.1a1's MoleculeGraphics: deleting one by one does not); a missing id
# deleted, or asked for, says nothing. info gives the call as it was made
# (VMD formats its numbers: the stub does not).
proc ::vmdkit::stubs::_graphics {args} {
    variable mols; variable top; variable shapes
    _record graphics {*}$args
    set args [lassign $args which sub]
    set id [_molid $which]
    if {![dict exists $mols $id]} { _err "graphics: invalid graphics molecule" }
    set g [dict get $mols $id graphics]
    switch -- $sub {
        list { return [lsort -integer [dict keys [dict get $g objs]]] }
        info {
            set n [lindex $args 0]
            if {[dict exists $g objs $n]} { return [dict get $g objs $n] }
            return ""
        }
        exists { return [dict exists $g objs [lindex $args 0]] }
        delete {
            set n [lindex $args 0]
            if {$n eq "all"} {
                dict set g objs [dict create]
                dict set g next 0
            } elseif {[dict exists $g objs $n]} {
                dict unset g objs $n
            }
            dict set mols $id graphics $g
            return
        }
        replace {
            dict set g replace [lindex $args 0]
            dict set mols $id graphics $g
            return
        }
    }
    if {$sub ni $shapes} { _err "graphics: don't understand the command: $sub" }
    set n [dict get $g replace]
    if {$n ne "" && [dict exists $g objs $n]} {
        dict set g replace ""
    } else {
        set n [dict get $g next]
        dict set g next [expr {$n + 1}]
    }
    dict set g objs $n [concat [list $sub] $args]
    dict set mols $id graphics $g
    return $n
}

# color: the colour scale set (method; midpoint, min or max, single
# precision, the other two of them made 0 as VMD 2.1a1 makes them); its
# other subcommands recorded, nothing done.
proc ::vmdkit::stubs::_color {args} {
    variable scale; variable scale_methods
    _record color {*}$args
    if {[lindex $args 0] ne "scale"} return
    lassign $args - what v
    switch -- $what {
        method {
            if {$v ni $scale_methods} { _err "color scale method '$v' not recognized" }
            dict set scale method $v
        }
        midpoint - min - max {
            # (VMD 2.1a1 sets this one and the other two to 0: cmd_color.C,
            # trap T-VMD26; atof of a word that is no number is 0)
            if {![string is double -strict $v]} { set v 0 }
            foreach k {midpoint min max} { dict set scale $k 0.0 }
            dict set scale $what [_f32 $v]
        }
        default { _err "the stub's color scale takes: method, midpoint, min, max." }
    }
    return
}
proc ::vmdkit::stubs::_colorinfo {args} {
    variable scale; variable scale_methods
    if {[lindex $args 0] ne "scale" || [llength $args] != 2} { _err "the stub's colorinfo answers: scale method, midpoint, min, max, methods." }
    set what [lindex $args 1]
    if {$what eq "methods"} { return $scale_methods }
    if {![dict exists $scale $what]} { _err "the stub's colorinfo answers: scale method, midpoint, min, max, methods." }
    dict get $scale $what
}

#---------------------------------------------------------------------------
# measure, animate, and the two commands that only record
#---------------------------------------------------------------------------

# The positions and the weights of a selection: {{{x y z} …} {w …}}.
proc ::vmdkit::stubs::_weighted {h weight} {
    variable sels
    if {![dict exists $sels $h]} { error "invalid command name \"$h\"" }
    set xyz [_sel $h get {x y z}]
    set n [llength $xyz]
    if {$weight eq ""} {
        set w [lrepeat $n 1.0]
    } elseif {[llength $weight] == 1 && ![string is double -strict $weight]} {
        set w [_sel $h get $weight]
    } elseif {[llength $weight] == $n} {
        set w $weight
    } else {
        error "the weights are not one for each atom"
    }
    list $xyz $w
}

proc ::vmdkit::stubs::_measure {args} {
    variable answers
    _record measure {*}$args
    set args [lassign $args sub]
    # (an answer given by the test comes first)
    if {[dict exists $answers [list measure $sub]]} { return [dict get $answers [list measure $sub]] }
    if {$sub ni {center rgyr minmax rmsd sumweights}} {
        _err "the stub does not compute measure $sub; give its answer with: vmdkit stubs answer measure $sub value"
    }
    set sels [list [lindex $args 0]]
    set rest [lrange $args 1 end]
    if {$sub eq "rmsd"} { lappend sels [lindex $args 1]; set rest [lrange $args 2 end] }
    set weight ""
    if {[llength $rest] == 2 && [lindex $rest 0] eq "weight"} {
        set weight [lindex $rest 1]
    } elseif {[llength $rest]} {
        set two ""
        if {$sub eq "rmsd"} { set two " and another" }
        _err "measure $sub: the stub takes a selection$two, then ?weight w?"
    }
    if {[catch {_weighted [lindex $sels 0] $weight} got]} { _err "measure $sub: $got" }
    lassign $got xyz w
    set sum 0.0
    foreach v $w { set sum [expr {$sum + $v}] }
    if {$sub eq "sumweights"} { return $sum }
    if {$sub eq "minmax"} {
        if {![llength $xyz]} { _err "measure minmax: no atoms selected" }
        lassign [lindex $xyz 0] x0 y0 z0
        lassign [lindex $xyz 0] x1 y1 z1
        foreach p $xyz {
            lassign $p x y z
            if {$x < $x0} { set x0 $x }; if {$y < $y0} { set y0 $y }; if {$z < $z0} { set z0 $z }
            if {$x > $x1} { set x1 $x }; if {$y > $y1} { set y1 $y }; if {$z > $z1} { set z1 $z }
        }
        return [list [list $x0 $y0 $z0] [list $x1 $y1 $z1]]
    }
    if {![llength $xyz] || $sum == 0} { _err "measure $sub: bad weight sum, would cause divide by zero" }
    if {$sub eq "rmsd"} {
        if {[catch {_weighted [lindex $sels 1] ""} other]} { _err "measure rmsd: $other" }
        set other [lindex $other 0]
        if {[llength $other] != [llength $xyz]} { _err "measure rmsd: selections must have the same number of atoms" }
        set total 0.0
        foreach p $xyz q $other v $w {
            lassign $p x y z; lassign $q a b c
            set total [expr {$total + $v * (($x - $a) ** 2 + ($y - $b) ** 2 + ($z - $c) ** 2)}]
        }
        return [expr {sqrt($total / $sum)}]
    }
    set cx 0.0; set cy 0.0; set cz 0.0
    foreach p $xyz v $w {
        lassign $p x y z
        set cx [expr {$cx + $v * $x}]; set cy [expr {$cy + $v * $y}]; set cz [expr {$cz + $v * $z}]
    }
    set cx [expr {$cx / $sum}]; set cy [expr {$cy / $sum}]; set cz [expr {$cz / $sum}]
    if {$sub eq "center"} { return [list $cx $cy $cz] }
    # (rgyr)
    set total 0.0
    foreach p $xyz v $w {
        lassign $p x y z
        set total [expr {$total + $v * (($x - $cx) ** 2 + ($y - $cy) ** 2 + ($z - $cz) ** 2)}]
    }
    expr {sqrt($total / $sum)}
}

proc ::vmdkit::stubs::_animate {args} {
    variable mols; variable top
    _record animate {*}$args
    set args [lassign $args sub]
    switch -- $sub {
        goto {
            if {$top < 0} return
            set n [llength [dict get $mols $top frames]]
            set f [lindex $args 0]
            if {$f eq "start"} { set f 0 } elseif {$f eq "end"} { set f [expr {$n - 1}] }
            # (VMD takes a frame outside the molecule without an error; the stub is stricter)
            if {![string is integer -strict $f] || $f < 0 || $f >= $n} { _err "the stub's animate: frame [lindex $args 0] is outside the molecule's $n frames (VMD would not say so)." }
            dict set mols $top frame $f
            # (VMD moves every molecule; the stub, the top one only)
            _fire vmd_frame $top $f
            return
        }
        dup {
            set id [_molid [lindex $args end]]
            if {![dict exists $mols $id]} { _err "animate dup: no molecule exists with id [lindex $args end]" }
            set mol [dict get $mols $id]
            set frames [dict get $mol frames]
            set from [dict get $mol frame]
            if {[llength $args] == 3 && [lindex $args 0] eq "frame"} {
                set from [_frame_of $mol [lindex $args 1]]
            } elseif {[llength $args] != 1} {
                _err "usage: animate dup ?frame f? <molid>"
            }
            set user [dict get $mol user]
            if {[llength $frames]} {
                if {$from < 0 || $from >= [llength $frames]} { _err "the stub's animate: frame $from is outside the molecule's [llength $frames] frames." }
                lappend frames [lindex $frames $from]
                # (the user fields come with the frame, as in VMD)
                dict for {k vs} $user { dict set user $k [lappend vs [lindex $vs $from]] }
            } else {
                # (with no frame to copy, VMD makes one of zeros)
                lappend frames [lrepeat [llength [dict get $mol atoms]] {0.0 0.0 0.0}]
                dict for {k vs} $user { dict set user $k [lappend vs {}] }
            }
            dict set mols $id frames $frames
            dict set mols $id user $user
            # (the new frame is the one shown)
            dict set mols $id frame [expr {[llength $frames] - 1}]
            _fire vmd_frame $id [dict get $mols $id frame]
            return
        }
        delete {
            set id [_molid [lindex $args end]]
            if {![dict exists $mols $id]} { _err "animate delete: no molecule exists with id [lindex $args end]" }
            set frames [dict get $mols $id frames]
            set n [llength $frames]
            set o [dict create beg 0 end [expr {$n - 1}]]
            set words [lrange $args 0 end-1]
            if {$words ne "all"} {
                if {[llength $words] % 2} { _err "usage: animate delete all <molid>, or animate delete beg b end e <molid>" }
                foreach {k v} $words {
                    if {$k ni {beg end} || ![string is integer -strict $v]} { _err "the stub's animate delete takes: all, or beg b end e." }
                    dict set o $k $v
                }
            }
            if {$n && [dict get $o beg] <= [dict get $o end]} {
                set frames [lreplace $frames [dict get $o beg] [dict get $o end]]
                set user [dict get $mols $id user]
                dict for {k vs} $user { dict set user $k [lreplace $vs [dict get $o beg] [dict get $o end]] }
                dict set mols $id user $user
            }
            dict set mols $id frames $frames
            # (the frame shown stays inside the molecule; with no frame left it
            # is -1; VMD says so only when it changed)
            if {[dict get $mols $id frame] >= [llength $frames]} {
                dict set mols $id frame [expr {[llength $frames] - 1}]
                _fire vmd_frame $id [dict get $mols $id frame]
            }
            return
        }
    }
    _err "the stub's animate does goto, dup and delete, not \"$sub\"."
}

proc ::vmdkit::stubs::_install_extension {args} {
    _record vmd_install_extension {*}$args
    return
}

proc ::vmdkit::stubs::_message_box {args} {
    variable answers
    _record tk_messageBox {*}$args
    if {[dict exists $answers tk_messageBox]} { return [dict get $answers tk_messageBox] }
    return ok
}

package provide vmdkit::stubs 1.9.0
