# T2 · what is really on the screen, in a picture of VMD's window: the HUD's panels in
# front of everything and in their corners, also after VMD was disturbed (a molecule
# made or loaded in the middle of a game), and while HK97 grows.
#
# VMD only: elsewhere there is nothing to look at.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin seen
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-seen-[pid]-[clock clicks]"]
package require virusassembler
set A ::virusassembler::play
set ${A}::Timer 0
proc settle {ms} { after $ms {set ::settled 1}; vwait ::settled }
proc steps {n {dt 0.05}} { for {set i 0} {$i < $n} {incr i} { ::virusassembler::play::step $dt } }
proc put {} { lassign [::virusassembler::players::choose $::virusassembler::play::G best] s k; virusassembler site $s; virusassembler turn [expr {$k - [dict get [virusassembler status] spin]}]; virusassembler dock }
# the screen as a picture
proc picture {name} {
    steps 3
    display update
    settle 200
    set file [file join $::plugintest::out seen-$name.tga]
    render snapshot $file
    set ch [open $file rb]
    try { set data [read $ch] } finally { close $ch }
    binary scan $data @12s1s1c1c1 w h bits desc
    dict create w [expr {$w & 0xffff}] h [expr {$h & 0xffff}] bytes [expr {$bits / 8}] top [expr {($desc & 0x20) != 0}] \
        data [string range $data [expr {18 + [scan [string index $data 0] %c]}] end]
}
proc pixel {pic x y} {
    lassign $::virusassembler::hud::L hw hh
    set w [dict get $pic w]; set h [dict get $pic h]
    set i [expr {int(($x / $hw + 1) / 2 * $w)}]; set j [expr {int(($y / $hh + 1) / 2 * $h)}]
    if {[dict get $pic top]} { set j [expr {$h - 1 - $j}] }
    binary scan [dict get $pic data] @[expr {($j * $w + $i) * [dict get $pic bytes]}]cu3 bgr
    return [lreverse $bgr]
}
# just inside the corners of each panel it is black, whatever is behind
proc panels {name} {
    set pic [picture $name]
    set k [lindex $::virusassembler::hud::L 2]
    set in [expr {0.02 * $k}]
    set out {}
    foreach box [::virusassembler::hud::Places] {
        if {$box eq ""} continue
        lassign $box x0 y0 x1 y1
        foreach {x y} [list [expr {$x0 + $in}] [expr {$y0 + $in}] [expr {$x1 - $in}] [expr {$y0 + $in}] [expr {$x1 - $in}] [expr {$y1 - $in}] [expr {$x0 + $in}] [expr {$y1 - $in}]] {
            lappend out [tcl::mathfunc::max {*}[pixel $pic $x $y]]
        }
    }
    lsort -unique $out
}
settle 300
virusassembler play 3 -mode clock
put; steps 10; put; steps 10
testkit same "hud_seen: in front of the shell and the piece" [panels play] 0
set late [mol new atoms 3]; animate dup $late
set a [atomselect $late all]; $a set {x y z} {{0 0 0} {50 0 0} {0 50 0}}; $a delete
settle 200
testkit same "hud_seen: after a molecule was loaded in the middle of it" [panels loaded] 0
steps 10
lassign [::virusassembler::scene::seen] R
set n [::virusassembler::vec::moved $R [lindex [dict get $::virusassembler::play::G level normal] [dict get [virusassembler status] site]]]
testkit near "eye_seen: and the eye is back on the site" [lindex $n 2] 0.5 0.01
display resetview
settle 100
testkit same "hud_seen: after the user reset the view" [panels reset] 0
virusassembler stop
mol delete $late
virusassembler play 4 -mode calm
put; steps 8
set t0 [clock milliseconds]
while {![::virusassembler::mature::is_ready] && [clock milliseconds] - $t0 < 40000} { settle 20 }
testkit same "hud_seen: after HK97's second state was worked out" [panels ready] 0
virusassembler stop
testkit done -min 5
