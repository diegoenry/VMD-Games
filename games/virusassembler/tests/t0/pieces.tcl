# T0 · pieces (lib/pieces.tcl): where they fit, as the prototype finds and as counted
# by hand; always cut from what is left; the generator the game's own.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests lattices.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::pieces
package require virusassembler::level
package require virusassembler::shell
package require vmdkit::json
testkit begin pieces
set P ::virusassembler::pieces

# --- by hand, on empty shells
foreach t {1 3} { lassign [vatest::t$t] c n; set nb($t) [dict get [::virusassembler::shell::lattice $c $n] nb] }
proc count {t joins} {
    set free [dict create]
    for {set i 0} {$i < [llength $::nb($t)]} {incr i} { dict set free $i 1 }
    dict size [${::P}::places $joins $::nb($t) $free {}]
}
testkit same "pieces_by_hand: T = 1: two 30 ways, a triangle 20, a bent row of three 60" [list [count 1 {5 {0 0 5}}] [count 1 {5 {0 0 5} {0 1 5}}] [count 1 {5 {0 0 5} {1 2 5}}]] {30 20 60}
testkit same "pieces_by_hand: T = 3: five with six 60, two sixes 30, two fives nowhere" [list [count 3 {5 {0 0 6}}] [count 3 {6 {0 0 6}}] [count 3 {5 {0 0 5}}]] {60 30 0}
set free [dict create]; for {set i 0} {$i < 12} {incr i} { dict set free $i 1 }
set F [${P}::places {5 {0 0 5}} $nb(1) $free {}]
testkit same "pieces_by_hand: a pair of fives covers its two sites two ways" [lsort -unique [lmap x [dict values $F] {llength [dict get $x at]}]] 2
# one site built: what touches it, and its bonds
set s [dict create 0 1]; set f [dict remove $free 0]
set F [${P}::places {5 {0 0 5}} $nb(1) $f $s]
testkit same "pieces_by_hand: beside one capsomer: 5 pairs with two bonds, 10 with one" [lsort [lmap x [dict values $F] {dict get $x bonds}]] [concat [lrepeat 10 1] [lrepeat 5 2]]

# --- as the prototype
testkit same "the prototype is the one recorded (python3 tools/record_prototype.py)" [lsort -unique [lmap e $vatest::ENTRIES {dict get [vatest::recorded $e] prototype}]] \
    [vmdkit files sha256 [file join $::plugintest::root docs superpowers specs 2026-12-16-capsid prototype.py]]
foreach e $vatest::ENTRIES {
    set l [vatest::level $e]; set L [dict get $l nb]
    set bad 0; set turns 0
    foreach g [dict get [vatest::recorded $e] games] {
        lassign [vatest::sets $l] free shell
        if {[dict get $g start] ne [dict get $l open]} { incr bad }
        foreach t [dict get $g turns] {
            if {![dict exists $t joins]} { break }
            incr turns
            set F [${P}::places [dict get $t joins] $L $free $shell]
            set got [lsort [dict keys $F]]
            set want [dict create]
            foreach x [dict get $t places] { dict set want [lindex $x 0] [lindex $x 1] }
            if {$got ne [lsort [dict keys $want]]} { incr bad }
            dict for {sites x} $F { if {![dict exists $want $sites] || [dict get $want $sites] != [dict get $x bonds]} { incr bad } }
            foreach c [dict get $t docked] { dict unset free $c; dict set shell $c 1 }
            foreach q [dict get $t fell] { foreach c $q { dict unset shell $c; dict set free $c 1 } }
        }
    }
    testkit same "pieces_match_$e: every place and its bonds, $turns turns" $bad 0
}

# --- dealt
foreach e $vatest::ENTRIES {
    set l [vatest::level $e]; set L [dict get $l nb]; set rings [dict get $l ring]
    set rng 12345; set misfit 0; set apart 0; set deals 0
    while {$deals < 400} {
        lassign [vatest::sets $l] free shell
        set bag {}
        while {[dict size $free] && $deals < 400} {
            lassign [${P}::deal $L $rng $free $shell 99 $bag] piece rng bag
            incr deals
            set at [${P}::lay [dict get $piece joins] $L [lindex [dict get $piece from] 0] [lsearch -integer [lindex $L [lindex [dict get $piece from] 0]] [lindex [dict get $piece came] 0]] $free]
            if {$at ne [dict get $piece from]} { incr misfit }
            if {![dict exists [${P}::places [dict get $piece joins] $L $free $shell] [lsort -integer $at]]} { incr misfit }
            # (one turn for each of its ring's sides, and it is round)
            set site [lindex $at 0]; set k [lindex $rings $site]
            if {[${P}::lay [dict get $piece joins] $L $site 0 $free] ne [${P}::lay [dict get $piece joins] $L $site $k $free]} { incr apart }
            foreach c $at { dict unset free $c; dict set shell $c 1 }
        }
    }
    testkit same "pieces_fit: $e: 400 deals, each fits where it was cut from" $misfit 0
    testkit same "pieces_round: $e: turned all the way round it is where it was" $apart 0
}
set l [vatest::level 3E8K]; lassign [vatest::sets $l] free shell
set rng 7; set bag {}; set sizes {}
for {set i 0} {$i < 8} {incr i} { lassign [${P}::deal [dict get $l nb] $rng $free $shell 99 $bag] piece rng bag; lappend sizes [llength [dict get $piece joins]] }
testkit same "pieces_bag: two of 2, four of 3, two of 4 in any eight" [lsort $sizes] {2 2 3 3 3 3 4 4}
lassign [${P}::deal [dict get $l nb] $rng $free $shell 1 {4}] piece
testkit same "pieces_bag: no larger than what is loose" [llength [dict get $piece joins]] 1

# --- the generator
proc some {seed n} { set out {}; for {set i 0} {$i < $n} {incr i} { lassign [${::P}::pick $seed 6] x seed; lappend out $x }; return $out }
testkit same "pieces_rng: the same seed, the same picks" [some 42 50] [some 42 50]
testkit check "pieces_rng: another seed, others" {[some 42 50] ne [some 43 50]}
set seen [dict create]
foreach x [some 99 6000] { dict incr seen $x }
testkit check "pieces_rng: each of six about as often ([dict values $seen])" {[lsort -integer [dict keys $seen]] eq {0 1 2 3 4 5} && [tcl::mathfunc::min {*}[dict values $seen]] > 880 && [tcl::mathfunc::max {*}[dict values $seen]] < 1120}
expr {srand(5)}; set a [expr {rand()}]; expr {srand(5)}; some [${P}::seed] 1000
testkit same "pieces_rng: the user's own random numbers are left alone" [expr {rand()}] $a
testkit check "pieces_rng: two seeds in a row differ" {[${P}::seed] != [${P}::seed]}
testkit done -min 27
