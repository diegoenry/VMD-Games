# The game as a player has it: VMD with a window, in VMD's own loop, played by the scripted
# player in real time. Run by tests/t2/loop.tcl, which reads the file named in LIVE_OUT.
set here [file dirname [file normalize $::env(LIVE_SELF)]]
lappend auto_path [file dirname [file dirname [file dirname $here]]]
set ::plugintest::root [file dirname $here]
source -encoding utf-8 [file join $here pilot.tcl]
proc say {line} { set ch [open $::env(LIVE_OUT) a]; puts $ch $line; close $ch }
interp bgerror {} {apply {{msg opts} { say "error $msg [string map {\n { | }} [dict get $opts -errorinfo]]" }}}
set Keyed 0
set Beats {}
set PacedWas 0
set Size ""
proc heard {what args} {
    if {$what ne "tick"} return
    lappend ::Beats [clock microseconds]
    set st [::odyssey::drive::status]
    set state [dict get $st state]
    set now [clock milliseconds]
    # (a person's hands: ten keys a second at most)
    if {$now - $::Keyed < 100} return
    set ::Keyed $now
    switch $state {
        flight { foreach k [::pilot::keys $st $::env(LIVE_SIDE)] { ::odyssey::drive::press $k } }
        title - card - scene - result { if {$::Size ne ""} { ::odyssey::drive::press go } }
    }
}
# what was measured at the last size (its first half second left out), then the next
proc next {sizes} {
    global Beats Size PacedWas
    if {$Size ne ""} {
        set gaps {}
        foreach a [lrange $Beats 30 end-1] b [lrange $Beats 31 end] { lappend gaps [expr {($b - $a) / 1000.0}] }
        set gaps [lsort -real $gaps]
        set n [llength $gaps]
        if {$n} {
            say "size $Size frames $n paced [expr {$::odyssey::drive::Paced - $PacedWas}] mean [format %.2f [expr {[tcl::mathop::+ {*}$gaps] / $n}]] p95 [format %.2f [lindex $gaps [expr {int(0.95 * $n)}]]] worst [format %.1f [lindex $gaps end]] state [dict get [odyssey status] state]"
        } else { say "size $Size frames 0 paced 0 mean 0 p95 0 worst 0 state [dict get [odyssey status] state]" }
    }
    if {![llength $sizes]} {
        odyssey stop
        say "left [molinfo list] [expr {[list [display get projection] [display get nearclip] [display get farclip] [display get height] [display get backgroundgradient]] eq $::Was}]"
        say done
        # (VMD's quit ends a script by an error of its own)
        interp bgerror {} {apply {args {}}}
        after 100 quit
        return
    }
    lassign $sizes w h secs
    set Size ${w}x$h
    set Beats {}
    set PacedWas $::odyssey::drive::Paced
    display resize $w $h
    after [expr {int(1000 * $secs)}] [list next [lrange $sizes 3 end]]
}
if {[catch {
    package require odyssey
    set ::odyssey::sound::Level 0
    set Was [list [display get projection] [display get nearclip] [display get farclip] [display get height] [display get backgroundgradient]]
    ::odyssey::drive::on heard
    set Asked [clock milliseconds]
    ::odyssey::drive::on {apply {{what args} { if {$what eq "state" && [lindex $args 0] eq "flight" && $::Asked ne ""} { say "flying after [expr {[clock milliseconds] - $::Asked}] ms"; set ::Asked "" } }}}
    after 500 { set Asked [clock milliseconds]; odyssey play 1; odyssey press go; next $::env(LIVE_SIZES) }
}]} { say "error $::errorInfo"; say done }
