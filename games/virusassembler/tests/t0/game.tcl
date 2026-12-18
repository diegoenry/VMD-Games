# T0 · the game (lib/game.tcl): the prototype's games played again; trembling, saving
# and falling by hand; the two modes, the switch, undo; medals; and that everything
# adds up whatever is done.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::game
package require virusassembler::players
package require virusassembler::level
package require vmdkit::json
testkit begin game
set G ::virusassembler::game
set P ::virusassembler::players
foreach e $vatest::ENTRIES { set level($e) [vatest::level $e] }

# a game where the piece in hand is what the test says
proc give {g joins} { dict set g piece [dict create joins $joins from {} came {}]; return $g }
# docked on these sites, whatever way it lies there
proc onto {g sites} {
    set F [${::G}::places_of $g]
    ${::G}::dock $g {*}[lindex [dict get $F [lsort -integer $sites] at] 0]
}
proc news {g what} { lmap n [${::G}::news $g] { if {[lindex $n 0] ne $what} continue; lrange $n 1 end } }

# --- as the prototype
foreach e $vatest::ENTRIES {
    set bad {}; set k 0
    foreach r [dict get [vatest::recorded $e] games] {
        set mode [lindex {calm clock} [dict get $r clock]]
        set g [${G}::start $level($e) $mode 1]
        foreach t [dict get $r turns] {
            if {$mode eq "clock"} {
                set g [${G}::tick $g [dict get $t dt]]
                if {abs([${G}::arrived $g] - [dict get $t came]) > 1e-4} { lappend bad "came [${G}::arrived $g] not [dict get $t came]" }
            }
            if {![dict exists $t joins]} { break }
            set g [onto [give $g [dict get $t joins]] [dict get $t docked]]
            if {[lsort [news $g fell]] ne [lsort [lmap q [dict get $t fell] {list $q}]]} { lappend bad "turn $k fell [news $g fell] not [dict get $t fell]" }
            if {[lsort [lmap id [dict keys [dict get $g weak]] {lsort -integer [dict get $g pieces $id]}]] ne [lsort [dict get $t weak]]} { lappend bad "turn $k weak" }
            incr k
        }
        set over [lindex [list [lindex {{} closed} [dict get $r closed]] lost] [dict get $r lost]]
        if {[dict get $g over] ne $over || [dict get $g n] != [dict get $r pieces] || [dict get $g fell] != [dict get $r fell]} { lappend bad "end [dict get $g over] [dict get $g n] [dict get $g fell]" }
        if {$mode eq "clock" && $over eq "closed" && abs([${G}::score $g] - [dict get $r time]) > 1e-3} { lappend bad "score [${G}::score $g] not [dict get $r time]" }
    }
    testkit same "game_match_$e: $k turns of three games" [lrange $bad 0 3] {}
}

# --- trembling, by hand, on T = 3
set l $level(1CWP)
set nb [dict get $l nb]; set ring [dict get $l ring]
# a five, and the sixes round it
set five [lsearch -integer $ring 5]
set around [lindex $nb $five]
set g [${G}::start $l calm 1]
set g [onto [give $g {5 {0 0 6} {0 1 6}}] [list $five [lindex $around 0] [lindex $around 1]]]
testkit same "game_tremble: the first piece is never judged" [list [news $g trembles] [dict size [dict get $g weak]]] {{} 0}
set g [onto [give $g {6 {0 0 6}}] [lrange $around 2 3]]
testkit same "game_none_before_three: nor the second" [list [news $g trembles] [dict size [dict get $g weak]]] {{} 0}
set g [onto [give $g {6}] [lindex $around 4]]
testkit same "game_tremble: a five and all its sixes: everything holds" [dict size [dict get $g weak]] 0
# outside them: a capsomer that touches one of them only
proc touching {g joins bonds} { lmap {sites x} [${::G}::places_of [give $g $joins]] { if {[dict get $x bonds] != $bonds} continue; set sites } }
set one [lindex [concat [touching $g {5} 1] [touching $g {6} 1]] 0]
set kind [lindex $ring $one]
set h [onto [give $g $kind] $one]
testkit same "game_tremble: a capsomer held by one bond trembles" [list [news $h trembles] [news $h fell]] [list [list $one] {}]
testkit same "game_tremble: and here said so before" [dict get [${G}::here [give $g $kind] $one 0] holds] 0
# saved: beside it, so that it has two
proc held {g} { concat {*}[lmap k {5 6} { concat {*}[dict keys [dict filter [${::G}::places_of [give $g $k]] script {sites x} {expr {[dict get $x bonds] >= 2}}]] }] }
set beside [lindex [lmap c [held $h] { if {$one ni [lindex $nb $c]} continue; set c }] 0]
set s [onto [give $h [lindex $ring $beside]] $beside]
testkit same "game_tremble: a neighbour saves it" [list [news $s holds] [news $s fell] [dict exists [dict get $s shell] $one]] [list [list $one] {} 1]
# not saved: a piece elsewhere
set far [lindex [lmap c [held $h] { if {$one in [lindex $nb $c]} continue; set c }] 0]
set f [onto [give $h [lindex $ring $far]] $far]
testkit same "game_tremble: not saved, it falls at the next docking" [list [news $f fell] [dict exists [dict get $f free] $one] [dict get $f fell]] [list [list $one] 1 1]
testkit err "a piece where it does not fit" { ${G}::dock $g $five 0 } "*does not fit*" {VIRUSASSEMBLER STATE*}

# --- whole games
proc whole {l mode seed who {dt 0}} {
    set g [${::G}::start $l $mode $seed]
    while {[dict get $g over] eq ""} {
        if {$mode eq "clock"} { set g [${::G}::tick $g $dt]; if {[dict get $g over] ne ""} { break } }
        set g [${::G}::dock $g {*}[${::P}::choose $g $who]]
    }
    return $g
}
set g [whole $level(1QGT) calm 11 best]
testkit same "game_closed_never_falls: closed, nothing trembles" [list [dict get $g over] [dict size [dict get $g free]] [dict size [dict get $g weak]] [llength [news $g closed]]] {closed 0 0 1}

# --- the clock
set g [${G}::start $level(1QGT) clock 3]
testkit same "game_clock: six loose at first" [${G}::loose $g] 6
set g [${G}::tick $g 10]
testkit near "game_clock: 0.21 a second" [${G}::loose $g] 8.1 1e-9
set g [${G}::tick $g 49]
testkit near "game_clock: more than 16 loose: the way to calm is offered" [${G}::loose $g] 18.39 1e-9
testkit same "game_clock: offered" [llength [news $g offer]] 1
set g [${G}::tick $g 1]
testkit same "game_clock: once" [llength [news $g offer]] 0
set lost [${G}::tick $g 10]
testkit same "game_clock: more than 20 and it is lost" [list [dict get $lost over] [llength [news $lost lost]]] {lost 1}
testkit err "game_clock: nothing to be done after that" { ${G}::dock $lost 0 0 } "*over*" {VIRUSASSEMBLER STATE*}
testkit err "game_clock: no undo" { ${G}::undo $g } "*clock*" {VIRUSASSEMBLER STATE*}
testkit err "game_clock: no hint" { ${G}::hint $g } "*clock*" {VIRUSASSEMBLER STATE*}
set g [${G}::start $level(3E8K) clock 3]
for {set i 0} {$i < 5} {incr i} { set g [${G}::dock $g {*}[${P}::choose $g best]] }
testkit same "game_clock: never fewer than four loose, however fast" [${G}::loose $g] 4
testkit check "game_clock: encapsulin cannot be lost" {[dict get [${G}::tick [${G}::start $level(3DKT) clock 1] 100000] over] eq ""}

# --- calm, and undo
set g [${G}::start $level(1CWP) calm 5]
testkit same "game_calm: time does not count" [${G}::tick $g 1000] [dict merge $g {news {}}]
set path {}; set shown {}
set h $g
for {set i 0} {$i < 9} {incr i} {
    set c [${P}::choose $h anywhere]
    lappend path $c; lappend shown [list [dict get $h piece] [dict get $h coming] [dict get $h shell] [dict get $h weak]]
    set h [${G}::dock $h {*}$c]
}
set end $h
for {set i 8} {$i >= 0} {incr i -1} {
    set h [${G}::undo $h]
    if {[list [dict get $h piece] [dict get $h coming] [dict get $h shell] [dict get $h weak]] ne [lindex $shown $i]} { lappend wrong $i }
}
testkit same "game_undo: back to the start, each step as it was" [info exists wrong] 0
testkit same "game_undo: the pieces are counted back" [dict get $h n] 0
testkit err "game_undo: no further" { ${G}::undo $h } "*nothing*" {VIRUSASSEMBLER STATE*}
foreach c $path { set h [${G}::dock $h {*}$c] }
testkit same "game_undo: the same moves, the same pieces" [list [dict get $h piece] [dict get $h shell]] [list [dict get $end piece] [dict get $end shell]]
set g2 [${G}::hint $g]
set at [dict get $g2 hinted]
set best [tcl::mathfunc::max {*}[lmap x [dict values [${G}::places_of $g]] {dict get $x bonds}]]
testkit same "game_hint: a place with the most bonds, counted as a piece" [list [dict get [${G}::here $g2 {*}$at] fits] [dict get [${G}::here $g2 {*}$at] bonds] [${G}::score $g2]] [list 1 $best 1]
set g3 [${G}::undo [${G}::dock $g2 {*}$at]]
testkit same "game_hint: for good" [${G}::score $g3] 1
testkit same "game_hint: asked twice in a turn, counted once" [${G}::score [${G}::hint $g2]] 1
testkit same "game_again: the same deal" [dict get [${G}::again $end] piece] [dict get $g piece]
testkit check "game_again: another seed, another deal" {[dict get [${G}::start $level(1CWP) calm 6] piece] ne [dict get $g piece]}

# --- the switch
set g [${G}::start $level(3E8K) clock 8]
for {set i 0} {$i < 4} {incr i} { set g [${G}::tick $g 6]; set g [${G}::dock $g {*}[${P}::choose $g glance]] }
set c [${G}::calm $g]
testkit same "game_switch: shell, piece and count kept" [lmap k {shell pieces weak piece coming n fell} {dict get $c $k}] [lmap k {shell pieces weak piece coming n fell} {dict get $g $k}]
testkit same "game_switch: calm, and all the protein there" [list [dict get $c mode] [${G}::loose $c]] [list calm [dict size [dict get $c free]]]
testkit err "game_switch: undo does not go back over it" { ${G}::undo $c } "*nothing*" {VIRUSASSEMBLER STATE*}
set d [${G}::dock $c {*}[${P}::choose $c best]]
testkit same "game_switch: but up to it" [dict get [${G}::undo $d] shell] [dict get $c shell]
testkit same "game_switch: scored in pieces from then on" [${G}::score $d] 5
testkit err "game_switch: there is no way back" { ${G}::calm $c } "*calm*" {VIRUSASSEMBLER STATE*}
testkit err "game_switch: nor when it is lost" { ${G}::calm $lost } "*over*" {VIRUSASSEMBLER STATE*}

# --- what the screen promises before a docking is what happens
set wrong {}; set said 0
foreach {e games} {1CWP 30 1QGT 30 3E8K 6 3J3Y 6} {
    for {set s 1} {$s <= $games} {incr s} {
        set g [${G}::start $level($e) calm $s]
        for {set i 0} {$i < 60 && [dict get $g over] eq ""} {incr i} {
            set to [${P}::choose $g [lindex {glance anywhere} [expr {$s % 2}]]]
            set here [${G}::here $g {*}$to]
            set id [dict get $g next]
            set g [${G}::dock $g {*}$to]
            incr said
            set holds [expr {![dict exists $g weak $id]}]
            if {[dict get $here holds] != $holds} { lappend wrong [list $e $s $i] }
        }
    }
}
testkit same "game_promise: $said dockings, holds or trembles as said before ([llength $wrong] not)" [lrange $wrong 0 2] {}
# and the bonds that go with a piece about to fall are told apart
set few 0; set odd 0
for {set s 1} {$s <= 20} {incr s} {
    set g [${G}::start $level(1QGT) calm $s]
    for {set i 0} {$i < 12 && [dict get $g over] eq ""} {incr i} {
        set to [${P}::choose $g anywhere]
        set here [${G}::here $g {*}$to]
        set id [dict get $g next]
        set was $g
        set g [${G}::dock $g {*}$to]
        if {[dict get $g over] ne ""} break
        set gone [concat {*}[lmap n [news $g fell] {lindex $n 0}]]
        set lost 0
        foreach c [dict get $g pieces $id] { foreach d [lindex [dict get $level(1QGT) nb] $c] { if {$d in $gone} { incr lost } } }
        if {$lost} { incr few }
        if {[dict get $here bonds] - [dict get $here stays] != $lost} { incr odd }
    }
}
testkit check "game_promise: bonds that stay ($few times some were to fall)" {$few > 5 && $odd == 0}
# a hint holds whenever some place does
set poor 0
for {set s 1} {$s <= 15} {incr s} {
    set g [${G}::start $level(1QGT) calm $s]
    for {set i 0} {$i < 8} {incr i} { set g [${G}::dock $g {*}[${P}::choose $g anywhere]] }
    set any 0
    dict for {sites x} [${G}::places_of $g] { if {[dict get [${G}::here $g {*}[lindex [dict get $x at] 0]] holds]} { set any 1 } }
    if {$any && ![dict get [${G}::here $g {*}[dict get [${G}::hint $g] hinted]] holds]} { incr poor }
}
testkit same "game_hint: it holds whenever some place does" $poor 0

# --- medals
set l $level(1QGT)
testkit same "game_medals: the clock: par × 6 and × 12 seconds" [lmap s {96 96.1 192 193} {${G}::medal $l clock $s}] {gold silver silver bronze}
testkit same "game_medals: calm: 10% and 40% over par, rounded up" [lmap s {16 18 19 23 24} {${G}::medal $l calm $s}] {gold gold silver silver bronze}
set g [whole $l clock 4 anywhere 3]
testkit near "game_medals: ten seconds for each that fell" [expr {[${G}::score $g] - [dict get $g t]}] [expr {10 * [dict get $g fell]}] 1e-9

# --- whatever is done, it adds up
proc adds {g} {
    set l [dict get $g level]
    set why {}
    if {[lsort -integer [concat [dict keys [dict get $g free]] [concat {*}[dict values [dict get $g pieces]]]]] ne [dict get $l open]} { lappend why "sites" }
    if {[lsort -integer [concat [dict get $l body] [concat {*}[dict values [dict get $g pieces]]]]] ne [lsort -integer [dict keys [dict get $g shell]]]} { lappend why "shell" }
    foreach id [dict keys [dict get $g weak]] { if {![dict exists $g pieces $id]} { lappend why "weak" } }
    set built [tcl::mathop::+ 0 {*}[lmap q [dict values [dict get $g pieces]] {llength $q}]]
    if {abs([${::G}::loose $g] + $built - [${::G}::arrived $g]) > 1e-6} { lappend why "loose" }
    if {[dict get $g came] > [llength [dict get $l open]] + 1e-9} { lappend why "came" }
    if {[dict get $g over] eq ""} {
        if {![dict size [${::G}::places_of $g]]} { lappend why "dead end" }
        # the cursor may stand wherever it fits
        set stands [${::G}::stands $g]
        dict for {sites x} [${::G}::places_of $g] { foreach at [dict get $x at] { if {[lindex $at 0] ni $stands} { lappend why "stand"; break } } }
    }
    return $why
}
set rng 2026; set wrong {}; set games 0; set steps 0
foreach {e many} {3DKT 500 1CWP 300 1QGT 120 3E8K 40 3J3Y 40} {
    for {set k 0} {$k < $many} {incr k} {
        incr games
        lassign [::virusassembler::pieces::pick $rng 2] m rng
        set g [${G}::start $level($e) [lindex {clock calm} $m] $rng]
        for {set i 0} {$i < 30 && [dict get $g over] eq ""} {incr i} {
            incr steps
            lassign [::virusassembler::pieces::pick $rng 12] what rng
            if {$what < 8} {
                set g [${G}::dock $g {*}[${P}::choose $g [lindex {anywhere anywhere glance best} [expr {$what % 4}]]]]
            } elseif {$what == 8} {
                catch {set g [${G}::undo $g]}
            } elseif {$what == 9} {
                catch {set g [${G}::hint $g]}
            } elseif {$what == 10} {
                set g [${G}::tick $g 12]
            } elseif {$i > 12} {
                catch {set g [${G}::calm $g]}
            }
            set why [adds $g]
            if {[llength $why]} { lappend wrong [list $e $k $i $why]; break }
        }
    }
}
testkit same "game_adds_up: $games games, $steps steps of anything" [lrange $wrong 0 3] {}
testkit done -min 49
