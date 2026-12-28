# Kinesin Quest, from the repository's folder: vmd -e games/kinesinquest/play.tcl, or without
# VMD: wish games/kinesinquest/play.tcl. (VMD does not say where a script given with -e is:
# the folder it was started in is looked in, and what auto_path has already.)
if {[catch { package require kinesinquest }]} {
    lappend auto_path [pwd] [file dirname [file dirname [file dirname [file normalize [info script]]]]]
    package require kinesinquest
}
::vmdgames::arcade::launch kinesinquest
