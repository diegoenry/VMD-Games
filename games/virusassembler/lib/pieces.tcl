# virusassembler::pieces — the pieces of the game: cut, dealt, and where they fit
# (pure Tcl; the prototype's lay, cut, places and deal).
#
# A shell is nb: for each site its neighbours in order round it. What is empty and
# what is built are dicts with a key for each site, free and shell.
#
# A piece is {joins from came}. joins says what it is, wherever it lies: first the
# ring size of its first capsomer, the one the cursor holds; then for each other
# one {to edge ring}: joined to capsomer number to, through the edge counted from
# the edge that one was reached by, and its ring size. from are the sites it was
# cut from, and came the neighbour each was reached from there (its picture).

package require Tcl 8.6-

namespace eval ::virusassembler::pieces {
    # capsomers a piece: drawn from a bag of these, filled again when empty
    variable BAG {2 3 3 4}
}

# --- chance: the game's own, so that a game can be played again ---------------------------------

# A number from 0 to n − 1, and the generator's next state.
proc ::virusassembler::pieces::pick {rng n} {
    set rng [expr {($rng * 25214903917 + 11) & 281474976710655}]
    list [expr {($rng >> 17) % $n}] $rng
}

# A new state, from the clock.
proc ::virusassembler::pieces::seed {} {
    variable Seeds
    expr {([clock microseconds] * 2862933555 + [pid] * 7919 + [incr Seeds] * 104729) & 281474976710655}
}

# --- where a piece lies -------------------------------------------------------------------------

# The sites a piece covers with its first capsomer on site, its first edge toward
# the site's neighbour number spin: in the piece's order, or {} when it does not fit.
proc ::virusassembler::pieces::lay {joins nb site spin free} {
    set mine [lindex $nb $site]
    if {[llength $mine] != [lindex $joins 0 0] || ![dict exists $free $site]} { return {} }
    set at [list $site]
    set came [list [lindex $mine [expr {$spin % [llength $mine]}]]]
    foreach join [lrange $joins 1 end] {
        foreach {to edge ring} $join break
        set p [lindex $at $to]
        set round [lindex $nb $p]
        set q [lindex $round [expr {([lsearch -integer $round [lindex $came $to]] + $edge) % [llength $round]}]]
        if {![dict exists $free $q] || $q in $at || [llength [lindex $nb $q]] != $ring} { return {} }
        lappend at $q
        lappend came $p
    }
    return $at
}

# How many neighbours the sites have among what is built.
proc ::virusassembler::pieces::bonds {nb sites shell} {
    set n 0
    foreach c $sites { foreach d [lindex $nb $c] { if {[dict exists $shell $d]} { incr n } } }
    return $n
}

# Every place a piece fits and, when something is built, touches it: the sites it
# covers, in order of their numbers → {bonds at}, at the {site spin} that put it there.
proc ::virusassembler::pieces::places {joins nb free shell} {
    set out [dict create]
    set ring [lindex $joins 0 0]
    set begun [dict size $shell]
    dict for {site -} $free {
        if {[llength [lindex $nb $site]] != $ring} { continue }
        for {set spin 0} {$spin < $ring} {incr spin} {
            set at [lay $joins $nb $site $spin $free]
            if {![llength $at]} { continue }
            set key [lsort -integer $at]
            if {![dict exists $out $key]} {
                set n [bonds $nb $key $shell]
                if {$begun && !$n} { continue }
                dict set out $key [dict create bonds $n at {}]
            }
            dict with out $key { lappend at [list $site $spin] }
        }
    }
    return $out
}

# --- cutting and dealing ------------------------------------------------------------------------

# A piece of size capsomers (fewer when no more hang together) cut from the empty
# sites, its first beside what is built, so that it fits there: {piece rng}.
proc ::virusassembler::pieces::cut {nb rng free shell size} {
    set ready [lsort -integer [dict keys $free]]
    set beside [lmap c $ready { if {![bonds $nb [list $c] $shell]} { continue }; set c }]
    if {[llength $beside]} { set ready $beside }
    lassign [pick $rng [llength $ready]] k rng
    set site [lindex $ready $k]
    set mine [lindex $nb $site]
    lassign [pick $rng [llength $mine]] k rng
    set at [list $site]; set came [list [lindex $mine $k]]; set joins [list [llength $mine]]
    while {[llength $at] < $size} {
        set ways {}
        set i 0
        foreach p $at from $came {
            set round [lindex $nb $p]
            set n [llength $round]
            set first [lsearch -integer $round $from]
            for {set e 0} {$e < $n} {incr e} {
                set q [lindex $round [expr {($first + $e) % $n}]]
                if {[dict exists $free $q] && $q ni $at} { lappend ways [list $i $e $q $p] }
            }
            incr i
        }
        if {![llength $ways]} { break }
        lassign [pick $rng [llength $ways]] k rng
        lassign [lindex $ways $k] i e q p
        lappend at $q; lappend came $p; lappend joins [list $i $e [llength [lindex $nb $q]]]
    }
    list [dict create joins $joins from $at came $came] $rng
}

# The next piece: {piece rng bag}. No larger than what is loose.
proc ::virusassembler::pieces::deal {nb rng free shell loose bag} {
    variable BAG
    if {![llength $bag]} {
        set left $BAG
        while {[llength $left]} {
            lassign [pick $rng [llength $left]] k rng
            lappend bag [lindex $left $k]
            set left [lreplace $left $k $k]
        }
    }
    set size [expr {min([lindex $bag end], [dict size $free], max(1, int($loose)))}]
    lassign [cut $nb $rng $free $shell $size] piece rng
    list $piece $rng [lrange $bag 0 end-1]
}

package provide virusassembler::pieces 0.1.0
