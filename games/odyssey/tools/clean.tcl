# Flies all 360 layouts of a difficulty with the pilot of the tests, every leg with no air
# saved, and says which are not clean. From the repository's folder,
# about a minute each:   tclsh8.6 games/odyssey/tools/clean.tcl 0   (then 1, 2)

lappend auto_path [pwd]
package require odyssey::rescue
source -encoding utf-8 games/odyssey/tests/pilot.tcl
lassign $argv level from to
if {$from eq ""} { set from 0; set to 359 }
set bad {}
set how {}
for {set turn $from} {$turn <= $to} {incr turn} {
    foreach course {0 1 2 3 4 5 6} {
        # (7919 is 359 modulo 360: each leg is turned a degree back from the one before)
        set r [::pilot::leg $course $level [expr {$turn - [lindex {0 1 2 3 3 4 5} $course]}]]
        if {$r ne "clean"} { lappend bad $turn; lappend how "$turn/$course $r" }
    }
}
puts "level $level, $from to $to: {[lsort -integer -unique $bad]}"
puts "  [join $how {; }]"
