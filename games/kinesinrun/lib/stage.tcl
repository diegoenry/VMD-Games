# kinesinrun::stage — VMD's display taken for the game and given back: the arcade part of
# that name, with this game's colours.

package require Tcl 8.6-
package require vmdgames::arcade 0.1

::vmdgames::arcade::use stage ::kinesinrun::stage {
    NIGHT night
    SURFACE KinesinRunSurface
    GLOW KinesinRunGlow
    PALETTE {
        15 night    {0.020 0.035 0.090}
        17 bead     {0.56 0.62 0.90}
        18 bead2    {0.34 0.40 0.72}
        19 leg1     {0.20 0.85 0.95}
        20 leg2     {0.66 0.42 1.00}
        21 leg3     {1.00 0.62 0.18}
        22 leg4     {0.35 0.95 0.55}
        23 hazard   {1.00 0.16 0.14}
        24 breach   {1.00 0.45 0.06}
        25 gold     {1.00 0.72 0.10}
        26 atp      {0.08 0.90 0.24}
        27 shield   {0.14 0.52 1.00}
        28 magnet   {1.00 0.32 0.85}
        29 spring   {0.78 1.00 0.28}
        30 pale     {0.93 0.96 1.00}
        31 headA    {1.00 0.56 0.16}
        32 headB    {0.18 0.62 0.98}
    }
}

package provide kinesinrun::stage 0.1.0
