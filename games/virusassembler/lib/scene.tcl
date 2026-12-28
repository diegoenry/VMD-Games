# virusassembler::scene — the shell, the piece and the frame, in molecules of the
# game's own. The user's molecules are hidden while it is open, and shown again
# exactly as they were.
#
#   shell   the α carbons of every capsomer to be built, a hidden surface for each,
#           shown when it is docked; what is built already, one surface
#   weak    the same again in yellow, for what trembles or falls: moved as one, by
#           its view
#   piece   four places for the capsomers in hand
#   frame   the outlines of the empty sites, and the cursor's
#   loose   the protein waiting: rings of beads, behind the shell and round it
#
# A surface once made is shown and hidden in a millisecond or two; that is why they
# are all made at the beginning. Nothing is drawn again to move: each molecule has a
# view of its own, and all of them follow the shell's, which the mouse may turn.
# (A molecule made or loaded resets the view of all the others: they are kept and put
# back round the game's own, and Disturbed says when the user loaded one.)

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require virusassembler::vec 0.1
package require virusassembler::level 0.1
package require virusassembler::view 0.1
package require virusassembler::game 0.1

namespace eval ::virusassembler::scene {
    variable HOST VirusAssembler
    variable SURFACE {QuickSurf 2.6 1.1 2.2 0}     ;# one capsomer
    variable COARSE {QuickSurf 4.0 1.0 4.0 0}      ;# a whole body
    variable MATERIAL AOChalky
    # colour numbers lent by virusassembler::look: five, six, and the piece's
    variable FIVE 17
    variable SIX 18
    variable FIVE_LIGHT 19
    variable SIX_LIGHT 20
    variable YELLOW 4
    variable SLOTS 4
    variable SHIFT {-0.22 0.0 0.0}                 ;# the shell a little left: the piece hangs right
    variable FILL 1.2                              ;# the shell's radius on the screen, VMD's units,
    variable WIDE 1.3                              ;# in a window at least so wide for its height

    variable Level ""
    variable Points {}          ;# for each capsomer its α carbons ({} for the body's)
    variable Shown [dict create]  ;# capsomer → shell or weak, when shown
    variable Place {}           ;# capsomer → its representation's number
    variable Slots {}           ;# the capsomers drawn in the piece's places
    variable Carried ""         ;# the piece's move, "" when it is at its place
    variable Axis {0.0 0.0 1.0} ;# the axis it hangs off along
    variable Beads -1
    variable Theirs [dict create] ;# the user's molecules: drawn or not
    variable Views {}
    variable Top -1
    variable Listening ""
    variable Disturbed 0       ;# 1: a molecule of the user's came, and VMD turned everything
    variable Mol [dict create] ;# what → its molecule ("": none), as the kit last said
}

# The game's molecule for a part (shell, weak, …, hud, hudlive), "" when it is not
# there. (Asked a dozen times a step. The kit's answer is kept: a molecule is given
# again as long as VMD still has it, since a number is never given to another one;
# none, until Molecule makes one.)
proc ::virusassembler::scene::mol_of {what} {
    variable HOST
    variable Mol
    if {[dict exists $Mol $what]} {
        set m [dict get $Mol $what]
        if {$m eq "" || $m in [molinfo list]} { return $m }
    }
    set m [vmdkit vmd owned virusassembler/$what -host $HOST]
    dict set Mol $what $m
    return $m
}
proc ::virusassembler::scene::mols {} {
    lmap what {shell weak piece frame loose} { set m [mol_of $what]; if {$m eq ""} { continue }; set m }
}
proc ::virusassembler::scene::is_open {} { variable Level; expr {$Level ne ""} }

# A molecule of the game's own, with so many atoms, at the origin.
proc ::virusassembler::scene::Molecule {what title {atoms 0}} {
    variable HOST
    set top [molinfo top]
    set kept [vmdkit vmd views [molinfo list]]
    if {$atoms} {
        set m [mol new atoms $atoms]
        animate dup $m
        mol delrep 0 $m
    } else {
        set m [mol new]
    }
    if {$top >= 0} { mol top $top }
    vmdkit vmd set_views $kept
    vmdkit vmd own virusassembler/$what $m -host $HOST
    variable Mol
    dict set Mol $what $m
    mol rename $m $title
    if {$atoms} {
        vmdkit vmd scope {
            set all [vmdkit vmd sel $m all]
            $all set name CA
            $all set radius 2.0
        }
    }
    return $m
}

proc ::virusassembler::scene::Coordinates {m text points} {
    vmdkit vmd scope { [vmdkit vmd sel $m $text] set {x y z} $points }
}

proc ::virusassembler::scene::Surface {m style color text} {
    variable MATERIAL
    mol color ColorID $color
    mol representation {*}$style
    mol selection $text
    mol material $MATERIAL
    mol addrep $m
}

# --- opening and shutting -------------------------------------------------------------------------

proc ::virusassembler::scene::open_level {level {progress ""}} {
    variable HOST
    variable Level
    variable Points
    variable Shown
    variable Place
    variable Slots
    variable Beads
    variable Theirs
    variable Views
    variable Top
    variable Listening
    variable SURFACE
    variable COARSE
    variable FIVE
    variable SIX
    variable FIVE_LIGHT
    variable SIX_LIGHT
    variable YELLOW
    variable SLOTS
    shut
    set Top [molinfo top]
    set Views [vmdkit vmd views [molinfo list]]
    set Theirs [dict create]
    foreach m [molinfo list] { dict set Theirs $m [molinfo $m get drawn] }
    if {[catch {
        foreach m [dict keys $Theirs] { molinfo $m set drawn 0 }
        set Level $level
        set ring [dict get $level ring]
        set open [dict get $level open]; set body [dict get $level body]
        set all [expr {[dict get $level n] + 2 * [llength $open]}]
        set done 0
        set Points [lrepeat [dict get $level n] {}]
        set at 0; set spans {}; set xyz {}; set most 0
        foreach c [concat $open $body] {
            set pts [::virusassembler::level::points $level $c]
            lset Points $c $pts
            lappend xyz $pts
            set k [llength $pts]
            lappend spans [list $at [expr {$at + $k - 1}]]
            incr at $k
            set most [expr {max($most, $k)}]
            vmdkit tick $progress [incr done] $all
        }
        # (the body's α carbons are only drawn: one set is enough)
        foreach c $body { lset Points $c {} }
        set xyz [concat {*}$xyz]
        set Place [dict create]; set Shown [dict create]
        set first [lindex $spans [llength $open] 0]
        if {$first eq ""} { set first $at }
        foreach {what atoms} [list shell $at weak $first] {
            set m [Molecule $what "Virus Assembler $what" $atoms]
            Coordinates $m all [lrange $xyz 0 [expr {$atoms - 1}]]
            set i 0
            foreach c $open span [lrange $spans 0 [expr {[llength $open] - 1}]] {
                set color [lindex [list $SIX $FIVE] [expr {[lindex $ring $c] == 5}]]
                if {$what eq "weak"} { set color $YELLOW }
                Surface $m $SURFACE $color "index [lindex $span 0] to [lindex $span 1]"
                mol showrep $m $i 0
                dict set Place $c $i
                incr i
                vmdkit tick $progress [incr done] $all
            }
            if {$what eq "shell" && [llength $body]} { Surface $m $COARSE 6 "index $first to [expr {$at - 1}]" }
        }
        set m [Molecule piece "Virus Assembler piece" [expr {$SLOTS * $most}]]
        for {set i 0} {$i < $SLOTS} {incr i} {
            Surface $m $SURFACE $SIX_LIGHT "index [expr {$i * $most}] to [expr {($i + 1) * $most - 1}]"
            mol showrep $m $i 0
        }
        set Slots {}
        variable Disturbed 0
        # (for its second state, worked out later: made now, while nothing is in its place)
        if {[dict exists $level then]} {
            set n 0
            foreach c [dict get $level chains] { foreach x $c { incr n [llength [lindex [dict get $level then from] [lindex $x 0]]] } }
            molinfo [Molecule mature "Virus Assembler grown up" $n] set drawn 0
        }
        Molecule frame "Virus Assembler frame"
        Molecule loose "Virus Assembler loose protein"
        set Beads -1
        if {$Listening eq ""} { set Listening [vmdkit vmd listen ::virusassembler::scene::Heard] }
    } err opts]} {
        catch {shut}
        return -options $opts $err
    }
    return ""
}

# The game's molecules gone, the user's as they were.
proc ::virusassembler::scene::shut {} {
    variable HOST
    variable Level
    variable Points
    variable Shown
    variable Theirs
    variable Views
    variable Top
    variable Listening
    variable Mol
    if {$Listening ne ""} { vmdkit vmd unlisten $Listening; set Listening "" }
    foreach m [mols] { graphics $m delete all }
    vmdkit vmd erase -host $HOST
    vmdkit vmd remove_owned -host $HOST
    set Mol [dict create]
    set loaded [molinfo list]
    dict for {m drawn} $Theirs { if {$m in $loaded} { molinfo $m set drawn $drawn } }
    # (one loaded meanwhile, as the user's others are seen)
    if {[dict size $Views]} {
        set like [lindex [dict values $Views] 0]
        if {[dict exists $Views $Top]} { set like [dict get $Views $Top] }
        foreach m [dict keys $Theirs] { if {![dict exists $Views $m]} { dict set Views $m $like } }
    }
    vmdkit vmd set_views $Views
    if {$Top >= 0 && $Top in $loaded} { mol top $Top }
    set Theirs [dict create]; set Views {}; set Top -1
    set Level ""; set Points {}; set Shown [dict create]
    return ""
}

# A molecule loaded meanwhile is the user's: hidden, and shown at the end.
proc ::virusassembler::scene::Heard {what} {
    variable HOST
    variable Theirs
    variable Disturbed
    if {![is_open]} { return }
    set ours [dict values [vmdkit vmd owned_all -host $HOST]]
    foreach m [molinfo list] {
        if {$m in $ours || [dict exists $Theirs $m]} { continue }
        dict set Theirs $m [molinfo $m get drawn]
        molinfo $m set drawn 0
        set Disturbed 1
    }
}

# --- what is built ----------------------------------------------------------------------------------

# Capsomers shown in a molecule (shell or weak), or in neither ("").
proc ::virusassembler::scene::put {capsomers where} {
    variable Shown
    variable Place
    foreach c $capsomers {
        set now ""
        if {[dict exists $Shown $c]} { set now [dict get $Shown $c] }
        if {$now eq $where} { continue }
        if {$now ne ""} { mol showrep [mol_of $now] [dict get $Place $c] 0 }
        if {$where eq ""} { dict unset Shown $c; continue }
        mol showrep [mol_of $where] [dict get $Place $c] 1
        dict set Shown $c $where
    }
}

# Everything as a game has it.
proc ::virusassembler::scene::sync {g} {
    variable Level
    set weak {}
    foreach id [dict keys [dict get $g weak]] { lappend weak {*}[dict get $g pieces $id] }
    set shell [dict get $g shell]
    set to [dict create "" {} shell {} weak {}]
    foreach c [dict get $Level open] {
        set where ""
        if {$c in $weak} { set where weak } elseif {[dict exists $shell $c]} { set where shell }
        dict lappend to $where $c
    }
    dict for {where cs} $to { put $cs $where }
    Frame [dict get $g free]
    set loose 0
    if {[dict get $g mode] eq "clock" && [dict get $g over] eq ""} { set loose [::virusassembler::game::loose $g] }
    loose $loose
}

# The outlines of the empty sites, each side once.
proc ::virusassembler::scene::Frame {free} {
    variable HOST
    variable Level
    set items [list {materials off} {color gray}]
    set done [dict create]
    foreach c [dict keys $free] {
        set corners [lindex [dict get $Level outline] $c]
        set nb [lindex [dict get $Level nb] $c]
        # (the side toward neighbour k runs from corner k − 1 to corner k)
        foreach a [concat [lrange $corners end end] [lrange $corners 0 end-1]] b $corners d $nb {
            set key [lsort -integer [list $c $d]]
            if {[dict exists $done $key]} { continue }
            dict set done $key 1
            lappend items [list line $a $b width 2]
        }
    }
    vmdkit vmd overlay [mol_of frame] frame $items -host $HOST
}

# --- the piece in hand ------------------------------------------------------------------------------

# The piece drawn for the cursor at site and spin: where it fits, that place's own
# capsomers; where it does not, the piece as it was cut, to be carried there.
proc ::virusassembler::scene::piece {g site spin} {
    variable Level
    variable Points
    variable Slots
    variable Carried
    variable Axis
    variable SLOTS
    variable FIVE_LIGHT
    variable SIX_LIGHT
    set m [mol_of piece]
    set here [::virusassembler::game::here $g $site $spin]
    set Axis [lindex [dict get $Level normal] $site]
    if {[dict get $here fits]} {
        set from [dict get $here sites]
        set Carried ""
    } else {
        set from [dict get $g piece from]
        set Carried [::virusassembler::view::carry $Level [dict get $g piece] $site $spin]
    }
    if {$from eq $Slots} { return }
    set most [expr {[molinfo $m get numatoms] / $SLOTS}]
    for {set i 0} {$i < $SLOTS} {incr i} {
        set c [lindex $from $i]
        if {$c eq [lindex $Slots $i]} { continue }
        if {$c eq ""} { mol showrep $m $i 0; continue }
        set pts [lindex $Points $c]
        set text "index [expr {$i * $most}] to [expr {$i * $most + [llength $pts] - 1}]"
        Coordinates $m $text $pts
        mol modselect $i $m $text
        mol modcolor $i $m ColorID [lindex [list $SIX_LIGHT $FIVE_LIGHT] [expr {[lindex [dict get $Level ring] $c] == 5}]]
        mol showrep $m $i 1
    }
    set Slots $from
}

# No piece in hand.
proc ::virusassembler::scene::no_piece {} {
    variable Slots
    variable SLOTS
    set m [mol_of piece]
    for {set i 0} {$i < $SLOTS} {incr i} { mol showrep $m $i 0 }
    set Slots {}
}

# The outline of the place under the cursor: green when the piece would hold there,
# yellow when it would tremble, red round the site alone when it does not fit. With ""
# for the game, none.
proc ::virusassembler::scene::cursor {g site spin} {
    variable HOST
    variable Level
    set f [mol_of frame]
    if {$g eq ""} { vmdkit vmd erase cursor -mol $f -host $HOST; return }
    set here [::virusassembler::game::here $g $site $spin]
    set sites [dict get $here sites]
    set color green
    if {![dict get $here fits]} {
        set color red
        set sites [list $site]
    } elseif {![dict get $here holds]} {
        set color yellow
    }
    set thick [expr {0.03 * [dict get $Level spacing]}]
    set items [list {material Opaque} [list color $color]]
    foreach c $sites {
        set corners [lindex [dict get $Level outline] $c]
        foreach a [concat [lrange $corners end end] [lrange $corners 0 end-1]] b $corners {
            lappend items [list cylinder $a $b radius $thick resolution 12] [list sphere $b radius $thick resolution 12]
        }
    }
    vmdkit vmd overlay $f cursor $items -host $HOST
}

# --- the loose protein --------------------------------------------------------------------------------

# So many capsomers drifting: rings of beads in a wide wheel round the line of sight,
# behind the shell, so that they never come between it and the eye.
proc ::virusassembler::scene::loose {n} {
    variable HOST
    variable Level
    variable Beads
    variable FIVE
    variable SIX
    set n [expr {int($n + 1e-6)}]
    if {$n == $Beads} { return }
    set Beads $n
    set m [mol_of loose]
    if {!$n} { vmdkit vmd erase loose -mol $m -host $HOST; return }
    set away [expr {[dict get $Level depth] + 1.6 * [dict get $Level spacing]}]
    set size [expr {0.2 * [dict get $Level spacing]}]
    set items [list {material Opaque}]
    for {set i 0} {$i < $n} {incr i} {
        # (the first ones stay where they are when more come)
        set a [expr {2.3999632 * $i}]
        set r [expr {1.0 + 0.5 * fmod($i * 0.6180339887, 1.0)}]
        set at [::virusassembler::vec::mul [list [expr {$r * cos($a)}] [expr {$r * sin($a)}] [expr {-0.3 - 0.5 * fmod($i * 0.7548776662, 1.0)}]] $away]
        set out [::virusassembler::vec::unit [list [expr {cos(5.1 * $i)}] [expr {sin(5.1 * $i)}] 1.2]]
        set e1 [::virusassembler::vec::unit [::virusassembler::vec::flat {0.36 0.48 0.8} $out]]
        set e2 [::virusassembler::vec::cross $out $e1]
        set beads [lindex {6 5 6 6} [expr {$i % 4}]]
        lappend items [list color [lindex [list $SIX $FIVE] [expr {$beads == 5}]]]
        for {set k 0} {$k < $beads} {incr k} {
            set t [expr {2 * acos(-1) * $k / $beads}]
            set p [::virusassembler::vec::addscaled [::virusassembler::vec::addscaled $at $e1 [expr {$size * cos($t)}]] $e2 [expr {$size * sin($t)}]]
            lappend items [list sphere $p radius [expr {0.62 * $size}] resolution 12]
        }
    }
    vmdkit vmd overlay $m loose $items -host $HOST
}

# --- the eye --------------------------------------------------------------------------------------------

# The scale that shows the shell whole, smaller in a narrow window.
proc ::virusassembler::scene::full_scale {} {
    variable FILL
    variable WIDE
    variable Level
    lassign [display get size] w h
    set narrow 1.0
    if {$w > 0 && $h > 0} { set narrow [expr {min(1.0, $w / double($h) / $WIDE)}] }
    expr {$FILL * $narrow / ([dict get $Level depth] + [dict get $Level spacing])}
}

# The shell seen with a turn, about a point.
proc ::virusassembler::scene::look_from {R pivot {scale ""} {shift ""}} {
    variable SHIFT
    if {$scale eq ""} { set scale [full_scale] }
    if {$shift eq ""} { set shift $SHIFT }
    vmdkit vmd set_views [dict create [mol_of shell] [::virusassembler::view::matrices $R $pivot $scale $shift]]
}

# How the shell is seen now, whoever turned it last: {turn pivot scale shift}.
proc ::virusassembler::scene::seen {} {
    set m [mol_of shell]
    foreach {c r s g} [dict get [vmdkit vmd views [list $m]] $m] break
    list [concat [lrange [lindex $r 0] 0 2] 0.0 [lrange [lindex $r 1] 0 2] 0.0 [lrange [lindex $r 2] 0 2] 0.0] \
        [lmap row [lrange $c 0 2] {expr {-[lindex $row 3]}}] [lindex $s 0 0] [lmap row [lrange $g 0 2] {lindex $row 3}]
}

# The shell turned about the screen's upright, by so many radians.
proc ::virusassembler::scene::spin {angle} {
    foreach {R pivot scale shift} [seen] break
    look_from [::virusassembler::vec::compose [::virusassembler::vec::turning {0.0 1.0 0.0} $angle] $R] $pivot $scale $shift
}

# A view of the whole closed shell, above the card: {scale shift}.
proc ::virusassembler::scene::whole {} {
    variable Level
    set far 0.0
    foreach c [dict get $Level centre] { set far [expr {max($far, [::virusassembler::vec::len $c])}] }
    set far [expr {$far + [dict get $Level spacing]}]
    # (it may grow)
    if {[dict exists $Level then]} { set far [expr {1.25 * $far}] }
    list [expr {0.76 * [full_scale] * ([dict get $Level depth] + [dict get $Level spacing]) / $far}] {0.0 0.34 0.0}
}

# Everything else seen with the shell: the piece held -out Å off its place; what
# trembles turned by -shake radians, what falls -fly of its way out; the loose
# protein turned by -drift radians.
proc ::virusassembler::scene::follow {args} {
    variable Level
    variable Carried
    variable Slots
    variable Axis
    set o [dict merge {-out 0.0 -shake 0.0 -fly 0.0 -drift 0.0} $args]
    foreach {R pivot scale shift} [seen] break
    set same [::virusassembler::view::matrices $R $pivot $scale $shift]
    set views [dict create [mol_of frame] $same]
    set mature [mol_of mature]
    if {$mature ne ""} { dict set views $mature $same }
    set T [::virusassembler::vec::compose $R [::virusassembler::vec::turning {0.0 0.6 0.8} [dict get $o -shake]]]
    dict set views [mol_of weak] [::virusassembler::view::matrices $T $pivot [expr {$scale * (1 + [dict get $o -fly])}] $shift]
    dict set views [mol_of loose] [::virusassembler::view::matrices [::virusassembler::vec::turning {0.0 0.0 1.0} [dict get $o -drift]] {0.0 0.0 0.0} $scale $shift]
    if {[llength $Slots]} {
        set off [::virusassembler::vec::mul $Axis [dict get $o -out]]
        if {$Carried eq ""} {
            set M $::virusassembler::vec::SAME
        } else {
            set M $Carried
        }
        foreach k {3 7 11} v $off { lset M $k [expr {[lindex $M $k] + $v}] }
        # (a point of the piece goes by M into the shell's space, then as the shell's)
        set turn [lreplace [lreplace [lreplace $M 3 3 0.0] 7 7 0.0] 11 11 0.0]
        dict set views [mol_of piece] [::virusassembler::view::matrices [::virusassembler::vec::compose $R $turn] \
            [::virusassembler::vec::moved [::virusassembler::vec::back $M] $pivot] $scale $shift]
    }
    vmdkit vmd set_views $views
}

# The shell out of sight (the clock paused), or in sight again.
proc ::virusassembler::scene::hide_shell {on} {
    foreach what {shell weak piece frame} { molinfo [mol_of $what] set drawn [expr {!$on}] }
}

package provide virusassembler::scene 0.1.0
