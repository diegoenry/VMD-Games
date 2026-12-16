# virusassembler — Build a virus shell from its own pieces, against the clock or calmly.
# Built on VMDKit (vendor/vmdkit); docs/commands.md describes the commands.

package require Tcl 8.6-
package require vmdkit
# The releases of VMDKit VirusAssembler takes (docs/decisions/0001): another
# plugin may have loaded another copy first, and need says so.
vmdkit need VirusAssembler 1.9

namespace eval ::virusassembler {
    variable version 0.1.0
    namespace export {[a-z]*}
    namespace ensemble create
}

# VirusAssembler's version.
proc ::virusassembler::version {} { variable version; return $version }

package provide virusassembler 0.1.0
