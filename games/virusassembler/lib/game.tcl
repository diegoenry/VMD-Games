# virusassembler::game — the rules (pure Tcl). A game is a dict; every action takes
# one and returns the next, so that going back is keeping the old ones.
#
#   level mode began seed rng bag     what is played, how, and its chance
#   free shell                        sites empty and built (keys)
#   pieces                            id → the sites of each piece docked, in order
#   weak                              id → dockings it has been trembling for
#   piece coming fits                 in hand, the next; {joins places} of the one in hand
#   n fell hints t came               pieces used, fallen, hints, seconds, capsomers that
#                                     came by themselves (arrived counts the others too)
#   hinted                            {site spin} of the hint asked for, or ""
#   over                              "", closed or lost
#   undo                              the games before each docking, the last at the end
#   news                              what the last action did: {docked sites} {fell sites}
#                                     {holds sites} {trembles sites} {swapped} {offer}
#                                     {closed} {lost}

package require Tcl 8.6-
package require virusassembler::pieces 0.1

namespace eval ::virusassembler::game {
    variable WEAK 1.5          ;# a piece with fewer bonds than this a capsomer trembles
    variable SAVE 1            ;# dockings to secure it before it falls
    variable JUDGED 3          ;# pieces docked before any is judged
    variable FELL 10           ;# seconds a fallen piece adds to the time
    variable START 6           ;# capsomers loose at first,
    variable FLOOR 4           ;# never fewer,
    variable CLUMP 20          ;# and with more than this they clump
    variable OFFER 16          ;# more than this: the way to calm is offered
}

proc ::virusassembler::game::Refuse {text} { return -code error -errorcode {VIRUSASSEMBLER STATE} $text }

# --- beginning ------------------------------------------------------------------------------------

proc ::virusassembler::game::start {level mode seed} {
    variable START
    if {$mode ni {clock calm}} { return -code error -errorcode {VIRUSASSEMBLER VALUE} "a game is played against the clock or calm, not \"$mode\"" }
    set free [dict create]; set shell [dict create]
    foreach c [dict get $level open] { dict set free $c 1 }
    foreach c [dict get $level body] { dict set shell $c 1 }
    set all [dict size $free]
    set came $all
    if {$mode eq "clock"} { set came [expr {min($all, $START)}] }
    set g [dict create level $level mode $mode began $mode seed $seed rng $seed bag {} free $free shell $shell \
        pieces [dict create] weak [dict create] piece "" coming "" fits "" n 0 fell 0 hints 0 t 0.0 came $came hinted "" \
        offered 0 over "" undo {} next 1 news {}]
    Turn $g
}

# The same deal from the beginning.
proc ::virusassembler::game::again {g} { start [dict get $g level] [dict get $g began] [dict get $g seed] }

# A turn begins: the next piece comes to hand, exchanged when it fits nowhere, and
# another is dealt to be shown.
proc ::virusassembler::game::Turn {g} {
    dict set g hinted ""
    set loose [loose $g]
    dict set g piece [dict get $g coming]
    if {[dict get $g piece] eq ""} {
        set g [Deal $g piece $loose]
    }
    dict set g fits ""
    set F [places_of $g]
    if {![dict size $F]} {
        set g [Deal $g piece $loose]
        set F [places_of $g]
        dict lappend g news swapped
    }
    dict set g fits [list [dict get $g piece joins] $F]
    Deal $g coming $loose
}

proc ::virusassembler::game::Deal {g what loose} {
    lassign [::virusassembler::pieces::deal [dict get $g level nb] [dict get $g rng] [dict get $g free] [dict get $g shell] $loose [dict get $g bag]] piece rng bag
    dict set g $what $piece
    dict set g rng $rng
    dict set g bag $bag
}

# --- reading ----------------------------------------------------------------------------------------

# Capsomers there, built or loose: what came by itself, and whatever more it takes to
# have FLOOR of them loose.
proc ::virusassembler::game::arrived {g} {
    variable FLOOR
    set all [llength [dict get $g level open]]
    expr {min($all, max([dict get $g came], $all - [dict size [dict get $g free]] + $FLOOR))}
}
proc ::virusassembler::game::loose {g} {
    expr {[arrived $g] - [llength [dict get $g level open]] + [dict size [dict get $g free]]}
}
proc ::virusassembler::game::left {g} { dict size [dict get $g free] }
proc ::virusassembler::game::news {g} { dict get $g news }

# Every place the piece in hand fits (pieces::places).
proc ::virusassembler::game::places_of {g} {
    set joins [dict get $g piece joins]
    if {[lindex [dict get $g fits] 0] eq $joins} { return [lindex [dict get $g fits] 1] }
    ::virusassembler::pieces::places $joins [dict get $g level nb] [dict get $g free] [dict get $g shell]
}

# The piece in hand with its first capsomer on site at spin: {fits sites bonds stays
# holds}; sites in the piece's order, {} when it does not fit. stays are the bonds
# without those to pieces this docking would let fall; holds is what dock would find.
proc ::virusassembler::game::here {g site spin} {
    variable WEAK
    variable JUDGED
    set nb [dict get $g level nb]
    set at [::virusassembler::pieces::lay [dict get $g piece joins] $nb $site $spin [dict get $g free]]
    set bonds [::virusassembler::pieces::bonds $nb $at [dict get $g shell]]
    if {![llength $at] || (!$bonds && [dict size [dict get $g shell]])} { return {fits 0 sites {} bonds 0 stays 0 holds 0} }
    if {![dict size [dict get $g weak]]} {
        # (nothing trembles, so nothing falls)
        set holds [expr {$bonds >= $WEAK * [llength $at] || [dict size [dict get $g pieces]] + 1 < $JUDGED || [llength $at] == [left $g]}]
        return [dict create fits 1 sites $at bonds $bonds stays $bonds holds $holds]
    }
    set id [dict get $g next]
    set after [Judge [Place $g $id $at]]
    set stays $bonds
    foreach n [dict get $after news] {
        if {[lindex $n 0] ne "fell"} { continue }
        foreach c $at { foreach d [lindex $nb $c] { if {$d in [lindex $n 1]} { incr stays -1 } } }
    }
    dict create fits 1 sites $at bonds $bonds stays $stays holds [expr {![dict exists $after weak $id]}]
}

# The piece id put on its sites.
proc ::virusassembler::game::Place {g id sites} {
    dict set g news {}
    dict set g pieces $id [lsort -integer $sites]
    foreach c $sites { dict unset g free $c; dict set g shell $c 1 }
    return $g
}

# After a docking: what holds too loosely trembles, and falls if this docking did not
# help it. In the order they were docked, the last one last. Nothing is judged before
# three pieces are on, nor when the shell is closed.
proc ::virusassembler::game::Judge {g} {
    variable WEAK
    variable SAVE
    variable JUDGED
    set nb [dict get $g level nb]
    foreach q [dict keys [dict get $g pieces]] {
        if {[dict size [dict get $g pieces]] < $JUDGED || ![dict size [dict get $g free]]} { break }
        set mine [dict get $g pieces $q]
        set bonds [expr {[::virusassembler::pieces::bonds $nb $mine [dict get $g shell]] - [Within $nb $mine]}]
        if {$bonds >= $WEAK * [llength $mine]} {
            if {[dict exists $g weak $q]} { dict unset g weak $q; dict lappend g news [list holds $mine] }
        } elseif {![dict exists $g weak $q]} {
            dict set g weak $q 1
            dict lappend g news [list trembles $mine]
        } elseif {[dict get $g weak $q] >= $SAVE} {
            dict unset g pieces $q
            dict unset g weak $q
            foreach c $mine { dict unset g shell $c; dict set g free $c 1 }
            dict incr g fell
            dict lappend g news [list fell $mine]
        } else {
            dict set g weak $q [expr {[dict get $g weak $q] + 1}]
        }
    }
    return $g
}

# The sites the cursor visits: where the piece's first capsomer could stand with some
# capsomer of the piece touching the shell.
proc ::virusassembler::game::stands {g} {
    set nb [dict get $g level nb]
    set free [dict get $g free]
    set ring [dict get $g piece joins]
    set far [llength $ring]
    set ring [lindex $ring 0 0]
    set near [dict get $g shell]
    if {![dict size $near]} { set near $free }
    set edge [dict keys $near]
    for {set i 0} {$i < $far} {incr i} {
        set next {}
        foreach c $edge { foreach d [lindex $nb $c] { if {![dict exists $near $d]} { dict set near $d 1; lappend next $d } } }
        set edge $next
    }
    lmap c [lsort -integer [dict keys $free]] { if {![dict exists $near $c] || [llength [lindex $nb $c]] != $ring} { continue }; set c }
}

# Seconds with what the falls cost, or pieces with the hints.
proc ::virusassembler::game::score {g} {
    variable FELL
    if {[dict get $g mode] eq "clock"} { return [expr {[dict get $g t] + $FELL * [dict get $g fell]}] }
    expr {[dict get $g n] + [dict get $g hints]}
}

# The scores that win gold and silver.
proc ::virusassembler::game::marks {level mode} {
    set par [dict get $level par]
    if {$mode eq "clock"} { return [list [expr {6 * $par}] [expr {12 * $par}]] }
    # (10% and 40% more, rounded up)
    list [expr {(11 * $par + 9) / 10}] [expr {(14 * $par + 9) / 10}]
}
proc ::virusassembler::game::medal {level mode score} {
    foreach {gold silver} [marks $level $mode] break
    if {$score <= $gold} { return gold }
    if {$score <= $silver} { return silver }
    return bronze
}

# --- doing ------------------------------------------------------------------------------------------

proc ::virusassembler::game::Going {g} {
    if {[dict get $g over] ne ""} { Refuse "this game is over: start again, or another" }
}

# Time goes by: protein arrives.
proc ::virusassembler::game::tick {g dt} {
    variable CLUMP
    variable OFFER
    dict set g news {}
    if {[dict get $g over] ne "" || [dict get $g mode] ne "clock"} { return $g }
    dict set g t [expr {[dict get $g t] + $dt}]
    dict set g came [expr {min([llength [dict get $g level open]], [dict get $g came] + [dict get $g level pace] * $dt)}]
    set loose [loose $g]
    if {$loose > $CLUMP} {
        dict set g over lost
        dict lappend g news lost
    } elseif {$loose > $OFFER && ![dict get $g offered]} {
        dict set g offered 1
        dict lappend g news offer
    }
    return $g
}

# The piece in hand docked with its first capsomer on site at spin.
proc ::virusassembler::game::dock {g site spin} {
    Going $g
    set here [here $g $site $spin]
    if {![dict get $here fits]} { Refuse "the piece does not fit there" }
    set before [dict remove $g undo]
    dict set g came [arrived $g]
    set sites [lsort -integer [dict get $here sites]]
    set id [dict get $g next]
    dict set g next [expr {$id + 1}]
    dict incr g n
    set g [Place $g $id $sites]
    dict set g news [list [list docked $sites]]
    set g [Judge $g]
    if {[dict get $g mode] eq "calm"} { dict lappend g undo $before }
    if {![dict size [dict get $g free]]} {
        # closed: everything has its neighbours
        dict for {q -} [dict get $g weak] { dict lappend g news [list holds [dict get $g pieces $q]] }
        dict set g weak [dict create]
        dict set g over closed
        dict set g hinted ""
        dict lappend g news closed
        return $g
    }
    Turn $g
}

# Bonds among a piece's own capsomers, counted from both sides.
proc ::virusassembler::game::Within {nb sites} {
    set n 0
    foreach c $sites { foreach d [lindex $nb $c] { if {$d in $sites} { incr n } } }
    return $n
}

# From the clock to calm: everything stays, the rest of the protein is there, and
# there is no way back.
proc ::virusassembler::game::calm {g} {
    Going $g
    if {[dict get $g mode] eq "calm"} { Refuse "this game is calm already" }
    dict set g mode calm
    dict set g came [llength [dict get $g level open]]
    dict set g undo {}
    dict set g news {}
}

# The game before the last docking; the hints asked for stay counted.
proc ::virusassembler::game::undo {g} {
    Going $g
    if {[dict get $g mode] eq "clock"} { Refuse "against the clock nothing can be undone" }
    if {![llength [dict get $g undo]]} { Refuse "there is nothing to undo" }
    set was [dict get $g undo]
    set h [lindex $was end]
    dict set h undo [lrange $was 0 end-1]
    dict set h hints [dict get $g hints]
    dict set h news {}
}

# A good place for the piece in hand, for the price of a piece (once a turn).
proc ::virusassembler::game::hint {g} {
    Going $g
    if {[dict get $g mode] eq "clock"} { Refuse "against the clock there are no hints" }
    dict set g news {}
    if {[dict get $g hinted] ne ""} { return $g }
    dict incr g hints
    dict set g hinted [::virusassembler::players::advise $g]
}

package provide virusassembler::game 0.1.0
