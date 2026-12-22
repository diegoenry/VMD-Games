# T0 · What the screen says: every word whole, in its place, at every size of window from
# 900 x 600 to 1920 x 1080, in every state and before every thing; what is said is so.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin hud
package require odyssey::rescue
package require odyssey::hud

proc status {state args} {
    set run [::odyssey::rescue::new 1 5]
    if {[dict exists $args leg]} {
        dict set run index [dict get $args leg]
        dict set run branch [expr {[dict exists $args branch] ? [dict get $args branch] : "shelter"}]
        lassign [::odyssey::rescue::Begin $run] run
    }
    set more [dict create state $state inside 0 scene 0.0 best "" medal none new_best 0 built 1.0 calm 0 waiting 0 sound on fact ""]
    dict merge [dict get $run st] [dict remove $run st] $more $args
}
proc last {args} { dict merge {points 1250 gold 1 air 24.0 made 2 quota 2 why "" restored 0} $args }
set best {score 99999 medal silver route shelter retries 2}

# every state at its fullest
set all {}
foreach sound {on off none} { lappend all "title $sound" [status title sound $sound best $best calm 1] }
lappend all "title waiting" [status title waiting 1 built 0.3]
foreach side {shelter rapids} {
    foreach leg {0 1 2 3 4 5} {
        set st [status flight leg $leg branch $side inside [expr {$leg > 2}] bank 99999 points 9999 air 31.0 charges 3 best $best banner "LEG 2: SILENT RUNNING" said "the decoy is not ready"]
        lappend all "leg $leg $side" $st "leg $leg $side paused" [dict merge $st {state paused}]
        # just before each thing of it, on course and off
        set i 0
        foreach e [dict get $st events] {
            foreach {x y} {0.0 0.0 4.0 -2.0} {
                foreach cool {0 3} { lappend all "leg $leg $side, thing $i" [dict merge [dict remove $st said] [list s [expr {[lindex $e 1] - 6.0}] next $i x $x y $y cool $cool]] }
            }
            incr i
        }
        lappend all "leg $leg $side gold" [status card leg $leg branch $side at card bank 99999 golds 6 last [last points 99999 restored 1]]
        lappend all "leg $leg $side clear" [status card leg $leg branch $side at card last [last gold 0]]
        foreach why {air shields exit objective} {
            # (the exit is the last leg's, and its only objective)
            if {($why eq "exit") != ($leg == 5) && $why in {exit objective}} continue
            lappend all "leg $leg $side lost by $why" [status card leg $leg branch $side at retry last [last why $why made 1]]
        }
    }
}
# (the last leg has no card after it)
set all [dict remove $all "leg 5 shelter gold" "leg 5 rapids gold" "leg 5 shelter clear" "leg 5 rapids clear"]
foreach secs {0.0 2.0 3.9} { lappend all "scene $secs" [status scene leg 4 scene $secs] }
lappend all replay [status replay leg 5]
foreach medal {gold silver bronze} new {1 0 0} {
    for {set i 0} {$i < [::odyssey::story::facts]} {incr i} {
        lassign [::odyssey::story::fact $i] fact source
        lappend all "result $medal $i" [status result leg 5 at home bank 99999 medal $medal new_best $new best $best fact "$fact ($source)"]
    }
}
proc over {a b} { lassign $a x0 y0 x1 y1; lassign $b u0 v0 u1 v1; expr {$x0 < $u1 - 1e-6 && $u0 < $x1 - 1e-6 && $y0 < $v1 - 1e-6 && $v0 < $y1 - 1e-6} }

foreach size {{900 600} {1280 720} {1920 1080} {1500 850} {1024 768}} {
    lassign $size w h
    set a [expr {double($w) / $h}]
    set small ""; set out ""; set clash ""; set words_clash ""; set thin ""
    foreach {what st} $all {
        set boxes [::odyssey::hud::boxes $st $w $h]
        foreach {name box} $boxes {
            lassign $box x0 y0 x1 y1
            if {$x0 < -$a || $x1 > $a || $y0 < -1 || $y1 > 1} { lappend out "$what $name" }
            foreach {other b} $boxes { if {$other > $name && [over $box $b]} { lappend clash "$what: $name on $other" } }
        }
        set placed {}
        foreach t [::odyssey::hud::words $st $w $h] {
            lassign $t name x y s hue text
            set wide [::odyssey::hud::width $text $s]
            set r [list $x [expr {$y - 0.024 * $s}] [expr {$x + $wide}] [expr {$y + 0.018 * $s}]]
            lassign [dict get $boxes $name] x0 y0 x1 y1
            if {[lindex $r 0] < $x0 - 1e-6 || [lindex $r 2] > $x1 + 1e-6 || [lindex $r 1] < $y0 - 1e-6 || [lindex $r 3] > $y1 + 1e-6} { lappend out "$what $name: $text" }
            if {0.0315 * $s * $h / 2 < 8.0} { lappend small "$what: $text ([format %.1f [expr {0.0315 * $s * $h / 2}]] px)" }
            foreach {q u} $placed { if {[over $r $q]} { lappend words_clash "$what: $text on $u" } }
            lappend placed $r $text
        }
    }
    testkit same "$size: everything inside its place" [lrange [lsort -unique $out] 0 5] {}
    testkit same "$size: no place on another" [lrange [lsort -unique $clash] 0 5] {}
    testkit same "$size: no words on others" [lrange [lsort -unique $words_clash] 0 5] {}
    testkit same "$size: capitals at least 8 points high" [lrange [lsort -unique $small] 0 5] {}
}
foreach size {{300 200} {200 900} {1 1} {4000 300}} {
    testkit same "$size: no error" [catch { foreach {what st} $all { ::odyssey::hud::boxes $st {*}$size; ::odyssey::hud::words $st {*}$size } } err] 0
}

proc said {st} { string toupper [join [lmap t [::odyssey::hud::words $st 1280 720] { lindex $t 5 }] " | "] }
foreach {want st} [list "WE ARE ADRIFT" [status title] "ARROWS STEER" [status title] "3 ACE" [string map {{  } { }} [status title]] "99999" [status title best $best] \
    "LOGGERS 1 / 2" [status flight made 1] "24" [status flight air 23.2] "850" [status flight bank 800 points 50] "SIGNAL DRIFT" [status flight] \
    "AGAIN" [status card at retry last [last why air]] "AIR RAN OUT" [status card at retry last [last why air]] "1 LOGGERS OF 2" [status card at retry last [last why objective made 1]] \
    "BELLOWS" [status card at card last [last]] "GOLD" [status card at card last [last]] "SEE YOUR LIGHTS" [status scene leg 4 scene 2.5] \
    "PAUSED" [status paused] "REPLAY" [status replay] "BOTH CREWS HOME" [status result medal silver at home] "NEW BEST" [status result medal gold new_best 1 at home]] {
    testkit check "[dict get $st state] says $want" {[string first $want [string map {{  } { }} [said $st]]] >= 0}
}
testkit done -min 40
