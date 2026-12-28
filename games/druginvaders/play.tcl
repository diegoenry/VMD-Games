# Drug Invaders, from the repository's folder: vmd -e games/druginvaders/play.tcl, or without
# VMD: wish games/druginvaders/play.tcl. (VMD does not say where a script given with -e is:
# the folder it was started in is looked in, and what auto_path has already.)
if {[catch { package require druginvaders }]} {
    lappend auto_path [pwd] [file dirname [file dirname [file dirname [file normalize [info script]]]]]
    package require druginvaders
}
::vmdgames::arcade::launch druginvaders
