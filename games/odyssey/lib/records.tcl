# odyssey::records — the best rescue at each difficulty (0 Cadet, 1 Pilot, 2 Ace), and the
# player's choices: the arcade part of that name, with what this game keeps.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use records ::odyssey::records {
    TITLE Odyssey
    FOLDER Odyssey
    FIELDS {score int medal {none bronze silver gold} route {shelter rapids} retries int}
}

package provide odyssey::records 0.1.0
