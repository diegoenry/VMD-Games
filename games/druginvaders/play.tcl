# Drug Invaders, from the repository's folder: vmd -e games/druginvaders/play.tcl, or without
# VMD: wish games/druginvaders/play.tcl. (VMD does not say where a script given with -e is:
# the folder it was started in is looked in, and what auto_path has already.)
if {[catch { package require druginvaders }]} {
    lappend auto_path [pwd] [file dirname [file dirname [file dirname [file normalize [info script]]]]]
    package require druginvaders
}
# (wish's own empty window)
if {[info commands ::vmdinfo] eq "" && [info commands ::wm] ne ""} {
    wm withdraw .
}
focus -force [druginvaders gui]
if {[info commands ::vmdinfo] eq ""} {
    # (closed, the program ends: once, and when Tk is done with hiding the window)
    ::druginvaders::drive::on {apply {{what args} { if {$what eq "state" && [lindex $args 0] eq "closed"} { after 50 exit } }}}
}
