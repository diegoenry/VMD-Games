# T0 · What the screen says: every word whole, in its place, at every size of window from
# 900 x 600 to 1920 x 1080, for every circuit and state; what is said is what is so.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin hud
package require kinesinrun::rules
package require kinesinrun::hud

proc status {n state args} {
    set c [::kinesinrun::course::circuit $n]
    dict merge [::kinesinrun::rules::new $c] [dict create circuit $c state $state next_up "" best "" medal none new_best 0 \
        built 1.0 metre 0.0 sound on calm 0 waiting 0 cause ""] $args
}
# every state at its fullest
proc fullest {n} {
    set all {}
    set best {score 13000 count 52 medal silver life 2}
    lappend all title [status $n title best $best]
    lappend all flyover [status $n flyover best $best metre 700.0]
    foreach {kind words turn} {gold "jump for cargo" -12 gold "jump for cargo" 6 breach "mega jump ahead" 0 boots "boots will jump" 11} {
        lappend all "running $words" [status $n running score 99999 count 88 atp 3 boost 2.4 magnet 5 spring 6 shield 1 boots 1 mega 1 s 1199.0 \
            next_up [dict create kind $kind words $words turn $turn eta 2.2]]
    }
    lappend all paused [status $n paused score 99999 count 88 atp 3 s 500]
    lappend all replay [status $n replay score 99999 count 88 atp 3 s 500]
    foreach i {0 1 2 3 4 5} { lappend all won$i [status $n result over won score 99999 count 88 medal gold best $best new_best 1 s 1200 fact [join [::kinesinrun::course::fact $i] " - "]] }
    foreach cause {block wall gap mine breach sweep arch short} { lappend all "lost $cause" [status $n result over lost cause $cause score 99999 count 88 best $best s 1199] }
    return $all
}
proc over {a b} { lassign $a x0 y0 x1 y1; lassign $b u0 v0 u1 v1; expr {$x0 < $u1 - 1e-6 && $u0 < $x1 - 1e-6 && $y0 < $v1 - 1e-6 && $v0 < $y1 - 1e-6} }

foreach size {{900 600} {1280 720} {1920 1080} {1500 850} {1024 768}} {
    lassign $size w h
    set a [expr {double($w) / $h}]
    set small ""; set out ""; set clash ""; set words_clash ""
    for {set n 0} {$n < 6} {incr n} {
        foreach {what st} [fullest $n] {
            set boxes [::kinesinrun::hud::boxes $st $w $h]
            foreach {name box} $boxes {
                lassign $box x0 y0 x1 y1
                if {$x0 < -$a || $x1 > $a || $y0 < -1 || $y1 > 1} { lappend out "$what $name" }
                foreach {other b} $boxes { if {$other > $name && [over $box $b]} { lappend clash "$what: $name on $other" } }
            }
            set placed {}
            foreach t [::kinesinrun::hud::words $st $w $h] {
                lassign $t name x y s hue text
                set wide [::kinesinrun::hud::width $text $s]
                set r [list $x [expr {$y - 0.024 * $s}] [expr {$x + $wide}] [expr {$y + 0.018 * $s}]]
                lassign [dict get $boxes $name] x0 y0 x1 y1
                if {[lindex $r 0] < $x0 - 1e-6 || [lindex $r 2] > $x1 + 1e-6 || [lindex $r 1] < $y0 - 1e-6 || [lindex $r 3] > $y1 + 1e-6} { lappend out "$what $name: $text" }
                if {0.0315 * $s * $h / 2 < 8.0} { lappend small "$what: $text ([format %.1f [expr {0.0315 * $s * $h / 2}]] px)" }
                foreach {q u} $placed { if {[over $r $q]} { lappend words_clash "$what: $text on $u" } }
                lappend placed $r $text
            }
        }
    }
    testkit same "$size: everything inside its place" [lrange [lsort -unique $out] 0 5] {}
    testkit same "$size: no place on another" [lrange [lsort -unique $clash] 0 5] {}
    testkit same "$size: no words on others" [lrange [lsort -unique $words_clash] 0 5] {}
    testkit same "$size: capitals at least 8 points high" [lrange [lsort -unique $small] 0 5] {}
}
foreach size {{300 200} {200 900} {1 1} {4000 300}} {
    testkit same "$size: no error" [catch { foreach {what st} [fullest 2] { ::kinesinrun::hud::boxes $st {*}$size; ::kinesinrun::hud::words $st {*}$size } } err] 0
}

proc said {st} { join [lmap t [::kinesinrun::hud::words $st 1280 720] { lindex $t 5 }] " | " }
set st [status 0 running life 2 count 7 score 850 s 280.0 next_up {kind wall words "jump now" turn 0 eta 0.5}]
foreach want {JUMP 7 16 850 50%} { testkit check "a run says $want" {[string first $want [string toupper [said $st]]] >= 0} }
foreach {want st} [list "KIF1A" [status 0 title] "SYNAPTOPHYSIN" [status 0 title] "ENTER" [status 0 title] "7400" [status 0 title best {score 7400 count 32 medal gold life 3}] \
    "PAUSED" [status 0 paused] "REPLAY" [status 0 replay] "DELIVERED" [status 0 result over won medal gold] "GOLD" [status 0 result over won medal gold] \
    "NEW BEST" [status 0 result over won medal gold new_best 1] "SPIKE" [status 0 result over lost cause wall s 311.6] "311 M" [status 0 result over lost cause wall s 311.6] \
    "PICKUPS" [status 0 result over lost cause short s 560 count 9]] {
    testkit check "[dict get $st state] says $want" {[string first $want [string toupper [said $st]]] >= 0}
}
proc tall {st} { lassign [dict get [::kinesinrun::hud::boxes $st 1280 720] card] - y0 - y1; expr {$y1 - $y0} }
testkit check "a lost run has less to say, in a smaller place" {[tall [status 0 result over lost cause wall s 311]] < 0.7 * [tall [status 0 result over won medal gold]]}
testkit check "the widths are the letters' own" {[::kinesinrun::hud::width "iiii" 1] < 0.5 * [::kinesinrun::hud::width "MMMM" 1]}
testkit done -min 41
