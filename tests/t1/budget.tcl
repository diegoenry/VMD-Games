# T1 · the time budget, on every level: opened in 3 s (the cone in 12), again and shut
# as fast; a step of play 6 ms or less with things moving, a docking 100 ms, a move of
# the cursor 20 ms. A Mac with other work to do is slower now and then: the best of
# three is the plugin's.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-budget-[pid]-[clock clicks]"]
package require virusassembler
testkit begin budget
set A ::virusassembler::play
set ${A}::Timer 0
proc ms {script} { set t [clock microseconds]; uplevel 1 $script; expr {([clock microseconds] - $t) / 1000.0} }
proc best {n script} { tcl::mathfunc::min {*}[lmap i [lrepeat $n 0] {uplevel 1 [list ms $script]}] }
proc at_best {who} { lassign [::virusassembler::players::choose $::virusassembler::play::G $who] s k; virusassembler site $s; virusassembler turn [expr {$k - $::virusassembler::play::Spin}] }
foreach level {1 2 3 4 5} most {3000 3000 3000 3000 12000} {
    set first [ms { virusassembler play $level -mode clock }]
    set again [ms { virusassembler play $level -mode clock }]
    set shut [ms { virusassembler stop }]
    virusassembler play $level -mode clock
    set dock {}; set move {}; set step {}
    for {set i 0} {$i < 6 && [dict get [virusassembler status] state] eq "playing"} {incr i} {
        at_best anywhere
        lappend dock [ms { virusassembler dock; for {set j 0} {$j < 6} {incr j} { ${A}::step 0.05 } }]
        foreach key {Right Up Left Down e} { lappend move [ms { ${A}::press $key }] }
        for {set j 0} {$j < 12} {incr j} { lappend step [ms { ${A}::step 0.02 }] }
    }
    virusassembler stop
    # (the middle one of each: a step of the six that go with a docking is counted above)
    foreach k {dock move step} { set $k [lindex [lsort -real [set $k]] [expr {[llength [set $k]] / 2}]] }
    testkit note [format "budget_%d: opened in %.0f ms, again %.0f, shut %.0f; a docking with its slide %.0f, a move %.1f, a step %.1f ms" $level $first $again $shut $dock $move $step]
    testkit check "budget_open: level $level" {$first < $most && $again < $most && $shut < 500}
    testkit check "budget_play: level $level" {$dock < 100 && $move < 20 && $step < 6}
}
testkit done -min 10
