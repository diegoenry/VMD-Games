# T1 · The sound's player on this Mac, silent (level 0): it starts, plays a sound again
# after its end, goes when it is told and when the program that started it is killed.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-sound1-[pid]-[clock clicks]"]
testkit begin player
package require kinesinrun::sound
proc rest {ms} { set ::w 0; after $ms {set ::w 1}; vwait ::w }
proc until {cond {ms 6000}} { set n 0; while {![uplevel #0 [list expr $cond]] && $n < $ms} { rest 20; incr n 20 } }
proc alive {pid} { expr {![catch { exec /bin/ps -p $pid -o stat= } s] && ![string match Z* [string trim $s]]} }
if {$::tcl_platform(os) ne "Darwin"} { testkit skip player "macOS only"; testkit done -min 0; return }
set ::kinesinrun::sound::Level 0
set t [clock milliseconds]
::kinesinrun::sound::start
until {[::kinesinrun::sound::state] in {on failed}}
testkit check "ready in 3 s ([expr {[clock milliseconds] - $t}] ms)" {[::kinesinrun::sound::state] eq "on" && [clock milliseconds] - $t < 3000}
set pid [::kinesinrun::sound::player_pid]
foreach i {1 2 3} {
    set ::kinesinrun::sound::Answer ""
    ::kinesinrun::sound::Say "where jump"
    ::kinesinrun::sound::Say "play jump 0"
    rest 60
    ::kinesinrun::sound::Say "where jump"
    rest 100
    testkit check "played, time $i ([set ::kinesinrun::sound::Answer])" {[string match "at * true" $::kinesinrun::sound::Answer]}
    rest 700
}
::kinesinrun::sound::leg 4
rest 200
testkit same "it plays the music and lives" [list [::kinesinrun::sound::state] [alive $pid]] {on 1}
::kinesinrun::sound::stop
until {![alive $::pid]} 3000
testkit same "gone when stopped" [alive $pid] 0

# the program that started it killed: the pipe ends, and so does the player
set script [file join $::plugintest::out "killed-[pid].sh"]
set ch [open $script w]
puts $ch "/usr/bin/osascript -l JavaScript '[file join $::plugintest::repo shared arcade sound.js]' '[file join $::plugintest::root sounds]' <&0 >/dev/null 2>&1 &\necho \$!\nwait"
close $ch
set outer [open "|/bin/sh $script" r+]
gets $outer inner
rest 1200
set was [alive $inner]
exec /bin/kill -9 [::pid $outer]
fconfigure $outer -blocking 0
catch { close $outer }
until {![alive $::inner]} 4000
testkit same "gone when its program is killed" [list $was [alive $inner]] {1 0}
file delete $script
testkit done -min 7
