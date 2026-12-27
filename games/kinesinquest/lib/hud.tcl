# kinesinquest::hud — the gauges over the level, and the cards.

package require Tcl 8.6-
package require kinesinquest::view 0.1

namespace eval ::kinesinquest::hud {
    foreach c {Pic Word Stroke Panel} { interp alias {} [namespace current]::$c {} ::kinesinquest::canvas::$c }
    variable White #ffffff
    variable Soft #b9c8ee
    variable Gold #ffd769
}

proc ::kinesinquest::hud::Pad {} { expr {$::kinesinquest::drive::Used eq "pad"} }
proc ::kinesinquest::hud::By {pad keys} { if {[Pad]} { return $pad }; return $keys }
proc ::kinesinquest::hud::Number {n} { while {[regsub {^(\d+)(\d{3})} $n {\1 \2} n]} {}; return $n }
proc ::kinesinquest::hud::Clock {s} { format %d:%02d [expr {$s / 60}] [expr {$s % 60}] }

# The screen of a state, over the level when there is one.
proc ::kinesinquest::hud::screen {state st} {
    if {$state in {play paused ending}} { Gauges $st; Note [::kinesinquest::view::note]; ::kinesinquest::view::banners }
    switch $state { title Title paused Paused clear { Clear $st } over { Over $st } }
}

proc ::kinesinquest::hud::Stars {layer y found gap} {
    foreach i {0 1 2} { Pic $layer$i $layer [expr {640 + $gap * ($i - 1)}] $y [lindex {hidden_off hidden} [expr {$i < $found}]] }
}

# What the proteasome can still take, and how long taxol holds the track.
proc ::kinesinquest::hud::Danger {st} {
    set b [dict get $st boss]
    if {$b ne "" && [dict get $b awake] && [dict get $b hp] > 0} {
        Word boss hud 1000 96 "Proteasome" 17 #ff9ab0 e
        for {set i 0} {$i < $::kinesinquest::rules::BOSS} {incr i} { set x [expr {1016 + 32 * $i}]; Stroke boss$i hud rectangle [list $x 88 [expr {$x + 26}] 104] -fill [lindex {#1a2148 #ff5f86} [expr {$i < [dict get $b hp]}]] -outline #6b7fb8 }
    }
    if {[dict get $st chase] ne "" && [dict get $st chase hold] > 0} { Word hold hud 1000 96 "Taxol holds: [format %.1f [dict get $st chase hold]] s" 19 #b8ffb0 w }
}

proc ::kinesinquest::hud::Gauges {st} {
    Danger $st
    variable White
    variable Soft
    Pic atp hud 34 34 atp
    Word atp hud 58 34 [dict get $st atp] 26 $White w
    Word score hud 640 24 [Number [dict get $st score]] 24 $White
    Stars hud 62 [llength [dict get $st secrets]] 34
    Pic life hud 1194 56 s_stand_r s
    Word lives hud 1222 34 "x[dict get $st lives]" 24 $White w
    if {[dict get $st cargo] ne "" && [dict get $st cargo left] < 100} {
        # how long a cargo knocked off can still be had
        set u [expr {[dict get $st cargo left] / $::kinesinquest::rules::KEEP}]
        Word catch hud 640 96 "Catch your cargo!" 20 #ffd769
        Stroke catch0 hud rectangle {540 112 740 120} -fill #1a2148 -outline #6b7fb8
        Stroke catch1 hud rectangle [list 540 112 [expr {540 + 200 * $u}] 120] -fill #ffd769 -outline ""
    }
}

# A molecule met for the first time, at the top left.
proc ::kinesinquest::hud::Note {what} {
    variable White
    variable Soft
    if {$what eq ""} return
    lassign [::kinesinquest::story::note $what] picture name text tip
    Panel note hud 16 62 470 104
    Pic note:$picture hud 68 112 $picture
    Word note0 hud 124 82 $name 19 [lindex [list $White #ff9ab0] [expr {$tip ne ""}]] w
    Word note1 hud 124 95 $text 14 $Soft nw 350
    if {$tip ne ""} { Word note2 hud 124 151 $tip 14 #ffd769 w }
}

proc ::kinesinquest::hud::Title {} {
    variable White
    variable Soft
    variable Gold
    set t $::kinesinquest::view::T
    Word t0 card 644 104 "KINESIN QUEST" 84 #0a1030
    Word t1 card 640 100 "KINESIN QUEST" 84 $White
    Word t2 card 640 164 "Carry the cargo to the synapse. It makes you big." 21 $Soft
    # the two of them, on their way
    foreach {n x} {0 256 1 640} { Pic floor$n card $x 400 floor8 nw }
    Pic hero card [expr {520 + 20 * sin($t)}] 406 b_run[expr {int($t * 11) % 6}]_r s
    Pic small card [expr {400 + 14 * sin($t * 1.3)}] 406 s_run[expr {int($t * 12) % 6}]_r s
    Pic foe card [expr {860 - 16 * sin($t * 0.9)}] 406 dynein[expr {int($t * 8) % 4}]_l s
    foreach i {0 1 2} { Pic atp$i card [expr {650 + 46 * $i}] [expr {330 + 4 * sin($t * 3 + $i)}] atp }
    set n $::kinesinquest::drive::Level
    set most [::kinesinquest::drive::levels]
    Word level card 640 520 "Level [expr {$n + 1}]   [lindex [::kinesinquest::level::names] $n]" 24 $White
    if {$n > 0} { Word less card 420 520 "<" 30 $Gold }
    if {$n + 1 < $most} { Word more card 860 520 ">" 30 $Gold }
    if {$most > 1} { Word pick card 640 578 [By "Stick left and right: another level" "Left and right: another level"] 14 $Soft } else { Word pick card 640 578 "Finish a level to open the next" 14 $Soft }
    set r [::kinesinquest::records::best $n]
    if {$r ne ""} {
        set text "Best: [Number [dict get $r score]] points, [dict get $r found] of 3 hidden, [Clock [dict get $r seconds]]"
        if {[dict get $r medal] ne "none"} { append text ", [dict get $r medal] medal" }
        Word best card 640 551 $text 16 $Gold
    }
    Word go card 640 604 [By "Press A to start" "Press Space or Enter to start"] 24 $White
    if {[Pad]} {
        Word how card 640 648 "Left stick  run, duck      A  jump      RT  boost      X  shoot      B  put the cargo down      Menu  pause" 16 $Soft
        Word who card 640 684 "[::kinesinquest::pad::name] connected" 14 #7be0a0
    } else {
        Word how card 640 648 "Arrows  run, duck     Space  jump     Shift or K  boost     J or X  shoot     C  put the cargo down     P  pause     M  sound     T  calm" 15 $Soft
        Word who card 640 684 [dict get {off "" starting "Looking for a controller" waiting "An Xbox controller works too: switch it on" connected "" failed "No controller here: the keyboard plays it all"} [::kinesinquest::pad::state]] 14 $Soft
    }
}

proc ::kinesinquest::hud::Paused {} {
    variable White
    variable Soft
    Panel dim card 390 230 500 250
    Word p0 card 640 286 "Paused" 44 $White
    Word p1 card 640 350 [By "A or Menu  go on" "Enter or P  go on"] 20 $White
    Word p2 card 640 384 [By "View  back to the title" "Backspace  back to the title"] 18 $Soft
    Word p3 card 640 432 "Sound [lindex {off on} [::kinesinquest::drive::sound]] (M)      Calm [lindex {off on} [::kinesinquest::drive::calm]] (T)" 16 $Soft
}

proc ::kinesinquest::hud::Clear {st} {
    variable White
    variable Soft
    variable Gold
    set r [::kinesinquest::rules::result $st]
    Panel dim card 290 90 700 540
    set medal [dict get $r medal]
    Word c0 card 640 138 [lindex {"Arrived empty-handed" "Delivered!"} [dict get $r delivered]] 44 $White
    if {$medal ne "none"} { Pic medal card 640 238 medal_$medal; Word c1 card 640 314 "[string totitle $medal] medal" 22 $Gold } else {
        Word c1 card 640 240 "The synapse needs the cargo:\nbring one along for a medal." 22 $Soft
    }
    Stars card 362 [dict get $r found] 60
    Word c2 card 640 410 "[Number [dict get $r score]] points      [Clock [dict get $r seconds]]      [dict get $r lost] lives lost" 20 $White
    if {$::kinesinquest::drive::Record} { Word c3 card 640 440 "Your best run" 18 $Gold }
    # one is told after each run, in turn
    set facts [::kinesinquest::story::facts [dict get $st level]]
    Word c4 card 640 510 [lindex $facts [expr {[dict get $r score] / 10 % [llength $facts]}]] 18 $Soft center 600
    if {[dict get $st level] + 1 < [llength [::kinesinquest::level::names]]} { set then [By "A  next level      X  play again      View  title" "Enter  next level      J  play again      Backspace  title"] } else { set then [By "A  play again      View  title" "Enter  play again      Backspace  title"] }
    Word c5 card 640 594 $then 19 $White
}

proc ::kinesinquest::hud::Over {st} {
    variable White
    variable Soft
    Panel dim card 390 220 500 270
    Word o0 card 640 284 "Out of lives" 44 $White
    Word o1 card 640 344 "[Number [dict get $st score]] points" 22 $White
    Word o2 card 640 380 "Carrying a cargo, you survive a hit." 18 $Soft
    Word o3 card 640 442 [By "A  try again      View  title" "Enter  try again      Backspace  title"] 19 $White
}

package provide kinesinquest::hud 0.1.0
