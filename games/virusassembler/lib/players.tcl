# virusassembler::players — scripted players (pure Tcl): for a level's par, for the
# hints, and for the tests. best docks where the most bonds are, glance takes the
# best of three places it looks at, anywhere does not look.

package require Tcl 8.6-
package require virusassembler::pieces 0.1
package require virusassembler::game 0.1

namespace eval ::virusassembler::players {}

# Where a player would dock the piece in hand: {site spin}. It does not touch the
# game's chance: the same game, the same choice.
proc ::virusassembler::players::choose {g who} {
    set rng [expr {[dict get $g rng] ^ 93824992236885}]
    set F [::virusassembler::game::places_of $g]
    set all [lsort [dict keys $F]]
    switch -- $who {
        best { set look $all }
        glance {
            set look {}
            set left $all
            while {[llength $look] < 3 && [llength $left]} {
                lassign [::virusassembler::pieces::pick $rng [llength $left]] k rng
                lappend look [lindex $left $k]
                set left [lreplace $left $k $k]
            }
        }
        anywhere {
            lassign [::virusassembler::pieces::pick $rng [llength $all]] k rng
            set look [list [lindex $all $k]]
        }
        default { error "no player \"$who\"" }
    }
    set top -1; set ties {}
    foreach sites $look {
        set n [dict get $F $sites bonds]
        if {$n > $top} { set top $n; set ties {} }
        if {$n == $top} { lappend ties $sites }
    }
    lassign [::virusassembler::pieces::pick $rng [llength $ties]] k rng
    lindex [dict get $F [lindex $ties $k] at] 0
}

# Where to dock the piece in hand, as a hint says it: where it holds, with the most
# bonds that stay.
proc ::virusassembler::players::advise {g} {
    set best ""; set top {-1 -1 -1}
    foreach sites [lsort [dict keys [::virusassembler::game::places_of $g]]] {
        set at [lindex [dict get [::virusassembler::game::places_of $g] $sites at] 0]
        set here [::virusassembler::game::here $g {*}$at]
        set rank [list [dict get $here holds] [dict get $here stays] [dict get $here bonds]]
        foreach a $rank b $top {
            if {$a > $b} { set top $rank; set best $at; break }
            if {$a < $b} { break }
        }
    }
    return $best
}

# A whole game: {over score medal n fell t}. seconds: a docking against the clock,
# about that long (7 ± 2 for 7).
proc ::virusassembler::players::whole {level mode who seconds seed} {
    set g [::virusassembler::game::start $level $mode $seed]
    set rng [expr {$seed * 7907 + 13}]
    while {[dict get $g over] eq "" && [dict get $g n] < 1000} {
        if {$mode eq "clock"} {
            lassign [::virusassembler::pieces::pick $rng 1000] k rng
            set g [::virusassembler::game::tick $g [expr {$seconds * (0.5 + $k / 1000.0)}]]
            if {[dict get $g over] ne ""} { break }
        }
        set g [::virusassembler::game::dock $g {*}[choose $g $who]]
    }
    set medal none
    set score [::virusassembler::game::score $g]
    if {[dict get $g over] eq "closed"} { set medal [::virusassembler::game::medal $level $mode $score] }
    dict create over [dict get $g over] score $score medal $medal n [dict get $g n] fell [dict get $g fell] t [dict get $g t]
}

# The pieces the best player needs: the median over so many deals.
proc ::virusassembler::players::par {level deals {progress ""}} {
    set n {}
    for {set s 1} {$s <= $deals} {incr s} {
        vmdkit tick $progress $s $deals
        lappend n [dict get [whole $level calm best 0 $s] n]
    }
    lindex [lsort -integer $n] [expr {$deals / 2}]
}

package provide virusassembler::players 0.1.0
