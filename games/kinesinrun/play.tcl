# Kinesin Run, from VMD's command line: vmd -e games/kinesinrun/play.tcl, in the
# repository's folder. (VMD does not say where a script given with -e is: the folder it was
# started in is looked in, and what auto_path has already.)
if {[catch { package require kinesinrun }]} {
    lappend auto_path [pwd]
    package require kinesinrun
}
kinesinrun gui
kinesinrun play
focus -force .kinesinrun
