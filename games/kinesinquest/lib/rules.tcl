# kinesinquest::rules — one step of a level, 1/60 s; pure Tcl, no clock and no chance: the same
# keys give the same run. Places are in units, 48 to a tile, y down; a body's place is the
# middle of its feet.
#
# step answers what happened, for those who show it and sound it.
# Events: {jump x y} {land x y} {spring x y} {bump x y} {atp x y} {vesicle x y} {crust x y}
#   {grab x y} {drop x y} {loose x y} {gone x y} {shot x y} {dry} {poof x y} {tau x y}
#   {stomp x y points} {down x y points} {acid x y} {secret x y n} {check x y} {die x y}
#   {back} {won} {over} {legs x y} {short x y} {boost x y} {loop x y} {looped x y points}
#   {boing x y} {snap x y} {crumble x y} {taxol x y} {spit x y} {clang x y} {bosshit x y left}
#   {bossdead x y}

package require Tcl 8.6-
package require kinesinquest::level 0.1

namespace eval ::kinesinquest::rules {
    namespace export fresh step result drop_at shut_at boss_does Solid
    namespace import ::kinesinquest::level::at
    variable DT [expr {1 / 60.0}]
    variable T 48
    variable HALF 16           ;# half a body's width
    variable TALL {{40 84} {84 108}}   ;# small, big; the same with long legs
    variable LOW {{24 56} {40 56}}     ;# ducked (a carrier stays too high for a gap of one tile)
    variable RUN 330.0
    variable BOOST 600.0       ;# burning ATP
    variable BURN 0.5          ;# s that one ATP lasts
    variable CRAWL 150.0
    variable SLIDE 500.0       ;# slowing down, ducked
    variable EASE 900.0        ;# and from a boost to a run
    variable GO 1900.0         ;# getting to speed, on the ground
    variable HALT 2600.0
    variable AIR 1500.0        ;# steering in the air
    variable JUMP {800.0 900.0}        ;# short legs, long
    variable UP 1500.0         ;# gravity while rising with the key held
    variable DOWN 2300.0
    variable FALL 900.0
    variable CUT 300.0         ;# the key let go: no faster upwards than this
    variable GRACE 0.09        ;# a jump still counts after a ledge
    variable EARLY 0.12        ;# and before landing
    variable SPRING 1050.0
    variable GRAZE 14          ;# a head slips past a corner it covers by this
    variable KEEP 6.0          ;# s a cargo knocked off can be had back
    variable SAFE 1.6
    variable LIVES 4
    variable ACID 2.6          ;# s from one drop to the next
    variable BOING {620.0 1050.0}      ;# off a membrane; with the jump key held
    variable SNARE {2.4 1.3 1.6}       ;# s from one snap to the next; trembling from, shut from
    variable CHASE 290.0       ;# how fast a track falls apart
    variable LEAD 7            ;# tiles behind you at first
    variable TAXOL 4.0         ;# s it is held up
    variable BOSS 6            ;# shots it takes
    variable CYCLE {5.0 0.6 1.6 2.1 4.1}   ;# s: its round; it spits, glows, opens, shuts
    variable SUCK 110.0
    variable LOOP 500.0        ;# as fast as this, a loop is run round
    variable RADIUS 120.0
    variable PULL 350.0        ;# how much slower it gets on the way up: whoever gets in gets round
}

proc ::kinesinquest::rules::fresh {n} {
    variable LIVES
    ::kinesinquest::level::use $n
    set st [dict create level $n t 0.0 mode play lives $LIVES atp 0 score 0 secrets {} taken {} \
        lost 0 delivered 0 carried 0.0 row 0 goal 1e9 boss {}]
    foreach thing [::kinesinquest::level::things] {
        foreach {k c r} $thing break
        if {$k eq "P"} { dict set st at [Feet $c $r] }
        if {$k eq "G"} { dict set st goal [expr {$c * 48 + 24.0}] }
    }
    Place st
    return $st
}

proc ::kinesinquest::rules::Feet {c r} { list [expr {$c * 48 + 24.0}] [expr {($r + 1) * 48.0}] }

# The player at the last checkpoint, and all that moves where it began.
proc ::kinesinquest::rules::Place {var} {
    upvar 1 $var st
    foreach {x y} [dict get $st at] break
    foreach {k v} [list x $x y $y vx 0.0 vy 0.0 face 1 big 0 legs 0 down 0 burn 0.0 fast 0 dried 0 loop {} ground 1 on "" coyote 0.0 early 0.0 rising 0 air 0 \
        safe 1.0 wait 0.0 since 0.0 cargo {} shots {} ids 0 frags {} gone {} chase {} ran {}] { dict set st $k $v }
    set foes {}
    set movers {}
    set acid {}
    set loops {}
    set snares {}
    set chases {}
    set id 0
    foreach thing [::kinesinquest::level::things] {
        foreach {k c r from to} $thing break
        foreach {fx fy} [Feet $c $r] break
        incr id
        switch $k {
            d { dict set foes $id [dict create x $fx y $fy v -70.0 vy 0.0 awake 0] }
            M - R { dict set movers $id [dict create kind $k x $fx y [expr {$r * 48.0}] from [expr {$from * 48 + 24.0}] to [expr {$to * 48 + 24.0}] v [lindex {85.0 -95.0} [expr {$k eq "R"}]] half 66] }
            O { lappend loops [list $fx $fy] }
            v { lappend snares [list $fx $fy [expr {fmod($c * 0.29, 1.0)}]] }
            X { lappend chases $c }
            Y { lappend chases $c }
            Z { if {[dict get $st boss] eq "" || [dict get $st boss hp] > 0} { variable BOSS; dict set st boss [dict create x [expr {$c * 48.0}] y $fy hp $BOSS t 0.0 round 0 took 0 awake 0] } }
            N { dict unset st taken $c,$r }
            L { lappend acid [list $fx [expr {$r * 48.0}] [expr {fmod($c * 0.37, 1.0)}]] }
        }
    }
    dict set st foes $foes
    dict set st movers $movers
    dict set st acid $acid
    dict set st loops $loops
    dict set st snares $snares
    dict set st chases $chases
    # (tau that fell with a track is there again)
    foreach {a b} $chases { foreach key [dict keys [dict get $st taken]] { foreach {c r} [split $key ,] break; if {$c >= $a && $c < $b && [at $c $r] in {T t x}} { dict unset st taken $key } } }
}

# --- what is where ------------------------------------------------------------------------------

proc ::kinesinquest::rules::Solid {st c r} {
    set k [at $c $r]
    if {$k eq "W"} { return [expr {[dict get $st boss hp] > 0}] }
    if {$k eq "="} { foreach {a b} [dict get $st gone] { if {$c >= $a && $c < $b} { return 0 } } }
    expr {$k in {= # ?} || ($k eq "B" && ![dict exists $st taken $c,$r])}
}

# Is there room for a body so high with its feet there?
proc ::kinesinquest::rules::Room {st x y high} {
    variable HALF
    for {set c [expr {int(floor(($x - $HALF + 0.01) / 48))}]} {$c <= int(floor(($x + $HALF - 0.01) / 48))} {incr c} {
        for {set r [expr {int(floor(($y - $high + 0.01) / 48))}]} {$r <= int(floor(($y - 0.01) / 48))} {incr r} { if {[Solid $st $c $r]} { return 0 } }
    }
    return 1
}

# Where a drop of a lysosome's is, "" when none is out; and how near the next is (0 to 1).
proc ::kinesinquest::rules::drop_at {st l} {
    variable ACID
    foreach {x y phase} $l break
    set u [expr {fmod([dict get $st t] + $phase * $ACID, $ACID)}]
    if {$u > 1.2} { return "" }
    list $x [expr {$y - 900 * $u + 750 * $u * $u}]
}
proc ::kinesinquest::rules::glow {st l} {
    variable ACID
    set u [expr {fmod([dict get $st t] + [lindex $l 2] * $ACID, $ACID)}]
    expr {max(0.0, 1 - ($ACID - $u) / 0.7)}
}

# How far a SNARE has closed: 0 open, 0 to 1 trembling, 1 shut (it hurts).
proc ::kinesinquest::rules::shut_at {st s} {
    variable SNARE
    foreach {all near shut} $SNARE break
    set u [expr {fmod([dict get $st t] + [lindex $s 2] * $all, $all)}]
    expr {max(0.0, min(1.0, ($u - $near) / ($shut - $near)))}
}
# What the proteasome is doing: shut, glow or open.
proc ::kinesinquest::rules::boss_does {st} {
    variable CYCLE
    foreach {all spit glow open shut} $CYCLE break
    set t [dict get $st boss t]
    if {$t >= $open && $t < $shut} { return open }
    if {$t >= $glow && $t < $open} { return glow }
    return shut
}

# --- a step -----------------------------------------------------------------------------------------

# in: mx -1 to 1; jump, duck, boost 1 while the key is down; hop, shoot, put 1 when just pressed.
proc ::kinesinquest::rules::step {var in} {
    upvar 1 $var st
    variable DT
    set ev {}
    dict set st t [expr {[dict get $st t] + $DT}]
    dict set st since [expr {[dict get $st since] + $DT}]
    switch [dict get $st mode] {
        dead {
            dict set st vy [expr {[dict get $st vy] + 1500 * $DT}]
            dict set st y [expr {[dict get $st y] + [dict get $st vy] * $DT}]
            if {[dict get $st since] > 1.3} {
                if {[dict get $st lives] <= 0} { dict set st mode over; return {over} }
                dict set st mode play
                Place st
                return {back}
            }
            return {}
        }
        play {}
        default { return {} }
    }
    Movers st
    Chase st ev
    if {[dict get $st loop] ne ""} { Round st ev } else { Player st $in ev }
    if {[dict get $st mode] eq "play"} { Shots st ev; Foes st ev; Cargo st ev; Touch st ev; Acid st ev }
    if {[dict get $st mode] eq "play"} { Snares st ev }
    if {[dict get $st mode] eq "play" && [dict get $st boss] ne ""} { Boss st ev }
    return $ev
}

# What is ridden goes on, and who stands on it with it.
proc ::kinesinquest::rules::Movers {var} {
    upvar 1 $var st
    variable DT
    foreach {id m} [dict get $st movers] {
        set v [dict get $m v]
        set dx [expr {$v * $DT}]
        set x [expr {[dict get $m x] + $dx}]
        if {$x <= [dict get $m from] && $v < 0 || $x >= [dict get $m to] && $v > 0} { dict set st movers $id v [expr {-$v}] }
        dict set st movers $id x $x
        if {[dict get $st on] eq $id} {
            set px [expr {[dict get $st x] + $dx}]
            if {[Room $st $px [dict get $st y] [High $st]]} { dict set st x $px }
        }
    }
}

# How high the body is; as it would be with these changed.
proc ::kinesinquest::rules::High {st args} {
    variable TALL
    variable LOW
    set st [dict merge $st $args]
    if {[dict get $st down]} { set all $LOW } else { set all $TALL }
    lindex $all [dict get $st legs] [dict get $st big]
}

# In a loop: once round on its inside, whatever the keys.
proc ::kinesinquest::rules::Round {var evar} {
    upvar 1 $var st $evar ev
    foreach name {DT RADIUS PULL} { variable $name }
    foreach {cx by a v} [dict get $st loop] break
    set v [expr {$v - $PULL * sin($a) * $DT}]
    set a [expr {$a + $v / $RADIUS * $DT}]
    if {$a >= 2 * acos(-1)} {
        foreach {k val} [list loop {} x [expr {$cx + 0.0}] y $by vx $v vy 0.0 ground 1] { dict set st $k $val }
        Points st 200
        lappend ev [list looped $cx $by 200]
        return
    }
    foreach {k val} [list loop [list $cx $by $a $v] x [expr {$cx + $RADIUS * sin($a)}] y [expr {$by - $RADIUS * (1 - cos($a))}] vx [expr {$v * cos($a)}] vy 0.0] { dict set st $k $val }
}

proc ::kinesinquest::rules::Player {var in evar} {
    upvar 1 $var st $evar ev
    foreach name {DT HALF RUN BOOST BURN CRAWL SLIDE EASE LOOP GO HALT AIR JUMP UP DOWN FALL CUT GRACE EARLY GRAZE} { variable $name }
    foreach k {x y vx vy ground coyote early rising air safe wait} { set $k [dict get $st $k] }
    # down: as long as it is asked for, or there is no room to stand; begun on the ground only
    set down [expr {([dict get $in duck] && ($ground || [dict get $st down])) || ([dict get $st down] && ![Room $st $x $y [High $st down 0]])}]
    dict set st down $down
    set high [High $st]
    set mx [expr {max(-1.0, min(1.0, [dict get $in mx]))}]
    set safe [expr {max(0.0, $safe - $DT)}]
    set wait [expr {max(0.0, $wait - $DT)}]
    if {[dict get $st big]} { dict set st carried [expr {[dict get $st carried] + $DT}] }

    Burn st $in ev
    # along: to the speed asked for; stopping and turning are quicker than starting
    set want [expr {$mx * [lindex [list $RUN $BOOST] [dict get $st fast]]}]
    if {$down && $ground} { set want [expr {$mx * $CRAWL}] }
    if {$down && $ground && abs($vx) > $CRAWL} { set by $SLIDE } elseif {abs($vx) > $RUN + 1 && $want * $vx > 0 && abs($want) < abs($vx)} { set by $EASE } elseif {!$ground} { set by $AIR } elseif {abs($want) < abs($vx) || $want * $vx < 0} { set by $HALT } else { set by $GO }
    if {$want > $vx} { set vx [expr {min($want, $vx + $by * $DT)}] } else { set vx [expr {max($want, $vx - $by * $DT)}] }
    if {abs($mx) > 0.1} { dict set st face [lindex {-1 1} [expr {$mx > 0}]] }

    # up: a little late or early is in time
    if {$ground} { set coyote $GRACE } else { set coyote [expr {max(0.0, $coyote - $DT)}] }
    if {[dict get $in hop]} { set early $EARLY } else { set early [expr {max(0.0, $early - $DT)}] }
    if {$early > 0 && ($coyote > 0 || $air)} {
        if {$coyote <= 0} { set air 0 }
        set vy [expr {-[lindex $JUMP [dict get $st legs]]}]
        set rising 1
        foreach {coyote early ground} {0.0 0.0 0} break
        lappend ev [list jump $x $y]
    }
    # (what a spring throws is not cut short: rising 2)
    if {$rising == 1 && ![dict get $in jump]} { if {$vy < -$CUT} { set vy [expr {-$CUT}] }; set rising 0 }
    if {$vy >= 0} { set rising 0 }
    set vy [expr {min($FALL, $vy + [lindex [list $DOWN $UP] [expr {$rising > 0}]] * $DT)}]

    # along, to the first wall
    set before $x
    set nx [expr {$x + $vx * $DT}]
    if {[Room $st $nx $y $high]} { set x $nx } elseif {[Room $st $x $y $high]} {
        if {$vx > 0} { set x [expr {floor(($nx + $HALF) / 48) * 48 - $HALF}] } else { set x [expr {floor(($nx - $HALF) / 48 + 1) * 48 + $HALF}] }
        set vx 0.0
    }
    # up or down
    set was $ground
    set ny [expr {$y + $vy * $DT}]
    set from [expr {int(floor(($x - $HALF + 0.01) / 48))}]
    set to [expr {int(floor(($x + $HALF - 0.01) / 48))}]
    set ground 0
    set thrown 0
    dict set st on ""
    if {$vy >= 0} {
        for {set r [expr {int(ceil($y / 48 - 0.001))}]} {$r <= int(floor($ny / 48)) && !$ground} {incr r} {
            for {set c $from} {$c <= $to} {incr c} { if {[Solid $st $c $r] || [at $c $r] in {- ~}} { set ny [expr {$r * 48.0}]; set ground 1; if {[at $c $r] eq "~"} { set thrown [expr {!$down}] } elseif {[at $c $r] ne "~"} { set thrown 0; break } } }
        }
        foreach {id m} [dict get $st movers] {
            set top [dict get $m y]
            if {$y <= $top + 0.01 && $ny >= $top && abs($x - [dict get $m x]) < [dict get $m half] + 8} { set ny $top; set ground 1; dict set st on $id }
        }
        if {$ground} { if {!$was && $vy > 250} { lappend ev [list land $x $ny] }; set vy 0.0; set air 0; if {$was} { dict set st row 0 } }
        # a membrane throws up whoever stands on it (not who ducks)
        if {$ground && $thrown} {
            variable BOING
            set vy [expr {-[lindex $BOING [dict get $in jump]]}]
            foreach {ground rising coyote early} {0 2 0.0 0.0} break
            lappend ev [list boing $x $ny]
        }
    } else {
        set r [expr {int(floor(($ny - $high) / 48))}]
        set hit {}
        for {set c $from} {$c <= $to} {incr c} { if {[Solid $st $c $r]} { lappend hit $c } }
        if {[llength $hit]} {
            # past a corner only grazed
            set way 0
            if {[llength $hit] == 1 && $from != $to} {
                set c [lindex $hit 0]
                if {$c == $to} { set over [expr {$c * 48 - $x - $HALF}] } else { set over [expr {($c + 1) * 48 - $x + $HALF}] }
                if {abs($over) <= $GRAZE} { set way $over }
            }
            if {$way != 0 && [Room $st [expr {$x + $way}] $ny $high]} { set x [expr {$x + $way}] } else {
                set ny [expr {($r + 1) * 48.0 + $high}]
                set vy 0.0
                set best [lindex [lsort -real -index 1 [lmap c $hit { list $c [expr {abs($c * 48 + 24 - $x)}] }]] 0 0]
                Head st $best $r ev
            }
        }
    }
    set y $ny
    foreach k {x y vx vy ground coyote early rising air safe wait} { dict set st $k [set $k] }
    if {$y > 800} { Die st ev; return }
    if {$ground && !$down && $vx >= $LOOP} {
        foreach l [dict get $st loops] {
            foreach {cx by} $l break
            if {$before < $cx && $x >= $cx && $y == $by} { dict set st loop [list $cx $by 0.0 $vx]; dict set st x $cx; lappend ev [list loop $cx $by]; return }
        }
    }
    if {[dict get $in shoot]} { Shoot st ev }
    if {[dict get $in put] && [dict get $st big] && $ground} {
        dict set st big 0
        dict set st cargo [dict create x $x y $y vx 0.0 vy 0.0 left 1e9 armed 0]
        lappend ev [list drop $x $y]
    }
}

# The boost: an ATP lasts a while, and what is left of one is kept.
proc ::kinesinquest::rules::Burn {var in evar} {
    upvar 1 $var st $evar ev
    foreach name {DT BURN} { variable $name }
    set was [dict get $st fast]
    dict set st fast 0
    if {![dict get $in boost]} { dict set st dried 0; return }
    if {abs([dict get $in mx]) < 0.1 || [dict get $st down]} return
    if {[dict get $st burn] <= 0} {
        if {[dict get $st atp] < 1} { if {![dict get $st dried]} { dict set st dried 1; lappend ev dry }; return }
        dict incr st atp -1
        dict set st burn $BURN
    }
    dict set st burn [expr {[dict get $st burn] - $DT}]
    dict set st fast 1
    if {!$was} { lappend ev [list boost [dict get $st x] [dict get $st y]] }
}

# A head against a block.
proc ::kinesinquest::rules::Head {var c r evar} {
    upvar 1 $var st $evar ev
    set x [expr {$c * 48 + 24}]
    set y [expr {$r * 48 + 24}]
    switch [at $c $r] {
        B { if {[dict get $st big]} { Break st $c $r ev } else { lappend ev [list bump $x $y] } }
        ? {
            if {[dict exists $st taken $c,$r]} { lappend ev [list bump $x $y]; return }
            dict set st taken $c,$r 1
            dict incr st atp 3
            Points st 30
            lappend ev [list vesicle $x $y]
        }
        default { lappend ev [list bump $x $y] }
    }
}
proc ::kinesinquest::rules::Break {var c r evar} {
    upvar 1 $var st $evar ev
    dict set st taken $c,$r 1
    Points st 10
    lappend ev [list crust [expr {$c * 48 + 24}] [expr {$r * 48 + 24}]]
}
proc ::kinesinquest::rules::Points {var n} { upvar 1 $var st; dict incr st score $n }

# --- hurt -------------------------------------------------------------------------------------------------

proc ::kinesinquest::rules::Hurt {var evar} {
    upvar 1 $var st $evar ev
    variable SAFE
    variable KEEP
    if {[dict get $st safe] > 0 || [dict get $st loop] ne ""} return
    if {![dict get $st big] && ![dict get $st legs]} { Die st ev; return }
    set x [dict get $st x]
    set y [dict get $st y]
    dict set st safe $SAFE
    dict set st vy -320.0
    # the legs first, then the cargo, then the life
    if {[dict get $st legs]} { dict set st legs 0; lappend ev [list short $x [expr {$y - 30}]]; return }
    dict set st big 0
    dict set st cargo [dict create x $x y [expr {$y - 44}] vx [expr {[dict get $st face] * -150.0}] vy -560.0 left $KEEP armed 0]
    lappend ev [list loose $x [expr {$y - 60}]]
}
proc ::kinesinquest::rules::Die {var evar} {
    upvar 1 $var st $evar ev
    lappend ev [list die [dict get $st x] [dict get $st y]]
    dict incr st lives -1
    dict incr st lost
    foreach {k v} {mode dead since 0.0 vy -620.0 big 0 legs 0 down 0 fast 0 cargo {} shots {}} { dict set st $k $v }
}

# --- what flies, walks and lies about ------------------------------------------------------------------------

proc ::kinesinquest::rules::Shoot {var evar} {
    upvar 1 $var st $evar ev
    if {![dict get $st big] || [dict get $st wait] > 0} return
    if {[dict get $st atp] < 1} { lappend ev dry; return }
    dict incr st atp -1
    dict set st wait 0.2
    set x [expr {[dict get $st x] + 22 * [dict get $st face]}]
    set y [expr {[dict get $st y] - [lindex {28 18} [dict get $st down]]}]
    dict incr st ids
    dict lappend st shots [dict create id [dict get $st ids] x $x y $y v [expr {640 * [dict get $st face]}] left 0.9]
    lappend ev [list shot $x $y]
}

proc ::kinesinquest::rules::Shots {var evar} {
    upvar 1 $var st $evar ev
    variable DT
    set on {}
    foreach s [dict get $st shots] {
        set x [expr {[dict get $s x] + [dict get $s v] * $DT}]
        set y [dict get $s y]
        dict set s x $x
        dict set s left [expr {[dict get $s left] - $DT}]
        set c [expr {int(floor($x / 48))}]
        set r [expr {int(floor($y / 48))}]
        if {[at $c $r] eq "W" && [Solid $st $c $r]} { Struck st $x $y ev; continue }
        if {[Solid $st $c $r]} { if {[at $c $r] eq "B"} { Break st $c $r ev } else { lappend ev [list poof $x $y] }; continue }
        if {[at $c $r] in {T t} && ![dict exists $st taken $c,$r]} {
            dict set st taken $c,$r 1
            Points st 50
            lappend ev [list tau [expr {$c * 48 + 24}] [expr {$r * 48 + 24}]]
            continue
        }
        set hit 0
        foreach {id f} [dict get $st foes] {
            if {abs([dict get $f x] - $x) < 30 && $y > [dict get $f y] - 54 && $y < [dict get $f y]} {
                dict unset st foes $id
                Points st 100
                lappend ev [list down [dict get $f x] [expr {[dict get $f y] - 22}] 100]
                set hit 1
                break
            }
        }
        if {!$hit && [dict get $s left] > 0} { lappend on $s }
    }
    dict set st shots $on
}

# Dynein: towards the start, round at a wall, a ledge or tau.
proc ::kinesinquest::rules::Foes {var evar} {
    upvar 1 $var st $evar ev
    variable DT
    variable HALF
    set px [dict get $st x]
    set py [dict get $st y]
    set high [High $st]
    foreach {id f} [dict get $st foes] {
        set x [dict get $f x]
        set y [dict get $f y]
        if {![dict get $f awake]} { if {abs($x - $px) < 820} { dict set st foes $id awake 1 }; continue }
        set v [dict get $f v]
        set nx [expr {$x + $v * $DT}]
        set c [expr {int(floor(($nx + 22 * $v / abs($v)) / 48))}]
        set r [expr {int($y / 48)}]
        set ahead [at $c [expr {$r - 1}]]
        if {[Solid $st $c [expr {$r - 1}]] || ($ahead eq "T" && ![dict exists $st taken $c,[expr {$r - 1}]]) || !([Solid $st $c $r] || [at $c $r] eq "-")} {
            dict set st foes $id v [expr {-$v}]
        } else { dict set st foes $id x $nx; set x $nx }
        if {abs($x - $px) >= $HALF + 19 || $py <= $y - 44 || $py - $high >= $y - 4} continue
        # from above, coming down: its head is a step
        if {[dict get $st vy] > 0 && $py < $y - 14} {
            dict unset st foes $id
            dict incr st row
            set points [expr {100 * min(8, 2 ** ([dict get $st row] - 1))}]
            Points st $points
            dict set st vy -640.0
            dict set st rising 1
            lappend ev [list stomp $x [expr {$y - 30}] $points]
        } else { Hurt st ev; if {[dict get $st mode] ne "play"} return }
    }
}

# A cargo lying about, or bouncing.
proc ::kinesinquest::rules::Cargo {var evar} {
    upvar 1 $var st $evar ev
    variable DT
    set g [dict get $st cargo]
    if {$g eq ""} return
    foreach k {x y vx vy left armed} { set $k [dict get $g $k] }
    set left [expr {$left - $DT}]
    set vy [expr {min(800.0, $vy + 1700 * $DT)}]
    set nx [expr {$x + $vx * $DT}]
    set r [expr {int(floor(($y - 20) / 48))}]
    if {[Solid $st [expr {int(floor(($nx + 18 * (($vx > 0) - ($vx < 0))) / 48))}] $r]} { set vx [expr {-$vx}] } else { set x $nx }
    set ny [expr {$y + $vy * $DT}]
    set c [expr {int(floor($x / 48))}]
    if {$vy > 0} {
        for {set r [expr {int(ceil($y / 48 - 0.001))}]} {$r <= int(floor($ny / 48))} {incr r} {
            if {[Solid $st $c $r] || [at $c $r] eq "-"} { set ny [expr {$r * 48.0}]; set vy [expr {-0.55 * $vy * ($vy > 160)}]; set vx [expr {$vx * 0.7}]; break }
        }
    } elseif {[Solid $st $c [expr {int(floor(($ny - 40) / 48))}]]} { set ny $y; set vy 0.0 }
    if {$left <= 0 || $ny > 800} { dict set st cargo {}; lappend ev [list gone $x [expr {min(690, $ny - 20)}]]; return }
    set near [expr {abs($x - [dict get $st x]) < 36 && $ny > [dict get $st y] - [High $st] - 10 && $ny - 40 < [dict get $st y]}]
    # (it can be had when it has once been let go of; one knocked off, half a second later)
    if {!$near || ($left < 1000 && $left < 5.5)} { set armed 1 }
    if {$near && $armed && [Grow st ev]} return
    dict set st cargo [dict create x $x y $ny vx $vx vy $vy left $left armed $armed]
}

# The cargo taken up, where there is room to be big.
proc ::kinesinquest::rules::Grow {var evar} {
    upvar 1 $var st $evar ev
    set x [dict get $st x]
    set y [dict get $st y]
    if {[dict get $st big] || ![Room $st $x $y [High $st big 1]]} { return 0 }
    dict set st big 1
    dict set st cargo {}
    lappend ev [list grab $x [expr {$y - 50}]]
    return 1
}

# What the body is at.
proc ::kinesinquest::rules::Touch {var evar} {
    upvar 1 $var st $evar ev
    variable HALF
    variable SPRING
    set x [dict get $st x]
    set y [dict get $st y]
    set high [High $st]
    foreach {left right top low} [list [expr {$x - $HALF}] [expr {$x + $HALF}] [expr {$y - $high}] [expr {$y - 1}]] break
    if {[dict get $st loop] ne ""} {
        # (it leans: a square round its middle)
        set a [lindex [dict get $st loop] 2]
        set cx [expr {$x - sin($a) * $high / 2}]
        set cy [expr {$y - cos($a) * $high / 2}]
        foreach {left right top low} [list [expr {$cx - 34}] [expr {$cx + 34}] [expr {$cy - 34}] [expr {$cy + 34}]] break
    }
    for {set c [expr {int(floor($left / 48))}]} {$c <= int(floor($right / 48))} {incr c} {
        for {set r [expr {int(floor($top / 48))}]} {$r <= int(floor($low / 48))} {incr r} {
            set k [at $c $r]
            if {$k in {. = # B ? - ~ W}} continue
            set mx [expr {$c * 48 + 24}]
            set my [expr {$r * 48 + 24}]
            set taken [dict exists $st taken $c,$r]
            switch -- $k {
                o { if {!$taken} { dict set st taken $c,$r 1; dict incr st atp; Points st 10; lappend ev [list atp $mx $my] } }
                * { if {!$taken} { dict set st taken $c,$r 1; dict lappend st secrets $c,$r; Points st 500; lappend ev [list secret $mx $my [llength [dict get $st secrets]]] } }
                T { if {!$taken && abs($x - $mx) < $HALF + 13 && $y > $my - 8} { Hurt st ev; if {[dict get $st mode] ne "play"} return; set high [High $st] } }
                t { if {!$taken && abs($x - $mx) < $HALF + 13 && $y - $high < $my + 12} { Hurt st ev; if {[dict get $st mode] ne "play"} return; set high [High $st] } }
                N {
                    if {!$taken && ([dict get $st legs] || [Room $st $x $y [High $st legs 1]])} {
                        dict set st taken $c,$r 1
                        dict set st legs 1
                        Points st 100
                        lappend ev [list legs $mx $my]
                        set high [High $st]
                    }
                }
                x { if {!$taken} { variable TAXOL; dict set st taken $c,$r 1; Points st 50; if {[dict get $st chase] ne ""} { dict set st chase hold $TAXOL }; lappend ev [list taxol $mx $my] } }
                s { if {[dict get $st vy] >= 0 && $y > $my + 2 && abs($x - $mx) < 30} { dict set st vy -$SPRING; foreach {a b} {rising 2 air 1 ground 0 coyote 0.0} { dict set st $a $b }; lappend ev [list spring $mx $my] } }
                C { if {![dict get $st big]} { Grow st ev } }
            }
        }
    }
    # (a checkpoint counts at any height: it can be jumped over)
    foreach thing [::kinesinquest::level::things] {
        foreach {k c r} $thing break
        if {$k ne "K" || $x < $c * 48 || [dict exists $st taken $c,$r]} continue
        dict set st taken $c,$r 1
        dict set st at [Feet $c $r]
        lappend ev [list check [expr {$c * 48 + 24}] [expr {$r * 48 + 24}]]
    }
    if {$x >= [dict get $st goal]} {
        dict set st mode won
        dict set st delivered [dict get $st big]
        if {[dict get $st big]} { Points st 1000 }
        Points st [expr {max(0, 180 - int([dict get $st t])) * 10}]
        lappend ev won
    }
}

proc ::kinesinquest::rules::Acid {var evar} {
    upvar 1 $var st $evar ev
    variable HALF
    variable DT
    variable ACID
    foreach l [dict get $st acid] {
        set u [expr {fmod([dict get $st t] + [lindex $l 2] * $ACID, $ACID)}]
        if {$u < $DT && abs([lindex $l 0] - [dict get $st x]) < 760} { lappend ev [list acid {*}[lrange $l 0 1]] }
        set d [drop_at $st $l]
        if {$d eq ""} continue
        foreach {x y} $d break
        if {abs($x - [dict get $st x]) < $HALF + 11 && $y > [dict get $st y] - [High $st] - 8 && $y < [dict get $st y] + 8} { Hurt st ev; if {[dict get $st mode] ne "play"} return }
    }
}

# --- the track that falls apart ---------------------------------------------------------------------------

proc ::kinesinquest::rules::Chase {var evar} {
    upvar 1 $var st $evar ev
    foreach name {DT CHASE LEAD} { variable $name }
    set x [dict get $st x]
    if {[dict get $st chase] eq ""} {
        foreach {a b} [dict get $st chases] {
            if {$x < $a * 48 || $x > ($a + 8) * 48 || $a in [dict get $st ran]} continue
            dict lappend st ran $a
            dict set st chase [dict create x [expr {($a - $LEAD) * 48.0}] from $a to $b hold 0.0]
            dict lappend st gone $a $a
            lappend ev [list crumble $x [dict get $st y]]
        }
        return
    }
    if {[dict get $st chase hold] > 0} { dict set st chase hold [expr {[dict get $st chase hold] - $DT}]; return }
    set cx [expr {[dict get $st chase x] + $CHASE * $DT}]
    set a [dict get $st chase from]
    set b [dict get $st chase to]
    dict set st chase x $cx
    set c [expr {max($a, min($b, int(floor($cx / 48))))}]
    set was [lindex [dict get $st gone] end]
    if {$c > $was} {
        dict set st gone [lreplace [dict get $st gone] end end $c]
        # what stood there goes with it
        for {set r 0} {$r < 15} {incr r} { if {[at $was $r] eq "T"} { dict set st taken $was,$r 1 } }
        foreach {id f} [dict get $st foes] { if {[dict get $f x] >= $a * 48 && [dict get $f x] < $c * 48} { dict unset st foes $id } }
    }
    if {$c >= $b} { dict set st chase {} }
}

# --- SNAREs -----------------------------------------------------------------------------------------------

proc ::kinesinquest::rules::Snares {var evar} {
    upvar 1 $var st $evar ev
    foreach name {DT SNARE HALF} { variable $name }
    foreach s [dict get $st snares] {
        foreach {x y phase} $s break
        set far [expr {abs([dict get $st x] - $x)}]
        if {$far > 700} continue
        if {[shut_at $st $s] < 1} continue
        if {fmod([dict get $st t] + $phase * [lindex $SNARE 0], [lindex $SNARE 0]) - [lindex $SNARE 2] < $DT} { lappend ev [list snap $x $y] }
        if {$far < $HALF + 10 && [dict get $st y] > $y - 140 && [dict get $st y] - [High $st] < $y} { Hurt st ev; if {[dict get $st mode] ne "play"} return }
    }
}

# --- the proteasome ---------------------------------------------------------------------------------------

proc ::kinesinquest::rules::Boss {var evar} {
    upvar 1 $var st $evar ev
    foreach name {DT HALF CYCLE SUCK BOSS} { variable $name }
    Frags st ev
    if {[dict get $st mode] ne "play"} return
    set b [dict get $st boss]
    if {[dict get $b hp] <= 0} return
    set gap [expr {[dict get $b x] - [dict get $st x]}]
    if {![dict get $b awake]} { if {$gap > 1000} return; dict set st boss awake 1 }
    # (half beaten, it is in a hurry)
    set angry [expr {[dict get $b hp] * 2 <= $BOSS}]
    foreach {all spit} $CYCLE break
    set was [dict get $b t]
    set t [expr {$was + $DT * (1 + 0.3 * $angry)}]
    if {$t >= $all} {
        set t [expr {$t - $all}]
        dict set st boss took 0
        dict set st boss round [expr {[dict get $b round] + 1}]
        # there is always something to shoot with
        if {[dict get $st atp] < 4} {
            set c0 [expr {int([dict get $b x] / 48)}]
            foreach key [dict keys [dict get $st taken]] { foreach {c r} [split $key ,] break; if {$c < $c0 && $c > $c0 - 24 && [at $c $r] eq "o"} { dict unset st taken $key } }
        }
    }
    dict set st boss t $t
    if {$was < $spit && $t >= $spit} {
        set n [dict get $st boss round]
        for {set i 0} {$i < 3 + 2 * $angry} {incr i} {
            dict incr st ids
            dict lappend st frags [dict create id [dict get $st ids] x [expr {[dict get $b x] - 6}] y [expr {[dict get $b y] - 110.0}] vx [expr {-150.0 - 125 * $i - ($n * 53) % 90}] vy -520.0]
        }
        lappend ev [list spit [dict get $b x] [expr {[dict get $b y] - 110}]]
    }
    if {[boss_does $st] ne "open"} return
    # it pulls; ducked, one holds on. In its mouth one is hurt, and thrown back
    if {![dict get $st down] && $gap < 800} {
        set x [expr {[dict get $st x] + $SUCK * $DT}]
        if {[Room $st $x [dict get $st y] [High $st]]} { dict set st x $x }
    }
    if {[dict get $b x] - [dict get $st x] < $HALF + 5} { Hurt st ev; if {[dict get $st mode] eq "play"} { dict set st vx -520.0 } }
}

# What it spits: pieces of protein, that fall.
proc ::kinesinquest::rules::Frags {var evar} {
    upvar 1 $var st $evar ev
    foreach name {DT HALF} { variable $name }
    set on {}
    set hit 0
    foreach f [dict get $st frags] {
        set vy [expr {[dict get $f vy] + 1100 * $DT}]
        set x [expr {[dict get $f x] + [dict get $f vx] * $DT}]
        set y [expr {[dict get $f y] + $vy * $DT}]
        if {[Solid $st [expr {int(floor($x / 48))}] [expr {int(floor($y / 48))}]] || $y > 760} { lappend ev [list poof $x $y]; continue }
        if {abs($x - [dict get $st x]) < $HALF + 11 && $y > [dict get $st y] - [High $st] - 8 && $y < [dict get $st y] + 8} { set hit 1; continue }
        foreach {k v} [list x $x y $y vy $vy] { dict set f $k $v }
        lappend on $f
    }
    dict set st frags $on
    if {$hit} { Hurt st ev }
}

# A shot at it: it counts when the mouth is open.
proc ::kinesinquest::rules::Struck {var x y evar} {
    upvar 1 $var st $evar ev
    if {[boss_does $st] ne "open" || $y < [dict get $st boss y] - 150} { lappend ev [list clang $x $y]; return }
    set left [expr {[dict get $st boss hp] - 1}]
    dict set st boss hp $left
    # (two in one round, and it shuts)
    dict set st boss took [expr {[dict get $st boss took] + 1}]
    if {[dict get $st boss took] == 2} { variable CYCLE; dict set st boss t [lindex $CYCLE 4]; dict set st boss took 0 }
    lappend ev [list bosshit $x $y $left]
    if {$left > 0} return
    dict set st frags {}
    Points st 1000
    lappend ev [list bossdead [dict get $st boss x] [dict get $st boss y]]
}

# --- how it went --------------------------------------------------------------------------------------------------

proc ::kinesinquest::rules::result {st} {
    set found [llength [dict get $st secrets]]
    set medal none
    if {[dict get $st delivered]} {
        set medal bronze
        if {$found >= 2} { set medal silver }
        if {$found >= 3 && [dict get $st lost] == 0} { set medal gold }
    }
    dict create score [dict get $st score] medal $medal found $found lost [dict get $st lost] seconds [expr {int([dict get $st t])}] delivered [dict get $st delivered]
}

package provide kinesinquest::rules 0.1.0
