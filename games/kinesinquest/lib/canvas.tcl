# kinesinquest::canvas — the field and its pictures: the arcade part of that name. Needs Tk.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use canvas ::kinesinquest::canvas [list \
    ART [file join [file dirname [file dirname [file normalize [info script]]]] art] \
    LAYERS {far sign goal track thing foe shot hero fx hud card}]

package provide kinesinquest::canvas 0.1.0
