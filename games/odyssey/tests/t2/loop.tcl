# T2 · The game in VMD's own loop, in a window of its own, played in real time through
# five sizes: it goes on after each, at 60 pictures a second at 1280 x 720.
# VMD only
#
# The times are the gaps between ticks. They say how fast VMD draws only when VMD sets the
# pace: when it does not wait for the screen, the game waits by itself to make 16 ms, and
# the gaps would look good with nothing drawn. So they are skipped, not passed, when the
# screen is off, when VMD stalled, or when the game did the waiting.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin loop
set out [file join $::plugintest::out "live-[pid]-[clock clicks].txt"]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-live-[pid]-[clock clicks]"]
set ::env(LIVE_OUT) $out
set ::env(LIVE_SELF) [file join $::plugintest::root tests live.tcl]
set ::env(LIVE_SIDE) shelter
set ::env(LIVE_SIZES) {1280 720 20 1500 850 4 1920 1080 4 900 600 4 300 200 3}
proc said {} { if {![file exists $::out]} { return {} }; set ch [open $::out]; set l [split [string trim [read $ch]] \n]; close $ch; return $l }
set log ""
proc hear {ch} { append ::log [read $ch]; if {[eof $ch]} { fileevent $ch readable {} } }
proc screen_on {} {
    if {[catch { exec /usr/bin/osascript -l JavaScript -e {ObjC.import('CoreGraphics'); $.CGDisplayIsAsleep($.CGMainDisplayID()) ? 'off' : 'on'} } is]} { return 0 }
    expr {$is eq "on"}
}
set awake [screen_on]
set child [open "|[list $::env(VMD) -dispdev win -size 1280 720 -startup /dev/null -e $::env(LIVE_SELF)] 2>@1" r+]
fconfigure $child -blocking 0
fileevent $child readable [list hear $child]
for {set i 0} {$i < 300 && [lindex [said] end] ne "done"} {incr i} { ::plugintest::settle 200 }
set lines [said]
::plugintest::settle 500
foreach p [pid $child] { catch { exec /bin/kill $p } }
catch { close $child }
foreach line $lines { testkit note $line }
set stalled [expr {[string match "*still waiting*" $log] || [string match "*rendering is disabled*" $log]}]
testkit same "it came to its end, without an error" [list [lindex $lines end] [lsearch -all -inline $lines error*]] {done {}}
set started ""
regexp {flying after (\d+) ms} [join $lines \n] -> started
if {$stalled} { testkit skip "Enter to flying in under 2 s" "macOS did not show VMD's window: $started ms" } else {
    testkit check "Enter to flying in under 2 s ($started ms)" {$started ne "" && $started < 2000}
}
testkit same "VMD as it was" [lsearch -inline $lines left*] "left  1"
foreach line [lsearch -all -inline $lines size*] {
    set d [lrange $line 2 end]
    testkit check "it goes on at [lindex $line 1] ([dict get $d frames] pictures)" {$stalled || [dict get $d frames] > 60}
}
testkit same "five sizes" [llength [lsearch -all $lines size*]] 5
set awake [expr {$awake && [screen_on]}]
set first [lrange [lsearch -inline $lines "size 1280x720*"] 2 end]
if {$stalled || !$awake || [dict get $first paced] > 0.05 * [dict get $first frames]} {
    testkit skip "the pictures' times" "not VMD's own pace (screen on: $awake, stalled: $stalled): $first"
} else {
    testkit check "at 1280 x 720: mean at most 17.5 ms, 95% within 20 ms ($first)" {[dict get $first mean] <= 17.5 && [dict get $first p95] <= 20}
}
file delete $out
testkit done -min 8
