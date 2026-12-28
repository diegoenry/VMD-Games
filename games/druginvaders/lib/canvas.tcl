# druginvaders::canvas — the field and its pictures: the arcade part of that name. Needs Tk.
# (The pictures are cut from a strip for each size and row, made by tools/make_art.py: Tk
# reads one tall see-through sheet five times slower.)

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use canvas ::druginvaders::canvas [list \
    ART [file join [file dirname [file dirname [file normalize [info script]]]] art] \
    LAYERS {star boss foe beam shot ship bullet fx hud card top}]

package provide druginvaders::canvas 0.1.0
