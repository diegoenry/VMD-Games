# virusassembler::mature — a closed shell that grows into its second state (HK97: the
# round prohead into the angular head).
#
# Every chain goes from its place in the one entry to its place in the other, turned
# and moved by its share of the way and bent by its share of the rest (shell::tween).
# The shell is symmetric: only the few different chains are worked out, and VMD puts
# the copies where they belong. That is done in the background from the first docking
# on, into a molecule the scene has made for it, out of sight; then it is only played.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::vmd
package require vmdkit::job
package require virusassembler::vec 0.1
package require virusassembler::shell 0.1
package require virusassembler::scene 0.1

namespace eval ::virusassembler::mature {
    variable JOBS VirusAssemblerMature
    variable STEPS 31
    variable Ready 0
    variable Job ""
    variable Failed 0          ;# 1: it was tried, and cannot be done
    variable Hold 0            ;# 1: the work waits (for a test)
}

proc ::virusassembler::mature::is_ready {} { variable Ready; return $Ready }
proc ::virusassembler::mature::is_coming {} { variable Job; expr {$Job ne ""} }

# The work begun, when the level has a second state and it is not done or on its way.
proc ::virusassembler::mature::prepare {level} {
    variable JOBS
    variable Ready
    variable Job
    variable Failed
    if {![dict exists $level then] || $Ready || $Failed || $Job ne ""} { return }
    set Job [vmdkit job start [list ::virusassembler::mature::Work $level] -host $JOBS -label "Virus Assembler: the shell's second state" \
        -slice 8 -done ::virusassembler::mature::Done]
}

proc ::virusassembler::mature::Done {status} {
    variable Ready
    variable Job
    set Job ""
    switch -- [dict get $status state] {
        done { set Ready 1 }
        failed {
            variable Failed 1
            vmdkit log warning "Virus Assembler: the shell will not grow up: [dict get $status error]"
        }
    }
}

proc ::virusassembler::mature::Work {level} {
    variable STEPS
    variable Hold
    # the different chains: {its points at each step}, each in its own frame
    set ways [dict create]
    set plan {}
    set five {}; set at 0
    set c 0; set done 0
    set total [expr {10 + 2 * $STEPS}]
    foreach mine [dict get $level chains] other [dict get $level then chains] {
        foreach a $mine b $other {
            set s [lindex $a 0]; set m [lindex $a 1]
            set t [lindex $b 0]; set n [lindex $b 1]
            set go [::virusassembler::vec::compose [::virusassembler::vec::back $m] $n]
            # (the same for every copy of a chain, but for the entries' last digits)
            set key [list $s $t [lmap x $go {format %.0f [expr {$x * 2}]}]]
            if {![dict exists $ways $key]} {
                set to [lmap p [lindex [dict get $level then to] $t] {::virusassembler::vec::moved $go $p}]
                dict set ways $key [::virusassembler::shell::tween [lindex [dict get $level then from] $s] $to $STEPS]
                vmdkit job tick [incr done] $total
            }
            set k [llength [lindex [dict get $ways $key] 0]]
            lappend plan [list $key $m $at [expr {$at + $k - 1}]]
            if {[lindex [dict get $level ring] $c] == 5} { lappend five $at [expr {$at + $k - 1}] }
            incr at $k
        }
        incr c
    }
    while {$Hold} { after 10; vmdkit job tick $done $total }
    set m [::virusassembler::scene::mol_of mature]
    vmdkit vmd scope {
        set pent [vmdkit vmd sel $m [join [lmap {a b} $five {string cat "index $a to $b"}] " or "]]
        $pent set resid 5
    }
    ::virusassembler::scene::Surface $m $::virusassembler::scene::COARSE $::virusassembler::scene::SIX "not resid 5"
    ::virusassembler::scene::Surface $m $::virusassembler::scene::COARSE $::virusassembler::scene::FIVE "resid 5"
    for {set f 1} {$f < $STEPS} {incr f} { animate dup frame 0 $m; if {$f % 5 == 0} { vmdkit job tick [incr done] $total } }
    # (one selection a chain, for all the steps: making one takes longer than using it;
    # and its way and its move as VMD takes it, found once: not at every step)
    vmdkit vmd scope {
        set sels {}; set steps {}; set moves {}
        foreach p $plan {
            lappend sels [vmdkit vmd sel $m "index [lindex $p 2] to [lindex $p 3]"]
            lappend steps [dict get $ways [lindex $p 0]]
            foreach {r1 r2 r3 t1 r4 r5 r6 t2 r7 r8 r9 t3} [lindex $p 1] break
            lappend moves [list [list $r1 $r2 $r3 $t1] [list $r4 $r5 $r6 $t2] [list $r7 $r8 $r9 $t3] {0 0 0 1}]
            if {[llength $sels] % 20 == 0} { vmdkit job tick $done $total }
        }
        for {set f 0} {$f < $STEPS} {incr f} {
            set n 0
            foreach s $sels way $steps move $moves {
                $s frame $f
                $s set {x y z} [lindex $way $f]
                $s move $move
                if {[incr n] % 10 == 0} { vmdkit job tick $done $total }
            }
            vmdkit job tick [incr done] $total
        }
    }
    molinfo $m set frame 0
}

# The share u of the way: the shell's molecule gives way to this one.
proc ::virusassembler::mature::show {u} {
    variable STEPS
    set m [::virusassembler::scene::mol_of mature]
    if {![molinfo $m get drawn]} {
        molinfo $m set drawn 1
        molinfo [::virusassembler::scene::mol_of shell] set drawn 0
    }
    set f [expr {int(round($u * ($STEPS - 1)))}]
    if {[molinfo $m get frame] != $f} { molinfo $m set frame $f }
}

# Out of sight, for another game on the level.
proc ::virusassembler::mature::away {} {
    set m [::virusassembler::scene::mol_of mature]
    if {$m ne ""} { molinfo $m set drawn 0 }
}

# The work stopped and forgotten (its molecule goes with the scene's).
proc ::virusassembler::mature::drop {} {
    variable Ready
    variable Job
    if {$Job ne ""} { catch {vmdkit job cancel $Job} }
    set Job ""
    set Ready 0
    variable Failed 0
}

package provide virusassembler::mature 0.1.0
