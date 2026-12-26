# Players made of code, for tests. fly: on the ground it tries a few things in its head (by the
# rules themselves) and does the one that gets furthest alive; in the air it goes on with it.
# reach: is there a way to a thing at all? It looks for one, the nearest places first.
namespace eval ::pilot {
    namespace import ::kinesinquest::rules::step
    # what it can do: which way, how many steps the jump key is held, whether it ducks
    variable PLANS {{1 0} {1 26} {1 12} {1 4} {0 0} {0 26} {-1 0} {-1 14} {1 0 1} {0 0 1}}
}

proc ::pilot::keys {plan i} {
    lassign $plan mx hold duck
    dict create mx $mx jump [expr {$i < $hold}] hop [expr {$hold && $i == 0}] shoot 0 put 0 duck [expr {$duck eq 1}] boost 0
}

proc ::pilot::Landed {st ev} { expr {[dict get $st ground] || [string match *boing* $ev]} }

# In front of the proteasome: where it is good to stand, else 0 (it is dead, or far).
proc ::pilot::Stand {st} {
    set b [dict get $st boss]
    if {$b eq "" || [dict get $b hp] <= 0 || [dict get $b x] - [dict get $st x] > 1100} { return 0 }
    # without a cargo or ATP, to where there is some
    set best [expr {[dict get $b x] - 260}]
    if {![dict get $st big]} {
        foreach {p k} [array get ::kinesinquest::level::Tile] { if {$k eq "C"} { set x [expr {[lindex [split $p ,] 0] * 48 + 24}]; if {$x < [dict get $b x] && $x > [dict get $b x] - 1100} { return $x } } }
    }
    if {[dict get $st atp] < 1} {
        set d 1e9
        foreach {p k} [array get ::kinesinquest::level::Tile] {
            lassign [split $p ,] c r
            if {$k eq "o" && $r == 11 && ![dict exists $st taken $p] && abs($c * 48 + 24 - [dict get $b x] + 550) < 550 && abs($c * 48 + 24 - [dict get $st x]) < $d} { set d [expr {abs($c * 48 + 24 - [dict get $st x])}]; set best [expr {$c * 48 + 24}] }
        }
    }
    return $best
}

# How good a plan is from here: how far it gets, standing or riding at the end.
proc ::pilot::worth {st plan} {
    set lives [dict get $st lives]
    set big [dict get $st big]
    set legs [dict get $st legs]
    for {set i 0} {$i < 100} {incr i} {
        set ev [step st [keys $plan $i]]
        if {[dict get $st mode] eq "won"} { return 1e6 }
        if {[dict get $st lives] < $lives} { return [expr {-1e5 + $i}] }
        if {$i > 14 && [Landed $st $ev]} break
    }
    set to [Stand $st]
    if {$to} { set far [expr {$to - abs([dict get $st x] - $to)}] } else { set far [dict get $st x] }
    # (it goes on a moment, so as not to land in front of something and be run into)
    expr {$far - $i * 0.4 - ($big && ![dict get $st big] ? 600 : 0) - ($legs && ![dict get $st legs] ? 300 : 0) + ([Landed $st $ev] ? 0 : -400) + (!$big && [dict get $st big] ? 400 : 0)}
}

# Level n from its start, or from st; watch is told each state and its events.
proc ::pilot::fly {n {watch ""} {most 240} {st ""}} {
    variable PLANS
    if {$st eq ""} { set st [::kinesinquest::rules::fresh $n] }
    set plan {0 0}
    set i 0
    set until 0
    set ev {}
    set furthest 0
    set since 0.0
    set way {}
    while {[dict get $st mode] in {play dead} && [dict get $st t] < $most} {
        if {[dict get $st mode] eq "play" && ([dict get $st ground] && $i >= $until || [string match *boing* $ev])} {
            set best -1e9
            foreach p $PLANS { set w [worth $st $p]; if {$w > $best} { set best $w; set plan $p } }
            set i 0
            set until [expr {[lindex $plan 1] ? 15 : 8}]
        }
        # no further for four seconds: it looks for a way, and goes it
        if {[dict get $st mode] eq "dead"} { set way {}; set furthest 0; set since [dict get $st t] }
        if {[dict get $st x] > $furthest + 24} { set furthest [dict get $st x]; if {![llength $way]} { set since [dict get $st t] } }
        if {![llength $way] && [Landed $st $ev] && [dict get $st t] - $since > 4 && ![Stand $st]} {
            variable goal [expr {$furthest + 150}]
            reach $st [list $goal 200] {[dict get $st x] > $::pilot::goal && [Landed $st $ev]} 3000
            variable Path
            set way $Path
            set since [dict get $st t]
        }
        if {[llength $way]} {
            set ev [step st [lindex $way 0]]
            set way [lrange $way 1 end]
            set i 0
            set until 0
            if {![llength $way]} { set furthest [dict get $st x]; set since [dict get $st t] }
            if {$watch ne ""} { uplevel #0 [list {*}$watch $st $ev {}] }
            continue
        }
        set in [keys $plan $i]
        incr i
        # what is in the way and can be shot is
        if {[dict get $st big] && [dict get $st atp] && $i % 14 == 3} {
            foreach {- f} [dict get $st foes] { set d [expr {[dict get $f x] - [dict get $st x]}]; if {$d > 40 && $d < 300 && [dict get $f y] == [dict get $st y]} { dict set in shoot 1 } }
            foreach a {1 2 3 4} { set c [expr {int([dict get $st x] / 48) + $a}]; set r [expr {int([dict get $st y] / 48) - 1}]; if {[::kinesinquest::level::at $c $r] in {T B} && ![dict exists $st taken $c,$r]} { dict set in shoot 1 } }
        }
        if {[Stand $st] && [::kinesinquest::rules::boss_does $st] eq "open" && [dict get $st face] > 0 && [dict get $st y] > 500 && $i % 13 == 3} { dict set in shoot 1 }
        set ev [step st $in]
        if {$watch ne ""} { uplevel #0 [list {*}$watch $st $ev $in] }
    }
    return $st
}

# From a state: how many tries it takes until done (an expression of st) holds, 0 when none does.
# to: the place looked for, in units. The keys that lead there are left in Path.
proc ::pilot::reach {st to done {most 6000}} {
    lassign $to gx gy
    set moves {}
    foreach mx {1 -1 0} { foreach hold {0 5 12 40} { lappend moves [list $mx $hold] } }
    lappend moves {1 0 1} {-1 0 1}
    set open [list [list 0 $st {}]]
    variable Path {}
    array set seen {}
    set n 0
    while {[llength $open]} {
        lassign [lindex $open 0] - st0 path
        set open [lrange $open 1 end]
        foreach move $moves {
            if {[incr n] > $most} { return 0 }
            set st $st0
            for {set i 0} {$i < 100} {incr i} {
                set ev [step st [keys $move $i]]
                if {[expr $done]} { foreach {m k} [concat $path [list $move [incr i]]] { for {set j 0} {$j < $k} {incr j} { lappend Path [keys $m $j] } }; return $n }
                if {[dict get $st mode] ne "play" || [dict get $st lives] < [dict get $st0 lives]} break
                # (cut now and then in the air as well, to turn there)
                if {$i >= 9 && ([Landed $st $ev] || $i % 20 == 19)} break
            }
            if {[dict get $st mode] ne "play" || [dict get $st lives] < [dict get $st0 lives]} continue
            if {$i < 100} { incr i }
            set key [expr {int([dict get $st x] / 20)}],[expr {int([dict get $st y] / 20)}],[expr {[dict get $st vy] > 0}],[dict get $st big],[dict get $st legs],[expr {int([dict get $st t] / 1.5) % 4}]
            if {[info exists seen($key)]} continue
            set seen($key) 1
            set d [expr {hypot([dict get $st x] - $gx, 1.5 * ([dict get $st y] - $gy)) + 40 * ([dict get $st t] - [dict get $st0 t])}]
            set at [lsearch -real -bisect -index 0 $open $d]
            set open [linsert $open [expr {$at + 1}] [list $d $st [concat $path [list $move $i]]]]
        }
    }
    return 0
}
