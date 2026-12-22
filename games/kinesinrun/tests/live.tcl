# The game as a player has it: VMD with a window, in VMD's own loop, played by the scripted
# player in real time. Run by tests/t2/loop.tcl, which reads the file named in LIVE_OUT.
set here [file dirname [file normalize $::env(LIVE_SELF)]]
lappend auto_path [file dirname [file dirname [file dirname $here]]]
source -encoding utf-8 [file join $here player.tcl]
proc say {line} { set ch [open $::env(LIVE_OUT) a]; puts $ch $line; close $ch }
interp bgerror {} {apply {{msg opts} { say "error $msg [string map {\n { | }} [dict get $opts -errorinfo]]" }}}
set Beats {}
set PacedWas 0
set Size ""
proc heard {what args} {
    if {$what ne "tick"} return
    lappend ::Beats [clock microseconds]
    set st [::kinesinrun::drive::status]
    switch [dict get $st state] {
        running { foreach k [::player::keys $st [dict get $st circuit]] { ::kinesinrun::drive::press $k } }
        title - result { if {$::Size ne ""} { ::kinesinrun::drive::press go } }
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
            say "size $Size frames $n paced [expr {$::kinesinrun::drive::Paced - $PacedWas}] mean [format %.2f [expr {[tcl::mathop::+ {*}$gaps] / $n}]] p95 [format %.2f [lindex $gaps [expr {int(0.95 * $n)}]]] worst [format %.1f [lindex $gaps end]] state [dict get [kinesinrun status] state]"
        } else { say "size $Size frames 0 paced 0 mean 0 p95 0 worst 0 state [dict get [kinesinrun status] state]" }
    }
    if {![llength $sizes]} {
        kinesinrun stop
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
    set PacedWas $::kinesinrun::drive::Paced
    display resize $w $h
    after [expr {int(1000 * $secs)}] [list next [lrange $sizes 3 end]]
}
if {[catch {
    package require kinesinrun
    set ::kinesinrun::sound::Level 0
    set Was [list [display get projection] [display get nearclip] [display get farclip] [display get height] [display get backgroundgradient]]
    ::kinesinrun::drive::on heard
    set Asked [clock milliseconds]
    ::kinesinrun::drive::on {apply {{what args} { if {$what eq "state" && [lindex $args 0] eq "running" && $::Asked ne ""} { say "running after [expr {[clock milliseconds] - $::Asked}] ms"; set ::Asked "" } }}}
    after 500 { set Asked [clock milliseconds]; kinesinrun play 1; kinesinrun press go; next $::env(LIVE_SIZES) }
}]} { say "error $::errorInfo"; say done }
