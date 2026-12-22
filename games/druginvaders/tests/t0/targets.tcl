# T0 - The proteins, the drugs and the stages agree with each other.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin targets
package require druginvaders::rules
namespace import ::druginvaders::targets::*
namespace eval st { namespace import ::druginvaders::stages::* }
testkit same "nine proteins, twelve drugs, three bosses" [list [llength [kinds]] [llength [drugs]] [llength [bosses]]] {9 12 3}
testkit same "each protein's drug was made for it" [lmap k [kinds] { if {[fits [of $k drug]] eq $k} continue; set k }] {}
testkit same "a boss's second drug is another one, and for it" [lmap k [bosses] { if {[fits [boss $k then]] eq $k && [boss $k then] ne [of $k drug]} continue; set k }] {}
testkit same "no drug is left over" [lsort [concat [lmap k [kinds] { of $k drug }] [lmap k [bosses] { boss $k then }]]] [lsort [drugs]]
testkit err "a drug that is none" { fits aspirin } "no drug*"

set S ::druginvaders::stages
testkit same "every third stage is a boss" [lmap i {0 1 2 3 4 5 6 7 8} { ${S}::boss? $i }] {0 0 1 0 0 1 0 0 1}
testkit same "no stage asks for more than four drugs" [lmap i {0 1 2 3 4 5 6 7 8} {
    set s [${S}::numbered $i]
    if {[llength [dict get $s kinds]] + [dict exists $s boss] <= 4} continue
    set i
}] {}
testkit same "every protein comes, and is met first in a wave" [list [lsort [concat {*}[lmap i {0 1 3 4 6 7} { ${S}::fresh $i }]]] [concat {*}[lmap i {2 5 8} { ${S}::fresh $i }]]] [list [lsort [kinds]] {}]
testkit same "a boss is met as a small one before, or with the stage" [lmap i {2 5 8} { expr {[of [dict get [${S}::numbered $i] boss] drug] in [${S}::known $i]} }] {1 1 1}
testkit same "every place of every wave is in the field, sway and all" [concat {*}[lmap i {0 1 3 4 6 7} {
    set s [${S}::numbered $i]
    set out {}
    for {set n 0} {$n < [dict get $s rows] * [dict get $s cols]} {incr n} {
        foreach dx {-92 92} { lassign [${S}::spot $n [dict get $s rows] [dict get $s cols] $dx] x y; if {$x < 40 || $x > 1240 || $y < 60 || $y > 340} { lappend out $i,$n } }
    }
    set out
}]] {}
testkit same "a way in ends at the place" [${S}::curve 0 1.0 500 100] {500.0 100.0}
testkit done -min 11
