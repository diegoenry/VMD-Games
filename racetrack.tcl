# racetrack — Unfold a protein chain into a race stage and drive it against the clock.
# Built on VMDKit (vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit RaceTrack takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need RaceTrack 1.9

namespace eval ::racetrack {
    variable version 0.1.0
    namespace export {[a-z]*}
    namespace ensemble create
}

# RaceTrack's version.
proc ::racetrack::version {} { variable version; return $version }

package provide racetrack 0.1.0
