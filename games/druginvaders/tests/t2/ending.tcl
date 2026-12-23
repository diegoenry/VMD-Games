# T2 · Without VMD, closing the game ends the program: play.tcl started in wish, closed by its
# button and quit, from the title and in play. (In wish one exit inside another never comes
# back: the program stood still. In a tclsh with Tk it does: this must be wish.)

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin ending
if {[info commands ::mol] ne ""} {
    testkit skip "closing ends the program" "VMD goes on when the game is closed"
    testkit done -min 0
    return
}
set wish [lindex [auto_execok wish[info tclversion]] 0]
if {$wish eq ""} {
    testkit skip "closing ends the program" "there is no wish[info tclversion]"
    testkit done -min 0
    return
}
set out [file join $::plugintest::out "ending-[pid]"]
file mkdir $out
set f [open [file join $out child.tcl] w]
puts $f {
    lassign $argv root how go says
    proc say {word} { set f [open $::says a]; puts $f $word; close $f }
    say [pid]
    lappend auto_path [file dirname [file dirname $root]]
    package require druginvaders
    set ::druginvaders::sound::Command {}
    set ::druginvaders::pad::Command {}
    source [file join $root play.tcl]
    foreach e {KeyPress KeyRelease FocusOut} { bind .druginvaders2 <$e> {} }
    if {$go} { foreach ms {500 1000} { after $ms { ::druginvaders::drive::press go; ::druginvaders::drive::release go } } }
    after 1700 {
        say [::druginvaders::drive::state]
        if {$how eq "quit"} { exit } else { eval [wm protocol .druginvaders2 WM_DELETE_WINDOW] }
    }
}
close $f
set ::env(VMDKIT_HOME) [file join $out home]
set ::env(VMDGAMES_SCORES) [file join $out scores]
proc said {name} { set f [file join $::out $name.txt]; if {![file exists $f]} { return {} }; set c [open $f]; set t [read $c]; close $c; return $t }
proc alive {pid} { expr {![catch { exec kill -0 $pid }]} }
set names {}
foreach how {button quit} { foreach go {0 1} {
    lappend names "$how-$go"
    exec $wish [file join $out child.tcl] $::plugintest::root $how $go [file join $out $how-$go.txt] < /dev/null > [file join $out $how-$go.log] 2>@1 &
} }
# (looked at, not waited for in the event loop: whatever happens, this ends)
for {set i 0} {$i < 100} {incr i} {
    after 100
    set left [lmap n $names { lassign [said $n] pid; if {$pid ne "" && ![alive $pid]} continue; set n }]
    if {![llength $left]} break
}
foreach n $names {
    lassign [said $n] pid state
    set end [expr {$n in $left ? "stands" : "ended"}]
    if {$end eq "stands" && $pid ne ""} { catch { exec kill -9 $pid } }
    testkit same "$n: the program ends" [list $state $end] [list [lindex {title play} [string index $n end]] ended]
}
testkit done -min 4
