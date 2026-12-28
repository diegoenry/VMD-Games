# kinesinrun::course — the six circuits: what stands on the track, and the way the track
# goes through space (pure Tcl).
#
# A circuit is four legs of a microtubule, a tube of 13 lanes (protofilaments). A place on
# it is a metre d along the middle of the tube, a lane (0 at the top, one more to the
# right, 13 the top again) and a height over the surface. Lanes go on past 12 and below 0,
# so that a turn always goes the way it was asked for; delta says the shorter way.
#
# The courses are those of the first Kinesin Run 3D, held to it by tests/fixtures. The
# motors and what they carry come from transport studies (docs/facts.md); the loops, gaps
# and obstacles are arcade.

package require Tcl 8.6-

namespace eval ::kinesinrun::course {
    variable RADIUS 4.33       ;# from the middle of the tube to the surface
    variable LANES 13
    variable HAZARDS {block wall gap mine breach sweep arch}
    variable NAMES {"KIF1A Delivery" "KIF17 Delivery" "KIF5B Delivery" "Vesicle Slalom" "Dendrite Coils" "Crista Crossfire"}
    # motor payload destination source, by circuit modulo 3
    variable CARGO {
        {KIF1A synaptophysin {presynaptic terminal} {PMID 7539720}}
        {KIF17 GluN2B {distal dendrite} PMC6742138}
        {KIF5B mitochondrion {distal axon} PMC3849626}
    }
    # what is told after a delivery: a fact about the motor, and where it is from
    # (docs/facts.md has the words of each source)
    variable FACTS {
        {{In 1995 KIF1A was the fastest motor of its kind yet measured: 1.2 micrometres a second. The organelles it moved held synaptophysin.} {Cell 1995, PMID 7539720}}
        {{In living neurons KIF17 moves along dendrites at 0.76 micrometres a second on average, and takes GluN2B, a part of NMDA receptors, with it.} {J Neurosci 2003, PMID 12514209}}
        {{KIF5B holds mitochondria through an adaptor, syntabulin. Without the adaptor, synapses tire sooner when their neuron fires fast.} {J Neurosci 2009, PMID 19828815}}
        {{Most mice born without KIF1A die within a day. Far fewer vesicles are found at their synapses.} {J Cell Biol 1998, PMID 9548721}}
        {{Mice given extra KIF17 did better in tests of learning and memory, and made more GluN2B.} {PNAS 2002, PMID 12391294}}
        {{Synapses short of the mitochondria that KIF5B brings can be rescued: neurons given ATP directly worked again.} {J Neurosci 2009, PMID 19828815}}
    }
    variable GOAL {16 24 32 32 36 40}
    variable SPEED {6.0 7.4 8.8 9.2 9.6 10.0}
    variable SPAN {140.0 184.0 236.0 260.0 288.0 300.0}
    # one leg of each circuit: an object, its lane and whether it is raised
    variable ROUTES {
        {gold 0 0 shield -1 0 block -1 0 gold 0 1 wall 0 0 magnet 1 0 atp 0 0 mine 0 0 gap 0 0 gold 1 0 spring 0 0 breach 0 0 gold 0 0}
        {gold 1 0 block 1 0 gold 2 0 spring 3 0 wall 3 0 gold 5 1 shield 6 0 gap 0 0 gold 7 0 magnet 8 0 atp 9 0 mine 9 0 gold 10 0 breach 0 0 gold 11 0 wall 11 0 gold 12 0}
        {gold -1 0 shield -2 0 block -2 0 gold -3 1 gap 0 0 magnet -5 0 atp -6 0 mine -6 0 wall -6 0 gold -8 1 spring -9 0 breach 0 0 gold -10 0 mine -10 0 gold -11 0 shield -12 0 wall -12 0 gold -14 1 breach 0 0 gold -15 0}
        {gold 0 0 shield 1 0 sweep 1 0 gold -1 0 wall -1 0 spring 0 0 gold 1 1 arch 1 0 boots 0 0 breach 0 0 atp -1 0 sweep -1 0 gold 1 0 magnet 2 0 mine 2 0 gold 0 0 gap 0 0 gold -1 0 sweep -1 0 atp 1 0 breach 0 0 gold 0 0}
        {shield 0 0 gold 1 0 arch 1 0 mine 1 0 gold 2 0 spring 3 0 wall 3 0 gold 4 1 arch 4 0 atp 5 0 sweep 5 0 boots 7 0 breach 0 0 magnet 8 0 gold 9 1 gap 0 0 gold 10 0 arch 10 0 mine 10 0 shield 11 0 wall 11 0 atp 12 0 breach 0 0 gold 13 0}
        {shield 0 0 atp -1 0 sweep -1 0 gold -3 0 arch -3 0 boots -4 0 breach 0 0 spring -5 0 gap 0 0 arch -5 0 mine -5 0 gold -6 1 magnet -7 0 wall -7 0 gold -8 0 sweep -8 0 arch -9 0 gold -10 0 breach 0 0 atp -11 0 mine -11 0 gold -12 1 arch -12 0 shield -13 0 sweep -13 0 gold -15 0}
    }
    # the shape of each leg of the last three circuits
    variable SHAPES {{slalom loop slalom loop} {coil coil coil coil} {loop eight eight eight}}
}

proc ::kinesinrun::course::names {} { variable NAMES; return $NAMES }
# The fact of circuit n: {text source}.
proc ::kinesinrun::course::fact {n} { variable FACTS; lindex $FACTS $n }

# Circuit n, 0 to 5: {n name motor payload destination source goal speed span length
# events pickups}, an event {metre kind lane high}, in the order they are met.
proc ::kinesinrun::course::circuit {n} {
    foreach v {NAMES CARGO GOAL SPEED SPAN} { variable $v }
    if {![string is integer -strict $n] || $n < 0 || $n >= [llength $NAMES]} {
        return -code error -errorcode {KINESINRUN VALUE} "there is no circuit $n: 0 to [expr {[llength $NAMES] - 1}]"
    }
    foreach {motor payload destination source} [lindex $CARGO [expr {$n % 3}]] break
    set speed [lindex $SPEED $n]
    set span [lindex $SPAN $n]
    set events [Events $n $speed $span]
    dict create n $n name [lindex $NAMES $n] motor $motor payload $payload destination $destination source $source \
        goal [lindex $GOAL $n] speed $speed span $span length [expr {4 * $span}] events $events \
        pickups [llength [lsearch -all -not -regexp [lmap e $events {lindex $e 1}] ^([join $::kinesinrun::course::HAZARDS |])$]]
}

# The four legs: the same objects in another order of sides, changed a little each time.
proc ::kinesinrun::course::Events {n speed span} {
    variable ROUTES
    set events {}
    set offset 0
    for {set leg 0} {$leg < 4} {incr leg} {
        set side [lindex {1 -1 -1 1} $leg]
        set d [expr {8 + $leg * $span}]
        set j 0
        foreach {kind lane high} [lindex $ROUTES $n] {
            set lane [expr {$offset + $side * $lane}]
            switch $leg {
                1 { if {$kind in {block mine}} { set kind [dict get {block mine mine block} $kind] } }
                2 { if {$kind in {spring magnet}} { set kind [dict get {spring magnet magnet spring} $kind] } }
                3 { if {$kind eq "block"} { set kind wall } }
            }
            if {$kind eq "gold" && $leg > 0 && $j % 2} { set high [expr {!$high}] }
            if {$kind eq "gold" && $n < 3 && $leg == 1 && $j == 0} { set kind boots; set high 0 }
            if {$kind eq "breach"} { set d [expr {$d + 0.8 * $speed}] }
            lappend events [list $d $kind $lane $high]
            set d [expr {$d + ($kind eq "breach" ? 2.1 * $speed : 9.6)}]
            incr j
        }
        set offset [expr {$lane + $side}]
    }
    return $events
}

# From place x to a lane, the shorter way round: right is positive.
proc ::kinesinrun::course::delta {lane x} {
    variable LANES
    set d [expr {$lane - $x}]
    expr {$d - $LANES * floor(($d + $LANES / 2.0) / $LANES)}
}

# --- through space --------------------------------------------------------------------------------

# How the tube is turned at metre d: climb about x, turn about y, degrees.
proc ::kinesinrun::course::Turned {n span d} {
    variable SHAPES
    set leg [expr {min(3, max(0, int($d / $span)))}]
    set u [expr {$d - $leg * $span}]
    set sign [expr {($leg + $n) % 2 ? 1 : -1}]
    set phase [expr {2 * acos(-1) * $u / $span}]
    if {$n >= 3} {
        # (coils climb side by side along x, to stay clear of their last turn)
        switch [lindex $SHAPES [expr {$n - 3}] $leg] {
            slalom { return [list [expr {34 * sin(2 * $phase)}] [expr {-17 + 45 * sin(2 * $phase) + 9 * sin(4 * $phase)}]] }
            coil { return [list [expr {$sign * 720 * $u / $span}] [expr {-17 - 6 * sin($phase) ** 2}]] }
            eight { return [list [expr {$sign * 720 * min($u / $span, 1 - $u / $span)}] [expr {-17 - 8 * sin($phase) ** 2}]] }
            loop {
                set lead [expr {($span - 132) / 2}]
                set t [expr {$u - $lead}]
                set turn -17
                if {$t < 0 || $t > 132} { set turn [expr {-17 + 31 * sin(2 * acos(-1) * ($t < 0) * $u / $lead + 2 * acos(-1) * ($t > 132) * ($t - 132) / $lead)}] }
                return [list [expr {$sign * 360 * max(0, min(1, $t / 132.0))}] $turn]
            }
        }
    }
    if {($n == 0 && $leg != 2) || ($n == 1 && $leg == 1)} {
        return [list [expr {$sign * 19 * sin($phase)}] [expr {-17 + 30 * sin(2 * $phase)}]]
    }
    set lead [expr {($span - 128) / 2}]
    set t [expr {$u - $lead}]
    set turn -17
    if {$lead > 18 && ($t < 0 || $t > 128)} { set turn [expr {-17 + 26 * sin(acos(-1) * (($t < 0) * $u + ($t > 128) * ($t - 128)) / $lead)}] }
    list [expr {$sign * 360 * min(1, max(0, $t / 128.0))}] $turn
}

# Right, up and forward of the tube at metre d: unit vectors, lane 0 is up.
proc ::kinesinrun::course::Axes {n span d} {
    foreach {climb turn} [Turned $n $span $d] break
    set a [expr {$climb * acos(-1) / 180}]
    set b [expr {$turn * acos(-1) / 180}]
    set ca [expr {cos($a)}]; set sa [expr {sin($a)}]; set cb [expr {cos($b)}]; set sb [expr {sin($b)}]
    list [list $cb [expr {$sa * $sb}] [expr {-$ca * $sb}]] \
        [list 0.0 $ca $sa] \
        [list [expr {-$sb}] [expr {$sa * $cb}] [expr {-$ca * $cb}]]
}

# The way of a circuit: {n span at}, at the middle of the tube each half metre.
proc ::kinesinrun::course::path {c} {
    set n [dict get $c n]
    set span [dict get $c span]
    set x 0.0; set y 0.0; set z 0.0
    set at [list [list $x $y $z]]
    for {set i 0} {$i < ([dict get $c length] + 60) * 2} {incr i} {
        foreach {fx fy fz} [lindex [Axes $n $span [expr {0.5 * $i + 0.25}]] 2] break
        set x [expr {$x + 0.5 * $fx}]; set y [expr {$y + 0.5 * $fy}]; set z [expr {$z + 0.5 * $fz}]
        lappend at [list $x $y $z]
    }
    dict create n $n span $span at $at
}

# {position right up forward} of the tube's middle at metre d; before the start, straight back.
proc ::kinesinrun::course::at {p d} {
    foreach {r u f} [Axes [dict get $p n] [dict get $p span] [expr {max(0.0, $d)}]] break
    if {$d < 0} { return [list [lmap v $f { expr {$d * $v} }] $r $u $f] }
    set at [dict get $p at]
    set i [expr {min(int(2 * $d), [llength $at] - 2)}]
    set t [expr {2 * $d - $i}]
    list [lmap a [lindex $at $i] b [lindex $at [expr {$i + 1}]] { expr {$a + $t * ($b - $a)} }] $r $u $f
}

# A place on the tube, in space: lane, height over the surface, metre.
proc ::kinesinrun::course::point {p lane height d} { on [at $p $d] $lane $height }

# The same on a frame there already is.
proc ::kinesinrun::course::on {frame lane height} {
    variable RADIUS
    variable LANES
    foreach {at r u} $frame break
    set a [expr {2 * acos(-1) * $lane / $LANES}]
    set x [expr {($RADIUS + $height) * sin($a)}]
    set y [expr {($RADIUS + $height) * cos($a)}]
    lmap o $at i $r j $u { expr {$o + $x * $i + $y * $j} }
}

package provide kinesinrun::course 0.1.0
