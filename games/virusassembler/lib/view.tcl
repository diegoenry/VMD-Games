# virusassembler::view — where the eye, the cursor and the piece are (pure Tcl).
#
# A turn R is a move (virusassembler::vec) without its shift: what is at x in the
# shell is seen at R (x − focus): right, up, and toward the eye.

package require Tcl 8.6-
package require virusassembler::vec 0.1

namespace eval ::virusassembler::view {
    # where a site's axis points on the screen: 60° off the line of sight, right
    variable AXIS [list [expr {sqrt(3) / 2}] 0.0 0.5]
    variable WIDE [expr {acos(-1) / 3}] ;# how far off its key's direction a site may be
}

# --- the frame of a site ------------------------------------------------------------------------

# {e1 e2 n centre}: e1 toward the neighbour number spin, across the axis n.
proc ::virusassembler::view::frame_of {level site spin} {
    set c [lindex [dict get $level centre] $site]
    set n [lindex [dict get $level normal] $site]
    set nb [lindex [dict get $level nb] $site]
    set to [lindex [dict get $level centre] [lindex $nb [expr {$spin % [llength $nb]}]]]
    set e1 [::virusassembler::vec::unit [::virusassembler::vec::flat [::virusassembler::vec::sub $to $c] $n]]
    list $e1 [::virusassembler::vec::cross $n $e1] $n $c
}

# The move that takes coordinates in a frame to the shell's.
proc ::virusassembler::view::Into {frame} {
    foreach {e1 e2 n c} $frame break
    concat {*}[lmap a $e1 b $e2 d $n t $c {list $a $b $d $t}]
}

# The rigid move that puts a piece, as it was cut, with its first capsomer on site at
# spin; out Å off it along its axis.
proc ::virusassembler::view::carry {level piece site spin {out 0.0}} {
    set first [lindex [dict get $piece from] 0]
    set came [lsearch -integer [lindex [dict get $level nb] $first] [lindex [dict get $piece came] 0]]
    set to [frame_of $level $site $spin]
    lset to 3 [::virusassembler::vec::addscaled [lindex $to 3] [lindex $to 2] $out]
    ::virusassembler::vec::compose [Into $to] [::virusassembler::vec::back [Into [frame_of $level $first $came]]]
}

# --- the eye --------------------------------------------------------------------------------------

# The shortest turn that takes the unit direction a to b.
proc ::virusassembler::view::Bring {a b} {
    set x [::virusassembler::vec::cross $a $b]
    set s [::virusassembler::vec::len $x]
    set c [::virusassembler::vec::dot $a $b]
    if {$s < 1e-9} {
        if {$c > 0} { return $::virusassembler::vec::SAME }
        # (right behind: round by the up direction)
        return [::virusassembler::vec::turning {0.0 1.0 0.0} [expr {acos(-1)}]]
    }
    ::virusassembler::vec::turning [::virusassembler::vec::mul $x [expr {1.0 / $s}]] [expr {atan2($s, $c)}]
}

# The turn nearest to R that shows a site as it is always seen. Where part of the
# shell is built already, it is turned about the site's axis so that this body lies
# behind the site, and does not stand before it.
proc ::virusassembler::view::turned {R level site} {
    variable AXIS
    set now [::virusassembler::vec::unit [::virusassembler::vec::moved $R [lindex [dict get $level normal] $site]]]
    set R [::virusassembler::vec::compose [Bring $now $AXIS] $R]
    if {![llength [dict get $level body]]} { return $R }
    set sum {0.0 0.0 0.0}
    foreach c [dict get $level body] { set sum [::virusassembler::vec::add $sum [lindex [dict get $level centre] $c]] }
    set middle [::virusassembler::vec::mul $sum [expr {1.0 / [llength [dict get $level body]]}]]
    set d [::virusassembler::vec::unit [::virusassembler::vec::sub $middle [lindex [dict get $level centre] $site]]]
    set d [::virusassembler::vec::flat [::virusassembler::vec::moved $R $d] $AXIS]
    # (right under the site, no turn about its axis changes anything)
    if {[::virusassembler::vec::len $d] < 0.05} { return $R }
    set away [::virusassembler::vec::unit [::virusassembler::vec::flat {0.0 0.0 -1.0} $AXIS]]
    ::virusassembler::vec::compose [Bring [::virusassembler::vec::unit $d] $away] $R
}

# The share u of the way from turn A to turn B.
proc ::virusassembler::view::between {A B u} {
    foreach {axis angle} [::virusassembler::vec::turn_of [::virusassembler::vec::compose $B [::virusassembler::vec::back $A]]] break
    ::virusassembler::vec::compose [::virusassembler::vec::turning $axis [expr {$u * $angle}]] $A
}

# The point the view of a site turns about: under it, as deep as the level says.
proc ::virusassembler::view::pivot {level site} {
    ::virusassembler::vec::addscaled [lindex [dict get $level centre] $site] [lindex [dict get $level normal] $site] [expr {-[dict get $level depth]}]
}

# VMD's matrices {center rotate scale global}: the turn about the point looked at, the
# scale, and where on the screen that point is.
proc ::virusassembler::view::matrices {R focus scale shift} {
    foreach {x y z} $focus break
    foreach {a b c - d e f - g h i -} $R break
    foreach {u v w} $shift break
    list [list [list 1 0 0 [expr {-$x}]] [list 0 1 0 [expr {-$y}]] [list 0 0 1 [expr {-$z}]] {0 0 0 1}] \
        [list [list $a $b $c 0] [list $d $e $f 0] [list $g $h $i 0] {0 0 0 1}] \
        [list [list $scale 0 0 0] [list 0 $scale 0 0] [list 0 0 $scale 0] {0 0 0 1}] \
        [list [list 1 0 0 $u] [list 0 1 0 $v] [list 0 0 1 $w] {0 0 0 1}]
}

# --- the cursor -------------------------------------------------------------------------------------

# The site a key goes to from site: of sites, the nearest that lies that way over the
# surface as the screen shows it, nearer its direction counting; when none does, the
# next of sites in their order, so that the keys reach them all.
proc ::virusassembler::view::step {level sites site R key} {
    variable WIDE
    set centres [dict get $level centre]
    set c [lindex $centres $site]
    set n [lindex [dict get $level normal] $site]
    # the screen's up, laid on the surface there
    set up [::virusassembler::vec::unit [::virusassembler::vec::flat [::virusassembler::vec::moved [::virusassembler::vec::back $R] {0.0 1.0 0.0}] $n]]
    set right [::virusassembler::vec::cross $up $n]
    switch -- $key {
        up { set want $up }
        down { set want [::virusassembler::vec::mul $up -1] }
        right { set want $right }
        left { set want [::virusassembler::vec::mul $right -1] }
        default { return -code error -errorcode {VIRUSASSEMBLER VALUE} "no direction \"$key\": left, right, up or down" }
    }
    set best ""; set least Inf
    foreach s $sites {
        if {$s == $site} { continue }
        set d [::virusassembler::vec::sub [lindex $centres $s] $c]
        set f [::virusassembler::vec::unit [::virusassembler::vec::flat $d $n]]
        set off [expr {acos(max(-1.0, min(1.0, [::virusassembler::vec::dot $f $want])))}]
        if {$off > $WIDE} { continue }
        set cost [expr {[::virusassembler::vec::len $d] * (1 + $off / $WIDE)}]
        if {$cost < $least} { set least $cost; set best $s }
    }
    if {$best ne ""} { return $best }
    set sites [lsort -integer $sites]
    foreach s $sites { if {$s > $site} { return $s } }
    if {[llength $sites]} { return [lindex $sites 0] }
    return $site
}

# The spin at site to (a ring of ring) that keeps the piece turned as it is at site.
# (From one ring of five to the next two spins are equally near: the one to the left
# is taken toward a higher number, to the right toward a lower, so that going there
# and back changes nothing.)
proc ::virusassembler::view::kept_spin {level site spin to ring} {
    foreach {e1 - n} [frame_of $level $site $spin] break
    set m [lindex [dict get $level normal] $to]
    set there [::virusassembler::vec::moved [Bring $n $m] $e1]
    set aside [::virusassembler::vec::cross $m $there]
    if {$to < $site} { set aside [::virusassembler::vec::mul $aside -1] }
    set there [::virusassembler::vec::addscaled $there $aside 0.01]
    set best 0; set most -2
    for {set k 0} {$k < $ring} {incr k} {
        set d [::virusassembler::vec::dot $there [lindex [frame_of $level $to $k] 0]]
        if {$d > $most} { set most $d; set best $k }
    }
    return $best
}

package provide virusassembler::view 0.1.0
