# druginvaders::hud — the words and gauges over the field, and the screens between stages.
# Drawn with view's Pic, Word, Stroke and Panel, in the field's measure.

package require Tcl 8.6-
package require druginvaders::view 0.1
package require druginvaders::story 0.1
package require druginvaders::rules 0.1

namespace eval ::druginvaders::hud {
    namespace import ::druginvaders::view::Pic ::druginvaders::view::Word ::druginvaders::view::Stroke ::druginvaders::view::Panel
    namespace import ::druginvaders::targets::of ::druginvaders::targets::drug
    namespace export screen
    variable KEYS {X "J  Z" Y "I  X" A "K  C" B "L  V"}
    variable White #ffffff
    variable Soft #b9c8ee
    variable Gold #ffd769
}

proc ::druginvaders::hud::Pad {} { expr {$::druginvaders::drive::Used eq "pad"} }
# Words for the controller or for the keyboard.
proc ::druginvaders::hud::By {pad keys} { if {[Pad]} { return $pad }; return $keys }
proc ::druginvaders::hud::Number {n} { while {[regsub {^(\d+)(\d{3})} $n {\1 \2} n]} {}; return $n }

# The screen of a state, over the field when there is one.
proc ::druginvaders::hud::screen {state st} {
    if {$state in {play paused ending}} { Gauges $st; Slots $st }
    switch $state {
        play { ::druginvaders::view::banners }
        title { Title }
        brief { Brief $st }
        paused { Paused }
        clear { Clear $st }
        over { Over $st }
        result { Result $st }
    }
}

# --- while it is played -------------------------------------------------------------------------------

proc ::druginvaders::hud::Gauges {st} {
    variable White
    variable Soft
    variable Gold
    Word score hud 22 26 [Number [dict get $st score]] 30 $White w
    set mult [dict get $st mult]
    if {$mult > 1} { Word mult hud 24 58 "x$mult" 22 $Gold w }
    # the row: how far to the next step
    if {$mult < 8} { foreach i {0 1 2 3} { Stroke row$i hud oval [list [expr {74 + 14 * $i}] 54 [expr {82 + 14 * $i}] 62] -outline #6b7fb8 -fill [lindex {{} #ffd769} [expr {$i < [dict get $st row] % 4}]] } }
    set most [lindex $::druginvaders::rules::HEARTS [dict get $st level]]
    for {set i 0} {$i < $most} {incr i} { Pic heart$i hud [expr {1256 - 34 * $i}] 28 [lindex {heart_off heart} [expr {$i < [dict get $st hearts]}]] }
    set b [dict get $st boss]
    if {$b ne ""} {
        set kind [dict get $b kind]
        set name [of $kind name]
        if {[dict get $b mutated]} { append name "  [::druginvaders::targets::boss $kind mutation]" }
        Word stage hud 640 18 $name 17 $White
        set w [expr {520.0 * max(0, [dict get $b hp]) / [dict get $b max]}]
        Stroke bar0 hud rectangle {380 32 900 42} -fill #1a2148 -outline #6b7fb8
        if {$w > 0} { Stroke bar1 hud rectangle [list 380 32 [expr {380 + $w}] 42] -fill [lindex {#ff9a3c #ff4a6a} [dict get $b mutated]] -outline "" }
    } else {
        set left [expr {[dict size [dict get $st enemies]] + [llength [dict get $st coming]]}]
        Word stage hud 640 20 "Stage [expr {[dict get $st stage] + 1}]     $left left" 16 $Soft
    }
    # the blast, the dodge
    set full $::druginvaders::rules::FULL
    set u [expr {[dict get $st blast] / $full}]
    Word blast hud 24 672 [By "RT  blast" "E  blast"] 15 [lindex [list $Soft $Gold] [expr {$u >= 1}]] w
    Stroke blast0 hud rectangle {24 686 224 700} -fill #1a2148 -outline #6b7fb8
    if {$u > 0} { Stroke blast1 hud rectangle [list 24 686 [expr {24 + 200 * $u}] 700] -fill [lindex {#4aa8ff #ffd769} [expr {$u >= 1}]] -outline "" }
    set u [expr {1 - [dict get $st rest] / 0.75}]
    Word dodge hud 1256 672 [By "RB  dodge" "Space  dodge"] 15 $Soft e
    Stroke dodge0 hud rectangle {1136 686 1256 700} -fill #1a2148 -outline #6b7fb8
    if {$u > 0} { Stroke dodge1 hud rectangle [list [expr {1256 - 120 * $u}] 686 1256 700] -fill [lindex {#51608f #7be0ff} [expr {$u >= 1}]] -outline "" }
}

# The four buttons, and the drug on each.
proc ::druginvaders::hud::Slots {st} {
    variable KEYS
    variable White
    variable Soft
    set held [lindex [dict get $st held] end]
    set i 0
    foreach b {X Y A B} {
        set x [expr {272 + 186 * $i}]
        set drug [dict get $st slots $b]
        Panel slot$b hud $x 650 178 66
        Stroke edge$b hud rectangle [list $x 650 [expr {$x + 178}] 716] -outline [lindex [list [dict get $::druginvaders::view::COLOUR $b] #5a6078] [expr {[dict get $st jam] > 0}]] -width [lindex {1 3} [expr {$b eq $held}]]
        Pic but$b hud [expr {$x + 25}] 674 b_$b[lindex {{} _on} [expr {$b eq $held}]]
        Word let$b hud [expr {$x + 25}] 674 $b 17 $White
        if {![Pad]} { Word key$b hud [expr {$x + 25}] 703 [dict get $KEYS $b] 13 $Soft }
        if {$drug ne ""} {
            Pic drug$b hud [expr {$x + 112}] 674 i_$drug
            Word name$b hud [expr {$x + 112}] 705 [drug $drug] 14 $White
        } else { Word name$b hud [expr {$x + 112}] 684 empty 14 #6b7fb8 }
        incr i
    }
}

# --- the title ----------------------------------------------------------------------------------------------

proc ::druginvaders::hud::Title {} {
    variable White
    variable Soft
    variable Gold
    set t $::druginvaders::view::T
    Word t0 card 644 94 "DRUG INVADERS" 84 #0a1030
    Word t1 card 640 90 "DRUG INVADERS" 84 $White
    Word t2 card 640 152 "Each protein gives way to one drug. Fire the right one." 21 $Soft
    # every pair there is
    Panel tp card 20 186 1240 268
    set i 0
    foreach kind [::druginvaders::targets::kinds] {
        set x [expr {640 + 136 * ($i - 4)}]
        Pic tk$i card $x [expr {244 + 5 * sin($t * 1.6 + $i * 0.8)}] p_$kind
        Word tn$i card $x 306 [of $kind short] 14 $White
        set d [of $kind drug]
        Pic td$i card $x 370 d_$d
        Word tm$i card $x 422 [drug $d] 14 $Gold
        incr i
    }
    set level $::druginvaders::drive::Level
    foreach n {0 1 2} {
        set x [expr {640 + 180 * ($n - 1)}]
        set on [expr {$n == $level}]
        if {$on} { Panel lp card [expr {$x - 80}] 474 160 46 pale; Stroke le card rectangle [list [expr {$x - 80}] 474 [expr {$x + 80}] 520] -outline $Gold -width 2 }
        Word l$n card $x 497 [::druginvaders::story::level $n] 24 [lindex [list #7f90c4 $White] $on]
    }
    Word la card 640 546 [::druginvaders::story::about $level] 17 $Soft
    set r [::druginvaders::records::best $level]
    if {$r ne ""} {
        set text "Best: [Number [dict get $r score]] points, [dict get $r share]% right"
        if {[dict get $r medal] ne "none"} { append text ", [dict get $r medal] medal" } else { append text ", stage [dict get $r stage] of 9" }
        Word lb card 640 572 $text 16 $Gold
    }
    if {[Pad]} {
        Word go card 640 612 "Press A to start" 24 $White
        Word how card 640 652 "Left stick  move      X Y A B  fire that drug      RB  dodge      RT  blast      Menu  pause" 16 $Soft
        Word who card 640 688 "[::druginvaders::pad::name] connected" 14 #7be0a0
    } else {
        Word go card 640 612 "Press Enter to start" 24 $White
        Word how card 640 652 "Arrows or WASD  move      J I K L or Z X C V  fire      Space  dodge      E  blast      P  pause      M  sound      T  calm" 16 $Soft
        set text [dict get {off "" starting "Looking for a controller" waiting "An Xbox controller works too: switch it on" connected "" failed "No controller here: the keyboard plays it all"} [::druginvaders::pad::state]]
        Word who card 640 688 $text 14 $Soft
    }
}

# --- before a stage --------------------------------------------------------------------------------------------

proc ::druginvaders::hud::Brief {st} {
    variable White
    variable Soft
    variable Gold
    set s [dict get $st plan]
    set stage [dict get $st stage]
    if {[dict exists $s boss]} { BossBrief $st; Slots $st; return }
    set choosing [::druginvaders::drive::choosing]
    set fresh [::druginvaders::stages::fresh $stage]
    Word b0 card 640 44 "STAGE [expr {$stage + 1}]" 42 $White
    Word b1 card 640 82 [lindex {"These are coming, and this is what stops them." "These are coming. You load the drugs."} $choosing] 18 $Soft
    set kinds [dict get $s kinds]
    set n [llength $kinds]
    set top 108
    set i 0
    foreach kind $kinds {
        set x [expr {640 + 292 * ($i - ($n - 1) / 2.0)}]
        set l [expr {$x - 138}]
        Panel bp$i card $l $top 276 324
        Stroke be$i card rectangle [list $l $top [expr {$l + 276}] [expr {$top + 324}]] -outline [lindex {#46568f #ffd769} [expr {$kind in $fresh}]]
        if {$kind in $fresh} { Word bf$i card [expr {$l + 264}] [expr {$top + 16}] NEW 14 $Gold e }
        Pic bk$i card $x [expr {$top + 62}] p_$kind
        Word bn$i card $x [expr {$top + 122}] [of $kind name] 18 $White
        Word bd$i card $x [expr {$top + 138}] [::druginvaders::story::does $kind] 14 $Soft n 250
        Word bg$i card $x [expr {$top + 196}] [::druginvaders::story::fights $kind] 14 #ffb59c n 250
        set d [of $kind drug]
        if {!$choosing || $kind in $fresh} {
            Pic bq$i card $x [expr {$top + 266}] d_$d
            Word br$i card $x [expr {$top + 306}] [drug $d] 17 $Gold
        } else { Word bq$i card $x [expr {$top + 262}] ? 44 $Gold; Word br$i card $x [expr {$top + 306}] "which drug?" 16 $Soft }
        incr i
    }
    if {$choosing} {
        set known [::druginvaders::stages::known $stage]
        set m [llength $known]
        set i 0
        foreach d $known {
            set x [expr {640 + 128 * ($i - ($m - 1) / 2.0)}]
            set on [expr {$i == $::druginvaders::drive::Cursor}]
            Panel sp$i card [expr {$x - 60}] 450 120 88 [lindex {dark pale} $on]
            Stroke se$i card rectangle [list [expr {$x - 60}] 450 [expr {$x + 60}] 538] -outline [lindex {#46568f #ffffff} $on] -width [lindex {1 3} $on]
            Pic sd$i card $x 484 d_$d
            Word sn$i card $x 524 [drug $d] 14 $White
            foreach b {X Y A B} { if {[dict get $st slots $b] eq $d} { Word sb$i card [expr {$x + 48}] 462 $b 15 [dict get $::druginvaders::view::COLOUR $b] } }
            incr i
        }
        Word bh card 640 566 [By "Left and right choose a drug. X, Y, A or B loads it." "Left and right choose a drug. J I K L (or Z X C V) loads it."] 17 $Soft
        Word bi card 640 604 [By "Menu begins" "Enter begins"] 24 $White
    } else { Word bi card 640 560 [By "Press A" "Press Enter"] 26 $White }
    Slots $st
}

proc ::druginvaders::hud::BossBrief {st} {
    variable White
    variable Soft
    variable Gold
    set kind [dict get $st plan boss]
    Word b0 card 640 46 "STAGE [expr {[dict get $st stage] + 1}]" 42 $White
    Panel bp card 190 96 900 440
    Stroke be card rectangle {190 96 1090 536} -outline #ff7a5c -width 2
    Pic bk card 370 300 boss_$kind
    Word bn card 560 160 [of $kind name] 36 $White w
    Word bd card 560 192 [::druginvaders::story::does $kind] 18 $Soft nw 490
    Pic bq card 606 300 d_[of $kind drug]
    Word br card 666 300 "[drug [of $kind drug]] holds it." 20 $Gold w
    Word bg card 560 350 "Hold that button and stay under it. It glows before it attacks." 18 $Soft nw 490
    Word bm card 560 420 "It can mutate, and then its drug lets go. A capsule brings one that still holds: catch it." 18 #ffb59c nw 490
    Word bi card 640 588 [By "Press A" "Press Enter"] 26 $White
}

# --- between and after ---------------------------------------------------------------------------------------------

proc ::druginvaders::hud::Card {w h edge} {
    set l [expr {640 - $w / 2}]
    set t [expr {330 - $h / 2}]
    Panel cp card $l $t $w $h
    Stroke ce card rectangle [list $l $t [expr {$l + $w}] [expr {$t + $h}]] -outline $edge -width 2
    return $t
}

proc ::druginvaders::hud::Paused {} {
    variable White
    variable Soft
    set t [Card 620 250 #6b7fb8]
    Word c0 card 640 [expr {$t + 56}] PAUSED 44 $White
    Word c1 card 640 [expr {$t + 116}] [By "A goes on      View ends the run" "Enter goes on      Backspace ends the run"] 20 $Soft
    Word c2 card 640 [expr {$t + 156}] "M  sound [lindex {off on} [::druginvaders::drive::sound]]        T  calm [lindex {off on} [::druginvaders::drive::calm]]" 17 $Soft
    Word c3 card 640 [expr {$t + 204}] [By "Left stick  move    X Y A B  fire    RB  dodge    RT  blast" "Arrows  move    J I K L or Z X C V  fire    Space  dodge    E  blast"] 15 #8fa2d6
}

proc ::druginvaders::hud::Clear {st} {
    variable White
    variable Soft
    variable Gold
    set s [dict get $st plan]
    set r [::druginvaders::rules::result $st]
    set boss [dict exists $s boss]
    set t [Card 820 [lindex {270 470} $boss] $Gold]
    if {$boss} { set head "[string toupper [of [dict get $s boss] short]] IS HELD" } else { set head "STAGE [expr {[dict get $st stage] + 1}] CLEAR" }
    Word c0 card 640 [expr {$t + 54}] $head 42 $White
    if {$boss} {
        set kind [dict get $s boss]
        set then [::druginvaders::targets::boss $kind then]
        Pic c1 card 470 [expr {$t + 132}] d_[of $kind drug]
        Word c2 card 470 [expr {$t + 178}] [drug [of $kind drug]] 17 $Soft
        Word c3 card 640 [expr {$t + 132}] [::druginvaders::targets::boss $kind mutation] 24 #ff8a7a
        Pic c4 card 810 [expr {$t + 132}] d_$then
        Word c5 card 810 [expr {$t + 178}] [drug $then] 17 $Gold
        Word c6 card 640 [expr {$t + 212}] [::druginvaders::story::life $kind] 18 $Soft n 720
    }
    set y [expr {$t + [lindex {112 352} $boss]}]
    Word c7 card 640 $y "[Number [dict get $r score]] points      [dict get $r share]% right      best row [dict get $r best]" 21 $Gold
    if {[dict get $st clean]} { Word c8 card 640 [expr {$y + 34}] "Not hit once: 500 more" 17 #7be0a0 }
    Word c9 card 640 [expr {$t + [lindex {226 430} $boss]}] [By "A goes on" "Enter goes on"] 22 $White
}

proc ::druginvaders::hud::Over {st} {
    variable White
    variable Soft
    variable Gold
    set r [::druginvaders::rules::result $st]
    set t [Card 740 330 #ff6a6a]
    Word c0 card 640 [expr {$t + 58}] "OUT OF HEARTS" 46 $White
    Word c1 card 640 [expr {$t + 118}] "[Number [dict get $r score]] points      stage [dict get $r stage] of 9      [dict get $r share]% right" 21 $Gold
    if {$::druginvaders::drive::Record} { Word c2 card 640 [expr {$t + 150}] "Your best yet" 18 #7be0a0 }
    Word c3 card 640 [expr {$t + 206}] [By "A  goes on from this stage, with half the points" "Enter  goes on from this stage, with half the points"] 20 $White
    Word c4 card 640 [expr {$t + 240}] "(such a run can still earn bronze)" 15 $Soft
    Word c5 card 640 [expr {$t + 284}] [By "B  back to the title" "Backspace  back to the title"] 18 $Soft
}

proc ::druginvaders::hud::Result {st} {
    variable White
    variable Soft
    variable Gold
    set r [::druginvaders::rules::result $st]
    set medal [dict get $r medal]
    set t [Card 880 540 $Gold]
    Pic c0 card 640 [expr {$t + 76}] medal_$medal
    Word c1 card 640 [expr {$t + 166}] "ALL NINE STAGES" 42 $White
    Word c2 card 640 [expr {$t + 208}] "[string totitle $medal] medal      [Number [dict get $r score]] points" 24 $Gold
    set lost [dict get $r lost]
    Word c3 card 640 [expr {$t + 246}] "[dict get $r share]% right      best row [dict get $r best]      [lindex [list "no heart lost" "1 heart lost" "$lost hearts lost"] [expr {min(2, $lost)}]]" 18 $Soft
    if {$::druginvaders::drive::Record} { Word c4 card 640 [expr {$t + 278}] "Your best yet" 18 #7be0a0 }
    Word c5 card 640 [expr {$t + 312}] [::druginvaders::story::life egfr] 18 $Soft n 780
    if {$medal ne "gold"} { Word c6 card 640 [expr {$t + 436}] [dict get {bronze "Silver: 80% right, without losing a run on the way" silver "Gold: 90% right, and two hearts lost at most"} $medal] 16 $Soft }
    Word c7 card 640 [expr {$t + 494}] [By "A  back to the title" "Enter  back to the title"] 22 $White
}

package provide druginvaders::hud 0.1.0
