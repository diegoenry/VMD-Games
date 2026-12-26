# kinesinquest::view — the level as it is seen: what is near the camera, said to the canvas
# for each picture, and what flies about after an event. Places are the level's, less the
# camera's.

package require Tcl 8.6-
package require kinesinquest::canvas 0.1
package require kinesinquest::rules 0.1
package require kinesinquest::story 0.1

namespace eval ::kinesinquest::view {
    foreach c {Pic Word Stroke Panel} { interp alias {} [namespace current]::$c {} ::kinesinquest::canvas::$c }
    variable Cam 0.0
    variable T 0.0
    variable Fx {}             ;# {what from for x y …}
    variable Shake 0.0
    variable Hit 0.0           ;# the proteasome shows a hit until then
    variable Banner {}         ;# words, words below, until when
    variable Up {}             ;# springs just used: "x" -> until when
    variable Track {}          ;# {name x y width} each, the floors and the actin in few pieces
    variable Tiles {}          ;# {letter column row} each, the rest
    variable Level ""
    variable Met {}            ;# what was announced since the title, or waits to be
    variable Waiting {}
    variable Note {}           ;# what is announced now, since when
    variable NOTE 5.5          ;# seconds for each
}

# The level's pieces: a floor is cut into the longest there are, 8, 4, 2 and 1 tiles.
proc ::kinesinquest::view::scene {n} {
    variable Level $n
    variable Waiting {}
    variable Note {}
    variable Track {}
    variable Tiles {}
    ::kinesinquest::level::use $n
    set wide [::kinesinquest::level::wide]
    # (a track that is to fall apart is in single tiles)
    set falls [lmap t [::kinesinquest::level::things] { lassign $t k c; if {$k ni {X Y}} continue; set c }]
    for {set r 0} {$r < 15} {incr r} {
        for {set c 0} {$c < $wide} {incr c} {
            set k [::kinesinquest::level::at $c $r]
            if {$k eq "."} continue
            if {$k eq "W"} continue
            if {$k ni {= - ~}} { lappend Tiles [list $k $c $r]; continue }
            set n 1
            while {$n < 8 && $c + $n < $wide && [::kinesinquest::level::at [expr {$c + $n}] $r] eq $k} { incr n }
            if {$k eq "="} { set name floor; set sizes {8 4 2 1}; foreach {a b} $falls { if {$c >= $a && $c < $b} { set sizes 1 } elseif {$c < $a && $c + $n > $a} { set n [expr {$a - $c}] } } } elseif {$k eq "~"} { set name sac; set sizes 3 } else { set name actin; set sizes {4 2 1} }
            foreach size $sizes { if {$size <= $n} break }
            lappend Track [list $name$size [expr {$c * 48}] [expr {$r * 48}] [expr {$size * 48}]]
            incr c [expr {$size - 1}]
        }
    }
    foreach thing [::kinesinquest::level::things] { lassign $thing k c r; if {$k in {K G O}} { lappend Tiles [list $k $c $r] } }
}

# At the start of a run, or back at a checkpoint: nothing flies, the camera is there.
proc ::kinesinquest::view::reset {{st ""}} {
    variable Fx {}
    variable Shake 0.0
    variable Banner {}
    variable Up {}
    variable Cam 0.0
    variable Met
    if {$st ne ""} { set Cam [Wanted $st] } else { set Met {} }
}
proc ::kinesinquest::view::Wanted {st} {
    set ahead [expr {90 * [dict get $st face] + 0.25 * [dict get $st vx]}]
    expr {max(0.0, min([::kinesinquest::level::wide] * 48 - 1280.0, [dict get $st x] - 560 + $ahead))}
}

# --- what happened ------------------------------------------------------------------------------------

proc ::kinesinquest::view::Burst {x y colour {for 0.36}} { variable Fx; variable T; lappend Fx [list burst $T $for $x $y $colour] }
proc ::kinesinquest::view::Dust {x y} { variable Fx; variable T; lappend Fx [list dust $T 0.28 $x $y] }
proc ::kinesinquest::view::Rise {x y text colour {size 18}} { variable Fx; variable T; lappend Fx [list rise $T 0.8 $x $y $text $colour $size] }
proc ::kinesinquest::view::Kick {n} { variable Shake; if {![::kinesinquest::drive::calm]} { set Shake [expr {max($Shake, $n)}] } }
proc ::kinesinquest::view::banner {text below for} { variable Banner; variable T; set Banner [list $text $below [expr {$T + $for}]] }

proc ::kinesinquest::view::felt {e st} {
    variable T
    variable Up
    lassign $e what x y n
    switch $what {
        jump - land { Dust $x $y }
        spring { dict set Up $x [expr {$T + 0.25}] }
        atp { Burst $x $y gold 0.22 }
        vesicle { Burst $x $y gold; Rise $x [expr {$y - 30}] "+3 ATP" #ffe08a }
        crust { Burst $x $y gold 0.3; Kick 4 }
        grab { Burst $x $y gold 0.45 }
        loose { Burst $x $y red 0.45; Kick 12 }
        legs { Burst $x $y green 0.45; Rise $x [expr {$y - 50}] "long legs" #b8ffb0 }
        short { Burst $x $y red 0.45; Kick 9 }
        looped { Burst $x [expr {$y - 40}] gold 0.45; Rise $x [expr {$y - 110}] "+$n" #ffe08a 24 }
        boost { Dust $x $y }
        boing { set c [expr {int($x / 48)}]
            set r [expr {int(round($y / 48))}]
            if {[::kinesinquest::level::at $c $r] ne "~"} { incr c [lindex {-1 1} [expr {[::kinesinquest::level::at [expr {$c + 1}] $r] eq "~"}]] }
            while {[::kinesinquest::level::at [expr {$c - 1}] $r] eq "~"} { incr c -1 }
            dict set Up [expr {$c * 48}],[expr {$r * 48}] [expr {$T + 0.16}]; Dust $x $y }
        taxol { Burst $x $y green 0.5; Rise $x [expr {$y - 40}] taxol #b8ffb0 }
        crumble { banner "RUN!" "the track is falling apart" 1.4; Kick 10 }
        spit { Burst $x $y red 0.25 }
        clang { Burst $x $y blue 0.2; Rise $x [expr {$y - 30}] shut #b9c8ee 15 }
        bosshit { variable Hit [expr {$T + 0.18}]; Burst $x $y gold 0.4; Kick 7 }
        bossdead { foreach {a b k} {40 60 red 110 130 gold 70 190 blue 150 40 red 20 150 gold} { Burst [expr {$x + $a}] [expr {$y - $b}] $k 0.7 }; Kick 16; banner "PROTEASOME BEATEN" "+1 000" 2.2 }
        gone { Burst $x $y red 0.3 }
        poof { Burst $x $y blue 0.2 }
        dry { Rise [dict get $st x] [expr {[dict get $st y] - 96}] "no ATP" #ffb0a0 15 }
        tau { Burst $x $y green }
        stomp - down { Burst $x $y red; Rise $x [expr {$y - 26}] +$n #ffd0e0; Kick 5 }
        secret { Burst $x $y blue 0.5; banner "HIDDEN CARGO" "$n of 3" 1.5 }
        check { Burst $x [expr {$y - 60}] green 0.45; Rise $x [expr {$y - 96}] checkpoint #90f0b0 16 }
        die { Burst $x [expr {$y - 20}] red 0.5; Kick 14 }
        back { reset $st }
        won { if {[dict get $st big]} { banner "DELIVERED" "" 2.0 } else { banner "ARRIVED" "but without its cargo" 2.0 } }
    }
}

# --- what is met for the first time ---------------------------------------------------------------------

proc ::kinesinquest::view::Hurts {what} { expr {[lindex [::kinesinquest::story::note $what] 3] ne ""} }

# It is in sight: announced once in a run; what hurts goes first, then the newest.
proc ::kinesinquest::view::Meet {what} {
    variable Met
    variable Waiting
    if {$what in $Met} return
    lappend Met $what
    set i 0
    if {![Hurts $what]} { while {$i < [llength $Waiting] && [Hurts [lindex $Waiting $i]]} { incr i } }
    set Waiting [linsert $Waiting $i $what]
}

# What is announced now, "" for nothing. (Cut short by what hurts, it comes again later.)
proc ::kinesinquest::view::note {} {
    foreach name {T Waiting Note NOTE} { variable $name }
    lassign $Note what since
    set next [lindex $Waiting 0]
    if {$what ne "" && $T - $since < $NOTE} {
        if {$next eq "" || ![Hurts $next] || [Hurts $what] || $T - $since < 1.2} { return $what }
        lappend Waiting $what
    }
    set Waiting [lrange $Waiting 1 end]
    set Note [list $next $T]
    return $next
}

# --- the level ------------------------------------------------------------------------------------------

proc ::kinesinquest::view::level {st dt} {
    foreach name {Cam T Shake Track Tiles Up Hit} { variable $name }
    set want [Wanted $st]
    if {[dict get $st mode] eq "play"} { set Cam [expr {$want + ($Cam - $want) * exp(-7.0 * $dt)}] }
    set Shake [expr {max(0.0, $Shake - 40 * $dt)}]
    if {[dict get $st chase] ne "" && [dict get $st chase hold] <= 0 && [dict get $st mode] eq "play"} { Meet catastrophe; Kick 2 }
    set ox [expr {$Cam + $Shake * sin($T * 71)}]
    set oy [expr {$Shake * cos($T * 53)}]
    Behind $Cam
    foreach piece $Track {
        lassign $piece name x y w
        if {$x + $w < $Cam - 20 || $x > $Cam + 1300} continue
        if {$x < $Cam + 1100 && [string match actin* $name]} { Meet actin }
        if {[string match sac* $name]} {
            if {$x < $Cam + 1100} { Meet golgi }
            Pic t$x,$y track [expr {$x - 6 - $ox}] [expr {$y - 6 + [lindex {0 7} [expr {[dict exists $Up $x,$y] && [dict get $Up $x,$y] > $T}]] - $oy}] $name nw
            continue
        }
        if {$name eq "floor1"} {
            set c [expr {$x / 48}]
            set drop -1
            foreach {a b} [dict get $st gone] { if {$c >= $a && $c < $b} { set drop 1e4; if {$b == [lindex [dict get $st gone] end] && [dict get $st chase] ne ""} { set drop [expr {([dict get $st chase x] - $x) / 290.0}] } } }
            if {$drop > 1} continue
            if {$drop > 0} { Pic t$x,$y track [expr {$x - 30 * $drop - $ox}] [expr {$y + 620 * $drop * $drop - $oy}] $name nw; continue }
        }
        Pic t$x,$y track [expr {$x - $ox}] [expr {$y - $oy}] $name nw
    }
    set big [dict get $st big]
    set kinds {o atp C cargo T tau t tau N linker G synapse x taxol}
    foreach tile $Tiles {
        lassign $tile k c r
        set x [expr {$c * 48 + 24 - $ox}]
        if {$x < -60 || $x > 1340} { if {$k ni {G O} || $x < -200 || $x > 1700} continue }
        set y [expr {$r * 48 + 24 - $oy}]
        if {$x > 0 && $x < 1100 && [dict exists $kinds $k]} { Meet [dict get $kinds $k] }
        set taken [dict exists $st taken $c,$r]
        set bob [expr {3 * sin($T * 3.4 + $c)}]
        switch -- $k {
            # { Pic r$c,$r track $x $y ring }
            B { if {!$taken} { Pic b$c,$r track $x $y crust } }
            ? { Pic v$c,$r track $x $y [lindex {vesicle vesicle_off} $taken] }
            o { if {!$taken} { Pic a$c,$r thing $x [expr {$y + $bob}] atp } }
            * { if {!$taken} { Pic h$c,$r thing $x [expr {$y + $bob}] hidden } }
            T { if {!$taken} { Pic u$c,$r thing $x [expr {$y + 30}] tau s } }
            t { if {!$taken} { Pic u$c,$r thing $x [expr {$y - 30}] tau_down n } }
            N { if {!$taken} { Pic n$c,$r thing $x [expr {$y + $bob}] linkers } }
            x { if {!$taken} { Pic x$c,$r thing $x [expr {$y + $bob}] taxol } }
            O { Pic o$c,$r goal $x [expr {$y - 96}] loop }
            s { Pic s$c,$r thing $x [expr {$y + 30}] [lindex {spring spring_up} [expr {[dict exists $Up [expr {$c * 48 + 24}]] && [dict get $Up [expr {$c * 48 + 24}]] > $T}]] s }
            C { Pic c$c,$r thing $x [expr {$y + 30}] station s; if {!$big} { Pic d$c,$r thing $x [expr {$y - 6 + $bob}] cargo } }
            K { Pic k$c,$r thing $x [expr {$y + 30}] [lindex {check check_on} $taken] s }
            G { Pic goal goal [expr {$x + 96}] [expr {$y + 42}] synapse s }
        }
    }
    foreach {c r text} [::kinesinquest::story::signs [dict get $st level]] {
        set x [expr {$c * 48 - $ox}]
        if {$x > -260 && $x < 1540} { Word g$c sign $x [expr {$r * 48 - $oy}] [::kinesinquest::story::worded $text $::kinesinquest::drive::Used] 20 #bcd2ff }
    }
    foreach l [dict get $st acid] {
        lassign $l x y
        if {abs($x - $Cam - 640) > 760} continue
        if {abs($x - $Cam - 550) < 550} { Meet lysosome }
        Pic l$x thing [expr {$x - $ox}] [expr {$y + 34 - $oy}] [lindex {lyso lyso_on} [expr {[::kinesinquest::rules::glow $st $l] > 0}]]
        set d [::kinesinquest::rules::drop_at $st $l]
        if {$d ne ""} { Pic q$x shot [expr {[lindex $d 0] - $ox}] [expr {[lindex $d 1] - $oy}] acid }
    }
    foreach s [dict get $st snares] {
        lassign $s x y
        set x [expr {$x - $ox}]
        if {$x < -70 || $x > 1350} continue
        if {$x < 1100} { Meet snare }
        set shut [::kinesinquest::rules::shut_at $st $s]
        if {$shut > 0 && $shut < 1} { set x [expr {$x + 2 * sin($T * 60)}] }
        Pic s$s foe $x [expr {$y + 4 - $oy}] [lindex {snare_open snare_near snare_shut} [expr {($shut > 0) + ($shut >= 1)}]] s
    }
    set b [dict get $st boss]
    if {$b ne "" && [dict get $b hp] > 0 && [dict get $b x] - $Cam < 1340} {
        if {[dict get $b x] - $Cam < 1100} { Meet proteasome }
        set does [::kinesinquest::rules::boss_does $st]
        if {$T < $Hit} { set does hit }
        Pic boss foe [expr {[dict get $b x] - 24 - $ox}] [expr {[dict get $b y] + 4 - $oy + 2 * sin($T * 3)}] boss_$does sw
        # what it pulls in
        if {$does eq "open"} { foreach i {0 1 2 3 4} { set u [expr {fmod($T * 1.3 + $i * 0.21, 1.0)}]; Pic pull$i shot [expr {[dict get $b x] - 330 * (1 - $u) - $ox}] [expr {[dict get $b y] - 70 - 90 * (1 - $u) * sin($i * 2.4) - $oy}] dash_r } }
    }
    foreach f [dict get $st frags] { Pic g[dict get $f id] shot [expr {[dict get $f x] - $ox}] [expr {[dict get $f y] - $oy}] frag[expr {int($T * 9 + [dict get $f id]) % 2}] }
    foreach {id m} [dict get $st movers] {
        set x [expr {[dict get $m x] - $ox}]
        if {$x < -100 || $x > 1380} continue
        if {[dict get $m kind] eq "M"} { set name ride } else { set name great[expr {int($T * 6) % 4}]_[lindex {l r} [expr {[dict get $m v] > 0}]] }
        Pic m$id track $x [expr {[dict get $m y] - 8 - $oy}] $name n
    }
    foreach {id f} [dict get $st foes] {
        set x [expr {[dict get $f x] - $ox}]
        if {$x < -60 || $x > 1340} continue
        if {$x < 1100} { Meet dynein }
        Pic f$id foe $x [expr {[dict get $f y] + 6 - $oy}] dynein[expr {int($T * 8 + $id) % 4}]_[lindex {l r} [expr {[dict get $f v] > 0}]] s
    }
    foreach s [dict get $st shots] { Pic p[dict get $s id] shot [expr {[dict get $s x] - $ox}] [expr {[dict get $s y] - $oy}] shot }
    # (last: so they come first at the start)
    Meet microtubule
    Meet kinesin
    set g [dict get $st cargo]
    if {$g ne "" && ([dict get $g left] > 2 || int($T * 10) % 2)} { Pic cargo shot [expr {[dict get $g x] - $ox}] [expr {[dict get $g y] - 20 - $oy}] cargo }
    Hero $st $ox $oy
    Effects $ox $oy
}

# Each level has a colour of its own behind it.
proc ::kinesinquest::view::backdrop {n} {
    upvar #0 ::kinesinquest::canvas::Image image ::kinesinquest::canvas::C c
    set name back$n
    if {$n == 0} { set name back } elseif {![info exists image($name)]} {
        set image($name) [image create photo -file [file join $::kinesinquest::canvas::ART [::kinesinquest::canvas::size] $name.png]]
    }
    if {[$c itemcget back -image] ne $image($name)} { $c itemconfigure back -image $image($name) }
}

# What drifts by in two distances: a thing every so far, over and over.
proc ::kinesinquest::view::Behind {cam} {
    foreach {j speed apart} {1 0.12 520 0 0.3 690} {
        set at [expr {$cam * $speed}]
        for {set i [expr {int(floor(($at - 300) / $apart))}]} {$i * $apart < $at + 1480} {incr i} {
            Pic far$j,$i far [expr {$i * $apart - $at + 60 * ($i * 7 % 3)}] [expr {130 + 90 * ($i * 5 % 4) + 40 * $j}] far$j[expr {($i + $j) % 3}]
        }
    }
}

proc ::kinesinquest::view::Hero {st ox oy} {
    variable T
    set x [expr {[dict get $st x] - $ox}]
    set y [expr {[dict get $st y] - $oy}]
    set safe [expr {[dict get $st safe] > 0 && [dict get $st since] > 1.0}]
    set calm [::kinesinquest::drive::calm]
    if {[dict get $st loop] ne ""} { set safe 0 }
    if {$safe && $calm} { Pic bubble hero $x [expr {$y - 34}] bubble }
    if {$safe && !$calm && int($T * 14) % 2} return
    set kind [lindex {s b t g} [expr {[dict get $st big] + 2 * [dict get $st legs]}]]
    if {[dict get $st loop] ne ""} {
        # leaning, a sixteenth of a turn at a time: held by its middle
        set a [lindex [dict get $st loop] 2]
        set half [expr {[::kinesinquest::rules::High $st] / 2.0}]
        # (an item of its own: the canvas keeps the anchor an item was made with)
        Pic hero_loop hero [expr {$x - $half * sin($a)}] [expr {$y - $half * cos($a)}] ${kind}_loop[expr {int($a / acos(-1) * 8 + 0.5) % 16}]
        return
    }
    set way [lindex {l r} [expr {[dict get $st face] > 0}]]
    if {[dict get $st fast] && abs([dict get $st vx]) > 400} { Pic dash shot [expr {$x - 44 * [dict get $st face]}] [expr {$y - 24}] dash_$way }
    if {[dict get $st down]} {
        if {abs([dict get $st vx]) > 20 && abs([dict get $st vx]) < 170} { set pose crawl[expr {int([dict get $st x] / 14) % 2}] } else { set pose duck }
    } elseif {![dict get $st ground]} { set pose jump } elseif {abs([dict get $st vx]) > 30} { set pose run[expr {int([dict get $st x] / 16) % 6}] } else { set pose stand }
    Pic hero hero $x [expr {$y + 6}] ${kind}_${pose}_$way s
}

proc ::kinesinquest::view::Effects {ox oy} {
    variable Fx
    variable T
    set left {}
    foreach f $Fx {
        lassign $f what from for x y
        set u [expr {($T - $from) / $for}]
        if {$u >= 1} continue
        lappend left $f
        # (its name: when and where it began)
        set key f$what$from,$x,$y
        set x [expr {$x - $ox}]
        set y [expr {$y - $oy}]
        switch $what {
            burst { Pic $key fx $x $y [lindex $f 5][expr {int($u * 6)}] }
            dust { Pic $key fx $x [expr {$y + 4}] dust[expr {int($u * 4)}] s }
            rise { Word $key fx $x [expr {$y - 40 * $u}] [lindex $f 5] [lindex $f 7] [lindex $f 6] }
        }
    }
    set Fx $left
}

# The words in the middle, while they last.
proc ::kinesinquest::view::banners {} {
    variable Banner
    variable T
    if {![llength $Banner]} return
    lassign $Banner text below until
    if {$T > $until} { set Banner {}; return }
    Word banner0 fx 643 213 $text 46 #0a0e28
    Word banner1 fx 640 210 $text 46 #ffffff
    Word banner2 fx 640 252 $below 20 #cfe3ff
}

package provide kinesinquest::view 0.1.0
