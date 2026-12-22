# druginvaders::records — the best run at each level (0 Cadet, 1 Pilot, 2 Ace), and the
# player's choices: the arcade part of that name, with what this game keeps.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use records ::druginvaders::records {
    TITLE "Drug Invaders"
    FOLDER DrugInvaders
    FIELDS {score int medal {none bronze silver gold} share int stage int}
}

package provide druginvaders::records 0.1.0
