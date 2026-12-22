# kinesinrun::records — the best run of each circuit, and the player's choices: the arcade
# part of that name, with what this game keeps.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use records ::kinesinrun::records {
    TITLE "Kinesin Run"
    FOLDER KinesinRun
    FIELDS {score int count int medal {none bronze silver gold} life int}
}

package provide kinesinrun::records 0.1.0
