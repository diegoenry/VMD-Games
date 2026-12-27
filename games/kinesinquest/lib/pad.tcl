# kinesinquest::pad — a game controller: the arcade part of that name. It is looked for from
# when the game opens.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use pad ::kinesinquest::pad {TITLE "Kinesin Quest"}

package provide kinesinquest::pad 0.1.0
