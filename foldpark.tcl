# foldpark — FoldPark in VMD: ride a protein's chain as a roller coaster.
# Built on VMDKit (vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit FoldPark takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need FoldPark 1.9

namespace eval ::foldpark {
    variable version 0.1.0
    namespace export {[a-z]*}
    namespace ensemble create
}

# FoldPark's version.
proc ::foldpark::version {} { variable version; return $version }

package provide foldpark 0.1.0
