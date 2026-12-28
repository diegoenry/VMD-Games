# druginvaders::rules - what happens (pure Tcl): one run is a dict, moved on by step, which
# says what happened. The same seed and the same keys give the same run. x right, y down,
# in the field of 1280 x 720; a step is 1/60 s.
#
# Events: {fire slot} {right id kind x y points} {wrong id kind x y drug} {bossright x y}
# {bosswrong x y drug} {graze x y} {hit x y} {lost} {dash x y} {blast} {full} {charge id}
# {shoot kind x y} {beam id} {dive id} {twin x y} {slow} {virion x y} {capsule drug x y}
# {took drug slot} {announce attack} {mutate kind} {rage} {bossdown x y} {row mult}
# {enter kind} {clear bonus} {won}

package require Tcl 8.6-
package require druginvaders::targets 0.1
package require druginvaders::stages 0.1

namespace eval ::druginvaders::rules {
    namespace export fresh put go again step result
    namespace import ::druginvaders::targets::of ::druginvaders::targets::boss
    variable DT [expr {1.0 / 60}]
    variable SLOTS {X Y A B}
    # by level: Cadet, Pilot, Ace
    variable HEARTS {5 4 3}
    variable PACE {0.72 1.0 1.18}      ;# how fast what they fire is
    variable CALM {1.55 1.0 0.78}      ;# how long between two attacks
    variable BOSSHP {56 76 96}
    variable SHIP 440.0
    variable SHOT 960.0
    variable COOL 0.15
    variable JAM 0.5                   ;# after a wrong drug nothing fires so long: no gain in firing all
    variable AIR 7                     ;# shots in the air at once
    variable BODY 10                   ;# the part of the ship that can be hit
    variable NEAR 34                   ;# how close a miss scores
    variable HALF 38                   ;# half a protein
    variable BIG 92                    ;# half a boss
    variable FULL 14.0                 ;# right hits for a blast
    variable TWINS 5                   ;# the most DHFR adds to a wave
}

proc ::druginvaders::rules::Rnd {stVar} {
    upvar 1 $stVar st
    dict set st rng [expr {([dict get $st rng] * 1103515245 + 12345) % 2147483648}]
    expr {([dict get $st rng] >> 8) / 8388608.0}
}
proc ::druginvaders::rules::Pick {stVar list} {
    upvar 1 $stVar st
    lindex $list [expr {int([Rnd st] * [llength $list])}]
}
proc ::druginvaders::rules::Shuffled {stVar list} {
    upvar 1 $stVar st
    set out {}
    while {[llength $list]} {
        set i [expr {int([Rnd st] * [llength $list])}]
        lappend out [lindex $list $i]
        set list [lreplace $list $i $i]
    }
    return $out
}
proc ::druginvaders::rules::NextId {stVar} { upvar 1 $stVar st; dict incr st ids; dict get $st ids }

# A run at level 0 to 2, before its first stage.
proc ::druginvaders::rules::fresh {level seed} {
    variable HEARTS
    set st [dict create level $level rng [expr {($seed * 7919 + 17) % 2147483648}] ids 0 mode brief stage 0 \
        slots {X {} Y {} A {} B {}} hearts [lindex $HEARTS $level] lost 0 score 0 row 0 best 0 mult 1 \
        blast 0.0 retries 0 right 0 wrong 0 time 0.0 grazes 0 kills 0 known {}]
    Prepare st
    return $st
}

# A stage laid out, waiting to be begun.
proc ::druginvaders::rules::Prepare {stVar} {
    upvar 1 $stVar st
    set st [dict merge $st [dict create mode brief t 0.0 x 640.0 y 590.0 safe 0.0 dash 0.0 dashx 0 dashy 0 rest 0.0 \
        slow 0.0 cool 0.0 jam 0.0 vx 0.0 enemies {} shots {} bullets {} capsules {} boss {} coming {} gap 1.5 supply 6.0 \
        twins 0 clean 1 total 0 held {}]]
    set s [::druginvaders::stages::numbered [dict get $st stage]]
    dict set st plan $s
    Preload st
}

# Drugs put on their buttons by the game: all for a Cadet and for a boss, else those of
# pairs met for the first time; what is there and still useful stays where it is.
proc ::druginvaders::rules::Preload {stVar} {
    variable SLOTS
    upvar 1 $stVar st
    set s [dict get $st plan]
    set need [lmap k [dict get $s kinds] { of $k drug }]
    if {[dict exists $s boss]} { set need [linsert $need 0 [of [dict get $s boss] drug]] }
    set first [lmap k [::druginvaders::stages::fresh [dict get $st stage]] { of $k drug }]
    set slots [dict get $st slots]
    foreach b $SLOTS { if {[dict get $slots $b] ni $need} { dict set slots $b "" } }
    if {[dict get $st level] == 0 || [dict exists $s boss]} { set put $need } else { set put $first }
    foreach drug $put {
        if {$drug in [dict values $slots]} continue
        foreach b $SLOTS { if {[dict get $slots $b] eq ""} { dict set slots $b $drug; break } }
    }
    dict set st slots $slots
}

# A drug put on a button, before a stage; one that was on another changes places.
proc ::druginvaders::rules::put {stVar slot drug} {
    variable SLOTS
    upvar 1 $stVar st
    if {[dict get $st mode] ne "brief"} { error "a drug is loaded before a stage" }
    if {$slot ni $SLOTS} { error "no button \"$slot\": [join $SLOTS {, }]" }
    if {$drug ni [::druginvaders::stages::known [dict get $st stage]]} { error "no drug \"$drug\" is known yet" }
    foreach b $SLOTS { if {[dict get $st slots $b] eq $drug} { dict set st slots $b [dict get $st slots $slot] } }
    dict set st slots $slot $drug
}

# The stage begun.
proc ::druginvaders::rules::go {stVar} {
    variable BOSSHP
    upvar 1 $stVar st
    if {[dict get $st mode] eq "clear"} { dict incr st stage; Prepare st; return }
    if {[dict get $st mode] ne "brief"} { error "the stage is on already" }
    set s [dict get $st plan]
    dict set st mode play
    dict set st gap [expr {[dict get $s gap] + 1.6}]
    if {[dict exists $s boss]} {
        set hp [lindex $BOSSHP [dict get $st level]]
        dict set st boss [dict create kind [dict get $s boss] x 640.0 y -120.0 t 0.0 hp $hp max $hp phase 1 \
            inv 1.6 attack "" at 0.0 next 2.6 turn 0 mutated 0 helpers 7.0 drop 0.0]
        dict set st total 0
        return
    }
    # squads of one kind come in together; their places are mixed
    set n [expr {[dict get $s rows] * [dict get $s cols]}]
    set places {}
    for {set i 0} {$i < $n} {incr i} { lappend places $i }
    set places [Shuffled st $places]
    set kinds [dict get $s kinds]
    set squads [expr {max([llength $kinds], int(ceil($n / 5.0)))}]
    set order {}
    while {[llength $order] < $squads} { lappend order {*}[Shuffled st $kinds] }
    set coming {}
    set i 0
    for {set q 0} {$q < $squads} {incr q} {
        set size [expr {($n - $i) / ($squads - $q)}]
        set way [expr {int([Rnd st] * [::druginvaders::stages::ways])}]
        for {set k 0} {$k < $size} {incr k; incr i} {
            lappend coming [list [expr {0.5 + $q * 1.9 + $k * 0.25}] [lindex $order $q] [lindex $places $i] $way]
        }
    }
    dict set st coming $coming
    dict set st total $n
}

# A lost run gone on with, from the start of its stage: all hearts, half the points.
proc ::druginvaders::rules::again {stVar} {
    variable HEARTS
    upvar 1 $stVar st
    if {[dict get $st mode] ne "over"} { error "the run is not lost" }
    dict incr st retries
    dict set st score [expr {[dict get $st score] / 2}]
    dict set st hearts [lindex $HEARTS [dict get $st level]]
    Broken st
    # (a boss has its first drug again, and the mutant's is not aboard)
    foreach b [dict keys [dict get $st slots]] { if {[dict get $st slots $b] ni [::druginvaders::stages::known [dict get $st stage]]} { dict set st slots $b "" } }
    Prepare st
}

# The sideways sway of the formation.
proc ::druginvaders::rules::Sway {t} { expr {92.0 * sin($t * 0.7)} }

proc ::druginvaders::rules::Home {stVar e} {
    upvar 1 $stVar st
    set slot [dict get $e slot]
    if {[dict get $e side]} {
        foreach {x y} [lindex $::druginvaders::stages::SIDES $slot] break
        return [list [expr {$x + 24 * sin([dict get $st t] * 1.3 + $slot)}] [expr {$y + 10 * cos([dict get $st t] * 1.7 + $slot)}]]
    }
    set s [dict get $st plan]
    ::druginvaders::stages::spot $slot [dict get $s rows] [dict get $s cols] [Sway [dict get $st t]]
}

proc ::druginvaders::rules::AddEnemy {stVar kind slot way side mode} {
    upvar 1 $stVar st
    set id [NextId st]
    dict set st enemies $id [dict create kind $kind slot $slot way $way side $side mode $mode t 0.0 x -200.0 y -200.0 \
        fromx 0.0 fromy 0.0 aim 0.0 left 0 wait 0.0 alone 0.0 seen 0]
    return $id
}

proc ::druginvaders::rules::AddBullet {stVar kind x y vx vy r} {
    upvar 1 $stVar st
    dict lappend st bullets [dict create id [NextId st] kind $kind x $x y $y vx $vx vy $vy r $r t 0.0 near 0]
}

# A shot at the ship, turned by an angle (degrees).
proc ::druginvaders::rules::Aimed {stVar kind x y speed turn r} {
    variable PACE
    upvar 1 $stVar st
    set v [expr {$speed * [lindex $PACE [dict get $st level]]}]
    set a [expr {atan2([dict get $st y] - $y, [dict get $st x] - $x) + $turn * 0.017453293}]
    AddBullet st $kind $x $y [expr {$v * cos($a)}] [expr {$v * sin($a)}] $r
}

# Points, times the multiplier of the row.
proc ::druginvaders::rules::Points {stVar n} {
    upvar 1 $stVar st
    set p [expr {$n * [dict get $st mult]}]
    dict incr st score $p
    return $p
}

proc ::druginvaders::rules::Charge {stVar evVar by} {
    variable FULL
    upvar 1 $stVar st $evVar ev
    set was [dict get $st blast]
    dict set st blast [expr {min($FULL, $was + $by)}]
    if {$was < $FULL && [dict get $st blast] >= $FULL} { lappend ev full }
}

proc ::druginvaders::rules::Row {stVar evVar} {
    upvar 1 $stVar st $evVar ev
    dict incr st row
    set row [dict get $st row]
    if {$row > [dict get $st best]} { dict set st best $row }
    set m [expr {min(8, 1 + $row / 4)}]
    if {$m != [dict get $st mult]} { dict set st mult $m; lappend ev [list row $m] }
}
proc ::druginvaders::rules::Jam {stVar} { variable JAM; upvar 1 $stVar st; dict set st jam $JAM }
proc ::druginvaders::rules::Broken {stVar} { upvar 1 $stVar st; dict set st row 0; dict set st mult 1 }

# The ship is hit, unless it is safe.
proc ::druginvaders::rules::Hurt {stVar evVar} {
    upvar 1 $stVar st $evVar ev
    if {[dict get $st safe] > 0 || [dict get $st dash] > 0 || [dict get $st mode] ne "play"} { return 0 }
    dict incr st hearts -1
    dict incr st lost
    dict set st clean 0
    dict set st safe 2.0
    Broken st
    lappend ev [list hit [dict get $st x] [dict get $st y]]
    if {[dict get $st hearts] <= 0} { dict set st mode over; lappend ev lost }
    return 1
}

proc ::druginvaders::rules::Kill {stVar evVar id} {
    upvar 1 $stVar st $evVar ev
    set e [dict get $st enemies $id]
    dict unset st enemies $id
    dict incr st kills
    set n [expr {[dict get $e mode] in {dive enter} ? 150 : 100}]
    set p [Points st $n]
    lappend ev [list right $id [dict get $e kind] [dict get $e x] [dict get $e y] $p]
    if {[dict get $e kind] ni [dict get $st known]} { dict lappend st known [dict get $e kind] }
}

# One step. in: {mx my fire {buttons held} dodge 0|1 blast 0|1}; dodge and blast as pressed.
proc ::druginvaders::rules::step {stVar in} {
    variable DT
    upvar 1 $stVar st
    set ev {}
    if {[dict get $st mode] ne "play"} { return $ev }
    dict set st t [expr {[dict get $st t] + $DT}]
    dict set st time [expr {[dict get $st time] + $DT}]
    Ship st ev $in
    Arrivals st ev
    Enemies st ev
    if {[dict get $st boss] ne ""} { Boss st ev }
    Attack st ev
    Bullets st ev
    Shots st ev
    Capsules st ev
    if {[dict get $st mode] eq "play" && [dict get $st boss] eq "" && ![dict size [dict get $st enemies]] && ![llength [dict get $st coming]]} { Cleared st ev }
    return $ev
}

proc ::druginvaders::rules::Cleared {stVar evVar} {
    variable HEARTS
    upvar 1 $stVar st $evVar ev
    set bonus [expr {500 + 500 * [dict get $st clean]}]
    dict incr st score $bonus
    dict set st bullets {}
    dict set st shots {}
    dict set st capsules {}
    if {[dict exists [dict get $st plan] boss] && [dict get $st hearts] < [lindex $HEARTS [dict get $st level]]} { dict incr st hearts }
    lappend ev [list clear $bonus]
    if {[dict get $st stage] + 1 >= [::druginvaders::stages::count]} { dict set st mode won; lappend ev won } else { dict set st mode clear }
}

proc ::druginvaders::rules::Ship {stVar evVar in} {
    variable DT
    variable SHIP
    variable COOL
    variable AIR
    variable FULL
    variable SLOTS
    upvar 1 $stVar st $evVar ev
    foreach k {safe dash rest slow cool jam} { dict set st $k [expr {max(0.0, [dict get $st $k] - $DT)}] }
    set mx [dict get $in mx]
    set my [dict get $in my]
    set long [expr {hypot($mx, $my)}]
    if {$long > 1} { set mx [expr {$mx / $long}]; set my [expr {$my / $long}] }
    if {[dict get $in dodge] && [dict get $st rest] <= 0} {
        dict set st dash 0.24
        dict set st rest 0.75
        # (standing still: sideways, to the side with more room)
        if {$long < 0.2} { set dx [lindex {1 -1} [expr {[dict get $st x] > 640}]]; set dy 0 } else { set dx [expr {$mx / $long}]; set dy [expr {$my / $long}]; if {$long > 1} { set dx $mx; set dy $my } }
        dict set st dashx $dx
        dict set st dashy $dy
        lappend ev [list dash [dict get $st x] [dict get $st y]]
    }
    if {[dict get $st dash] > 0} {
        set vx [expr {[dict get $st dashx] * 1050.0}]
        set vy [expr {[dict get $st dashy] * 1050.0}]
    } else {
        set v [expr {$SHIP * ([dict get $st slow] > 0 ? 0.5 : 1.0)}]
        set vx [expr {$mx * $v}]
        set vy [expr {$my * $v}]
    }
    dict set st vx $vx
    dict set st x [expr {min(1236.0, max(44.0, [dict get $st x] + $vx * $DT))}]
    dict set st y [expr {min(622.0, max(400.0, [dict get $st y] + $vy * $DT))}]
    # the button pressed last is the one that fires
    set fire [dict get $in fire]
    set held [dict get $st held]
    set held [lmap b $held { if {$b ni $fire} continue; set b }]
    foreach b $fire { if {$b ni $held} { lappend held $b; dict set st cool [expr {min([dict get $st cool], 0.05)}] } }
    dict set st held $held
    set b [lindex $held end]
    if {$b ne "" && [dict get $st slots $b] ne "" && [dict get $st cool] <= 0 && [dict get $st jam] <= 0 && [llength [dict get $st shots]] < $AIR} {
        dict lappend st shots [dict create id [NextId st] x [dict get $st x] y [expr {[dict get $st y] - 34}] drug [dict get $st slots $b] slot $b]
        dict set st cool $COOL
        lappend ev [list fire $b]
    }
    if {[dict get $in blast] && [dict get $st blast] >= $FULL} {
        dict set st blast 0.0
        lappend ev blast
        dict set st bullets {}
        foreach id [dict keys [dict get $st enemies]] {
            if {[dict get $st enemies $id seen]} { Kill st ev $id }
        }
        if {[dict get $st boss] ne "" && [dict get $st boss inv] <= 0} { BossLoses st ev [expr {0.14 * [dict get $st boss max]}] }
    }
}

proc ::druginvaders::rules::Arrivals {stVar evVar} {
    upvar 1 $stVar st $evVar ev
    set later {}
    foreach c [dict get $st coming] {
        foreach {at kind slot way} $c break
        if {[dict get $st t] >= $at} { AddEnemy st $kind $slot $way 0 enter; lappend ev [list enter $kind] } else { lappend later $c }
    }
    dict set st coming $later
}

proc ::druginvaders::rules::Enemies {stVar evVar} {
    variable DT
    variable BODY
    variable TWINS
    variable PACE
    upvar 1 $stVar st $evVar ev
    set sx [dict get $st x]
    set sy [dict get $st y]
    set pace [lindex $PACE [dict get $st level]]
    foreach {id e} [dict get $st enemies] {
        set t [expr {[dict get $e t] + $DT}]
        foreach {hx hy} [Home st $e] break
        set x [dict get $e x]
        set y [dict get $e y]
        switch [dict get $e mode] {
            enter {
                set u [expr {$t / 2.1}]
                if {$u >= 1} { dict set e mode hold; set t 0.0; set x $hx; set y $hy } else {
                    foreach {x y} [::druginvaders::stages::curve [dict get $e way] [expr {$u * (1.35 - 0.35 * $u)}] $hx $hy] break
                }
            }
            hold {
                set x $hx
                set y $hy
                if {[dict get $e kind] eq "dhfr"} {
                    dict set e alone [expr {[dict get $e alone] + $DT}]
                    if {[dict get $e alone] > 7.5 / $pace && [dict get $st twins] < $TWINS && ![dict get $e side]} {
                        dict set e alone 0.0
                        set free [FreePlace st]
                        if {$free ne ""} {
                            dict incr st twins
                            set twin [AddEnemy st dhfr $free 0 0 back]
                            foreach {k v} [list fromx $x fromy $y x $x y $y seen 1] { dict set st enemies $twin $k $v }
                            lappend ev [list twin $x $y]
                        }
                    }
                }
            }
            back {
                # from where it is to its place
                set u [expr {$t / 1.1}]
                if {$u >= 1} { dict set e mode hold; set t 0.0; set x $hx; set y $hy } else {
                    set s [expr {$u * $u * (3 - 2 * $u)}]
                    set x [expr {[dict get $e fromx] + ($hx - [dict get $e fromx]) * $s}]
                    set y [expr {[dict get $e fromy] + ($hy - [dict get $e fromy]) * $s}]
                }
            }
            dive {
                # a moment's wind-up, then down past where the ship was
                if {$t < 0.45} {
                    set x [expr {[dict get $e fromx] + 5 * sin($t * 60)}]
                    set y [expr {[dict get $e fromy] - 26 * sin($t / 0.45 * 1.5708)}]
                    dict set e aim $sx
                } else {
                    set v [expr {(300 + 300 * min(1.0, $t - 0.45)) * $pace}]
                    set y [expr {$y + $v * $DT}]
                    set x [expr {$x + max(-260.0 * $pace, min(260.0 * $pace, ([dict get $e aim] - $x) * 2.4)) * $DT}]
                    if {$y > 780} { dict set e mode back; set t 0.0; dict set e fromx $x; dict set e fromy -70.0; set y -70.0 }
                }
            }
            beam {
                # over the ship, a thin line, then the beam
                if {$t < 0.55} { set x [expr {$x + max(-520.0, min(520.0, ([dict get $e aim] - $x) * 8)) * $DT}] }
                if {$t >= 1.05 && $t - $DT < 1.05} { lappend ev [list beam $id] }
                if {$t >= 1.05 && $t < 1.6 && abs($sx - $x) < 24 + $BODY && $sy > $y} { Hurt st ev }
                if {$t >= 1.75} { dict set e mode back; set t 0.0; dict set e fromx $x; dict set e fromy $y }
            }
            burst {
                set x $hx
                set y $hy
                dict set e wait [expr {[dict get $e wait] - $DT}]
                if {[dict get $e wait] <= 0} {
                    Aimed st dart $x [expr {$y + 30}] 430 [expr {([Rnd st] - 0.5) * 8}] 6
                    lappend ev [list shoot dart $x $y]
                    dict set e wait 0.1
                    dict incr e left -1
                    if {[dict get $e left] <= 0} { dict set e mode hold; set t 0.0 }
                }
            }
        }
        dict set e t $t
        dict set e x $x
        dict set e y $y
        dict set e seen [expr {$x > -20 && $x < 1300 && $y > -20 && $y < 660}]
        dict set st enemies $id $e
        if {hypot($x - $sx, $y - $sy) < 34 + $BODY} { Hurt st ev }
    }
}

proc ::druginvaders::rules::FreePlace {stVar} {
    upvar 1 $stVar st
    set s [dict get $st plan]
    if {![dict exists $s rows]} { return "" }
    set taken [lmap c [dict get $st coming] { lindex $c 2 }]
    foreach {id e} [dict get $st enemies] { lappend taken [dict get $e slot] }
    set free {}
    for {set i 0} {$i < [dict get $s rows] * [dict get $s cols]} {incr i} { if {$i ni $taken} { lappend free $i } }
    Pick st $free
}

# Now and then one of those in their places does what its kind does.
proc ::druginvaders::rules::Attack {stVar evVar} {
    variable DT
    variable CALM
    upvar 1 $stVar st $evVar ev
    dict set st gap [expr {[dict get $st gap] - $DT}]
    if {[dict get $st gap] > 0 || [dict get $st mode] ne "play"} return
    set base [expr {[dict get $st plan gap] * [lindex $CALM [dict get $st level]]}]
    # (a wave that lasts gets quicker: up to twice)
    set hurry [expr {max(0.5, 1.15 - [dict get $st t] / 70.0)}]
    dict set st gap [expr {$base * $hurry * (0.7 + 0.6 * [Rnd st])}]
    set able {}
    foreach {id e} [dict get $st enemies] { if {[dict get $e mode] eq "hold" && [dict get $e kind] ne "dhfr"} { lappend able $id } }
    if {![llength $able]} return
    set id [Pick st $able]
    set e [dict get $st enemies $id]
    set x [dict get $e x]
    set y [expr {[dict get $e y] + 30}]
    switch [dict get $e kind] {
        abl { Aimed st phosphate $x $y 270 0 9; lappend ev [list shoot phosphate $x $y] }
        egfr { foreach a {-15 0 15} { Aimed st phosphate $x $y 270 $a 9 }; lappend ev [list shoot phosphate $x $y] }
        hivpr { Aimed st peptide $x $y 250 0 10; lappend ev [list shoot peptide $x $y] }
        a2a { Aimed st adenosine $x $y 150 0 24; lappend ev [list shoot adenosine $x $y] }
        na { foreach a {-1 1} { AddBullet st virion $x $y [expr {60 * $a}] 105 15 }; lappend ev [list shoot virion $x $y] }
        er { dict set st enemies $id [dict merge $e [dict create mode dive t 0.0 fromx $x fromy [dict get $e y]]]; lappend ev [list dive $id] }
        pde5 { dict set st enemies $id [dict merge $e [dict create mode beam t 0.0 aim [dict get $st x]]]; lappend ev [list charge $id] }
        ache { dict set st enemies $id [dict merge $e [dict create mode burst t 0.0 left 4 wait 0.25]]; lappend ev [list charge $id] }
    }
}

proc ::druginvaders::rules::Bullets {stVar evVar} {
    variable DT
    variable BODY
    variable NEAR
    upvar 1 $stVar st $evVar ev
    set sx [dict get $st x]
    set sy [dict get $st y]
    set list [dict get $st bullets]
    dict set st bullets {}
    set kept {}
    foreach b $list {
        set t [expr {[dict get $b t] + $DT}]
        set vx [dict get $b vx]
        set x [expr {[dict get $b x] + $vx * $DT}]
        set y [expr {[dict get $b y] + [dict get $b vy] * $DT}]
        if {[dict get $b kind] eq "virion"} { set x [expr {$x + 70 * cos($t * 2.6) * $DT}]; if {$t > 0.8} { dict set b vx [expr {$vx * 0.97}] } }
        if {$x < -40 || $x > 1320 || $y > 690 || $y < -60} continue
        dict set b t $t
        dict set b x $x
        dict set b y $y
        if {[dict get $b kind] eq "peptide" && $t > 0.7} {
            # cut in two
            set a [expr {atan2([dict get $b vy], $vx)}]
            set v [expr {hypot([dict get $b vy], $vx) * 1.12}]
            foreach turn {-0.36 0.36} { AddBullet st half $x $y [expr {$v * cos($a + $turn)}] [expr {$v * sin($a + $turn)}] 7 }
            continue
        }
        set d [expr {hypot($x - $sx, $y - $sy) - [dict get $b r]}]
        if {$d < $BODY} {
            if {[dict get $b kind] eq "adenosine"} {
                if {[dict get $st dash] <= 0 && [dict get $st safe] <= 0} { dict set st slow 2.0; lappend ev slow; continue }
            } elseif {[Hurt st ev]} continue
        }
        if {$d < $NEAR && ![dict get $b near] && [dict get $st safe] <= 0} {
            dict set b near 1
            dict incr st grazes
            Points st 25
            Charge st ev 0.25
            lappend ev [list graze $x $y]
        }
        lappend kept $b
    }
    dict lappend st bullets {*}$kept
}

proc ::druginvaders::rules::Shots {stVar evVar} {
    variable DT
    variable SHOT
    variable HALF
    variable BIG
    upvar 1 $stVar st $evVar ev
    set list [dict get $st shots]
    set flying {}
    foreach s $list {
        set x [dict get $s x]
        set y [expr {[dict get $s y] - $SHOT * $DT}]
        if {$y < -20} continue
        dict set s y $y
        set drug [dict get $s drug]
        # a small virus stops any drug
        set i 0
        set gone 0
        foreach b [dict get $st bullets] {
            if {[dict get $b kind] eq "virion" && abs([dict get $b x] - $x) < 24 && abs([dict get $b y] - $y) < 26} {
                dict set st bullets [lreplace [dict get $st bullets] $i $i]
                Points st 20
                lappend ev [list virion [dict get $b x] [dict get $b y]]
                set gone 1
                break
            }
            incr i
        }
        if {$gone} continue
        # the lowest protein in the way
        set struck ""
        set low -100
        foreach {id e} [dict get $st enemies] {
            if {abs([dict get $e x] - $x) <= $HALF && abs([dict get $e y] - $y) <= $HALF && [dict get $e y] > $low} { set struck $id; set low [dict get $e y] }
        }
        if {$struck ne ""} { Struck st ev $struck $drug $x $y; continue }
        if {[dict get $st boss] ne ""} {
            set b [dict get $st boss]
            if {hypot([dict get $b x] - $x, [dict get $b y] - $y) < $BIG} { BossStruck st ev $drug $x $y; continue }
        }
        lappend flying $s
    }
    dict set st shots $flying
}

proc ::druginvaders::rules::Struck {stVar evVar id drug x y} {
    upvar 1 $stVar st $evVar ev
    set kind [dict get $st enemies $id kind]
    if {[of $kind drug] eq $drug} {
        dict incr st right
        Row st ev
        Kill st ev $id
        Charge st ev 1
        return
    }
    dict incr st wrong
    Broken st
    Jam st
    dict set st enemies $id alone 0.0
    lappend ev [list wrong $id $kind $x $y $drug]
}

# --- the bosses -------------------------------------------------------------------------------

# The drug a boss gives way to now.
proc ::druginvaders::rules::bossdrug {b} {
    set kind [dict get $b kind]
    if {[dict get $b mutated]} { return [boss $kind then] }
    of $kind drug
}

proc ::druginvaders::rules::BossStruck {stVar evVar drug x y} {
    upvar 1 $stVar st $evVar ev
    set b [dict get $st boss]
    if {[dict get $b inv] > 0} { lappend ev [list bosswrong $x $y ""]; return }
    if {[bossdrug $b] ne $drug} {
        dict incr st wrong
        Broken st
        Jam st
        lappend ev [list bosswrong $x $y $drug]
        return
    }
    dict incr st right
    Row st ev
    Points st 10
    Charge st ev 0.2
    lappend ev [list bossright $x $y]
    BossLoses st ev 1
}

proc ::druginvaders::rules::BossLoses {stVar evVar n} {
    upvar 1 $stVar st $evVar ev
    set b [dict get $st boss]
    set hp [expr {[dict get $b hp] - $n}]
    set half [expr {[dict get $b max] * 0.55}]
    if {![dict get $b mutated] && $hp <= $half} {
        set hp $half
        foreach {k v} {mutated 1 phase 2 inv 2.4 attack "" next 3.2 drop 1.5} { dict set b $k $v }
        dict set st bullets {}
        lappend ev [list mutate [dict get $b kind]]
    } elseif {[dict get $b phase] == 2 && $hp <= [dict get $b max] * 0.22} {
        dict set b phase 3
        lappend ev rage
    }
    dict set b hp $hp
    dict set st boss $b
    if {$hp > 0} return
    Points st 1000
    dict set st bullets {}
    lappend ev [list bossdown [dict get $b x] [dict get $b y]]
    dict set st boss ""
    foreach id [dict keys [dict get $st enemies]] { Kill st ev $id }
}

proc ::druginvaders::rules::Boss {stVar evVar} {
    variable DT
    variable CALM
    variable PACE
    variable BODY
    variable BIG
    upvar 1 $stVar st $evVar ev
    set b [dict get $st boss]
    set level [dict get $st level]
    set t [expr {[dict get $b t] + $DT}]
    dict set b t $t
    dict set b inv [expr {max(0.0, [dict get $b inv] - $DT)}]
    set s [expr {min(1.0, $t / 1.6)}]
    set s [expr {$s * $s * (3 - 2 * $s)}]
    dict set b x [expr {640 + $s * 300 * sin(($t - 1.6) * 0.55 * ($t > 1.6))}]
    dict set b y [expr {-120 + $s * 325 + 26 * sin($t * 1.2) * $s}]
    set x [dict get $b x]
    set y [expr {[dict get $b y] + 40}]
    if {[dict get $b attack] eq ""} {
        dict set b next [expr {[dict get $b next] - $DT}]
        if {[dict get $b next] <= 0} {
            set all [boss [dict get $b kind] attacks]
            set n [expr {[dict get $b phase] == 1 ? 2 : 3}]
            dict set b attack [lindex $all [expr {[dict get $b turn] % $n}]]
            dict incr b turn
            dict set b at 0.0
            lappend ev [list announce [dict get $b attack]]
        }
    } else {
        set was [dict get $b at]
        set at [expr {$was + $DT}]
        dict set b at $at
        # (0.6 s of glow before each)
        set over [Pattern st ev [dict get $b attack] [expr {$was - 0.6}] [expr {$at - 0.6}] $x $y]
        if {$over} {
            dict set b attack ""
            dict set b next [expr {[lindex {0 1.5 1.15 0.7} [dict get $b phase]] * [lindex $CALM $level]}]
        }
    }
    # helpers, for the other three buttons
    dict set b helpers [expr {[dict get $b helpers] - $DT}]
    if {[dict get $b helpers] <= 0} {
        dict set b helpers 9.0
        set taken [lmap {id e} [dict get $st enemies] { dict get $e slot }]
        foreach slot {0 1 2 3} way {4 5 4 5} {
            if {$slot in $taken || [llength $taken] >= 3} continue
            lappend taken $slot
            AddEnemy st [Pick st [dict get $st plan kinds]] $slot $way 1 enter
        }
    }
    # the second drug, until it is taken
    if {[dict get $b mutated] && [boss [dict get $b kind] then] ni [dict values [dict get $st slots]]} {
        dict set b drop [expr {[dict get $b drop] - $DT}]
        if {[dict get $b drop] <= 0} {
            dict set b drop 6.0
            Drop st ev [boss [dict get $b kind] then] $x [expr {$y + 40}]
        }
    }
    dict set st boss $b
    if {hypot($x - [dict get $st x], [dict get $b y] - [dict get $st y]) < $BIG + $BODY} { Hurt st ev }
}

# What an attack fires between two moments after its glow; 1 when it is over.
proc ::druginvaders::rules::Pattern {stVar evVar name from to x y} {
    variable PACE
    upvar 1 $stVar st $evVar ev
    set v [lindex $PACE [dict get $st level]]
    switch $name {
        volley { foreach {first every times} {0.0 0.38 3} break }
        fan { foreach {first every times} {0.0 0.55 3} break }
        ring { foreach {first every times} {0.0 0.75 2} break }
        virions { foreach {first every times} {0.0 0.22 6} break }
        sweep { foreach {first every times} {0.0 0.085 22} break }
        spiral { foreach {first every times} {0.0 0.06 36} break }
    }
    for {set i 0} {$i < $times} {incr i} {
        set at [expr {$first + $i * $every}]
        if {$at < $from || $at >= $to} continue
        switch $name {
            volley { foreach a {-9 0 9} { Aimed st phosphate $x $y 330 $a 9 } }
            fan { foreach a {-32 -16 0 16 32} { Aimed st phosphate $x $y 270 $a 9 } }
            ring {
                for {set k 0} {$k < 18} {incr k} {
                    set a [expr {($k + 0.5 * $i) * 0.3490659}]
                    AddBullet st phosphate $x $y [expr {$v * 185 * cos($a)}] [expr {$v * 185 * sin($a)}] 9
                }
            }
            virions { AddBullet st virion $x $y [expr {([Rnd st] - 0.5) * 420}] [expr {90 + 40 * [Rnd st]}] 15 }
            sweep {
                set a [expr {(35 + 110.0 * $i / ($times - 1)) * 0.017453293}]
                AddBullet st phosphate $x $y [expr {$v * 300 * cos($a)}] [expr {$v * 300 * sin($a)}] 9
            }
            spiral {
                foreach half {0 3.14159} { set a [expr {$i * 0.31 + $half}]; AddBullet st phosphate $x $y [expr {$v * 205 * cos($a)}] [expr {$v * 205 * sin($a)}] 9 }
            }
        }
        lappend ev [list shoot [expr {$name eq "virions" ? "virion" : "phosphate"}] $x $y]
    }
    expr {$to > $first + $every * $times}
}

# --- drugs that arrive ------------------------------------------------------------------------

proc ::druginvaders::rules::Drop {stVar evVar drug x y} {
    upvar 1 $stVar st $evVar ev
    dict lappend st capsules [dict create id [NextId st] drug $drug x [expr {max(80.0, min(1200.0, $x))}] y $y]
    lappend ev [list capsule $drug $x $y]
}

# The drugs that something here, or still to come, gives way to.
proc ::druginvaders::rules::needed {st} {
    set out {}
    foreach {id e} [dict get $st enemies] { lappend out [of [dict get $e kind] drug] }
    foreach c [dict get $st coming] { lappend out [of [lindex $c 1] drug] }
    if {[dict get $st boss] ne ""} { lappend out [bossdrug [dict get $st boss]] }
    lsort -unique $out
}

proc ::druginvaders::rules::Capsules {stVar evVar} {
    variable DT
    variable SLOTS
    upvar 1 $stVar st $evVar ev
    set kept {}
    foreach c [dict get $st capsules] {
        dict set c y [expr {[dict get $c y] + 125 * $DT}]
        if {[dict get $c y] > 700} continue
        if {hypot([dict get $c x] - [dict get $st x], [dict get $c y] - [dict get $st y]) > 52} { lappend kept $c; continue }
        set drug [dict get $c drug]
        # its button: the first drug's of the same boss, else one that is of no use now
        set to ""
        set need [needed $st]
        set was ""
        if {[dict get $st boss] ne ""} { set was [of [dict get $st boss kind] drug] }
        foreach b $SLOTS { if {[dict get $st slots $b] in [list $was ""]} { set to $b } }
        if {$to eq ""} { foreach b $SLOTS { if {[dict get $st slots $b] ni $need} { set to $b; break } } }
        if {$to eq ""} { set to X }
        dict set st slots $to $drug
        lappend ev [list took $drug $to]
    }
    dict set st capsules $kept
    # a drug that is not aboard comes by itself
    dict set st supply [expr {[dict get $st supply] - $DT}]
    if {[dict get $st supply] > 0 || [dict get $st boss] ne "" || [llength $kept]} return
    set aboard [dict values [dict get $st slots]]
    foreach drug [needed $st] {
        if {$drug ni $aboard} { dict set st supply 6.0; Drop st ev $drug [expr {200 + 880 * [Rnd st]}] -20; return }
    }
}

# How a run ended: score, medal, share (of hits right, in 100), lost, stage, best (row), retries.
# (a run gone on with after it was lost gives bronze)
proc ::druginvaders::rules::result {st} {
    set hits [expr {[dict get $st right] + [dict get $st wrong]}]
    set share [expr {$hits ? int(100.0 * [dict get $st right] / $hits) : 0}]
    set medal none
    if {[dict get $st mode] eq "won"} {
        set medal bronze
        if {$share >= 80 && ![dict get $st retries]} { set medal silver }
        if {$share >= 90 && $medal eq "silver" && [dict get $st lost] <= 2} { set medal gold }
    }
    dict create score [dict get $st score] medal $medal share $share lost [dict get $st lost] stage [expr {[dict get $st stage] + 1}] best [dict get $st best] retries [dict get $st retries]
}

package provide druginvaders::rules 0.1.0
