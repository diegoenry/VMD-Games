# Odyssey, from VMD's command line: vmd -e games/odyssey/play.tcl, in the
# repository's folder. (VMD does not say where a script given with -e is: the folder it was
# started in is looked in, and what auto_path has already.)
if {[catch { package require odyssey }]} {
    lappend auto_path [pwd]
    package require odyssey
}
odyssey gui
odyssey play
focus -force .odyssey2
