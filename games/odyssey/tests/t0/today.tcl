# T0 · The rules are today's: the rescues recorded from the game's first version (tools/record_today.tcl),
# thirty of them, three difficulties, both routes, four kinds of pilot. The same keys at the
# same steps give the same place, air, shields, points and end.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin today
package require odyssey::rescue
package require vmdkit::files

set names {Left left Right right Up up Down down d act f faster b slower g focus}
set runs 0
foreach file [lsort [glob [file join $::plugintest::root tests fixtures today_*.txt]]] {
    foreach line [split [string trim [vmdkit files read_text $file]] \n] {
        incr runs
        set run [::odyssey::rescue::new [dict get $line level] [dict get $line seed]]
        set keys [dict get $line keys]
        set rows [dict get $line rows]
        set last [lindex $rows end-1]
        set wrong {}
        set k 0
        for {set n 0} {$n <= $last && ![llength $wrong]} {incr n} {
            while {$k < [llength $keys] && [lindex $keys $k] == $n} {
                lassign [::odyssey::rescue::press $run [dict get $names [lindex $keys $k+1]]] run
                incr k 2
            }
            if {$n == $last} break
            lassign [::odyssey::rescue::step $run 0.05] run
            if {[dict exists $rows [expr {$n + 1}]]} {
                set st [dict get $run st]
                set now [list [dict get $run index] [dict get $st course]]
                foreach v {s x y air} { lappend now [dict get $st $v] }
                lappend now [dict get $st lives] [dict get $st points] [dict get $st made]
                foreach a $now b [dict get $rows [expr {$n + 1}]] {
                    if {abs($a - $b) > 2e-5} { set wrong [list step [expr {$n + 1}] got $now want [dict get $rows [expr {$n + 1}]]]; break }
                }
            }
        }
        testkit same "[file tail $file] [dict get $line branch] [dict get $line seed] [dict get $line how]" $wrong {}
        lassign [dict get $line end] state gold retries shields score secs
        testkit same "its end" [list [dict get $run at] [dict get $run golds] [dict get $run retries] [dict get $run shields] [dict get $run bank]] \
            [list [dict get {won home flight flight} $state] $gold $retries $shields $score]
        testkit near "its time" [dict get $run seconds] $secs 0.002
    }
}
testkit same "all of them" $runs 30
testkit done -min 90
