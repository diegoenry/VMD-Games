# kinesinrun::track — a run kept so that it can be shown again (pure Tcl): the arcade part of
# that name, over this game's rules.

package require Tcl 8.6-
package require kinesinrun::rules 0.1
package require vmdgames::arcade 0.1

::vmdgames::arcade::use track ::kinesinrun::track {WORTH {pickup 1 smash 2 mega 1 shielded 1 clear 0.25}}
proc ::kinesinrun::track::Press {st c key} { ::kinesinrun::rules::press $st $c $key }
proc ::kinesinrun::track::Step {st c} { variable STEP; ::kinesinrun::rules::step $st $c $STEP }

package provide kinesinrun::track 0.1.0
