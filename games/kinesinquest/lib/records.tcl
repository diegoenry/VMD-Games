# kinesinquest::records — the best run of each level (0 the first), and the player's choices:
# the arcade part of that name, with what this game keeps.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use records ::kinesinquest::records {
    TITLE "Kinesin Quest"
    FOLDER KinesinQuest
    FIELDS {score int medal {none bronze silver gold} found int seconds int}
}

package provide kinesinquest::records 0.1.0
