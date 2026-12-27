# kinesinquest::level — the maps (pure Tcl). A level is sections side by side, each so many
# tiles wide and 15 high; of a section only the rows that hold something are written, from
# its left edge. A tile is 48 units; row 0 is the top.
#
#   =  microtubule, the floor      #  a ring, solid        -  actin: stood on, jumped through
#   B  crust: a carrier breaks it  ?  a vesicle, 3 ATP     o  ATP          *  a hidden cargo
#   T  tau: hurts, t hanging down  N  long legs             O  a loop, its middle
#   d  dynein                      L  a lysosome that throws acid
#   s  a spring                    C  a cargo station      K  a checkpoint
#   ~  a Golgi membrane: throws up  v  a SNARE, three high   x  taxol
#   Z  the proteasome, its foot    W  where it is: solid while it lives
#   X  from here on the track falls apart behind, as far as Y
#   P  the start                   G  the synapse, the end
#   M  a vesicle to ride, R a great dynein: from < to > of its row, whose top is the row's

package require Tcl 8.6-

namespace eval ::kinesinquest::level {
    namespace export use at wide things names
    variable TILE 48
    variable ROWS 15
    variable NAMES {"First delivery" "Golgi heights" "The proteasome" "Catastrophe"}
    variable MAPS
    set MAPS(0) {
        26 {
            8  ................?.?
            10 .........ooo
            11 ..P....................d
            12 ==========================
        }
        26 {
            9  .......ooo
            11 ...............C.......T
            12 =======...================
        }
        30 {
            6  .........oooo
            7  .........----
            9  ................#########
            10 .................t..t..t
            11 ...N..............o..o
            12 ==============================
        }
        28 {
            3  ..........#######
            4  ..........#..*..#
            5  ..........###B###
            8  ...................o.o.o
            9  ...........-----...B
            10 ...................B
            11 ........d..........B....d
            12 ============================
        }
        28 {
            8  ......ooo........ooo
            11 .............K
            12 ======...========...========
            13 .......L..........L
        }
        30 {
            7  ..................o
            8  .................o.o
            9  ................o...o
            11 ..oooo.oooo.......O......ooo
            12 ==============================
        }
        28 {
            7  ................oo
            8  ..............####
            9  ............######
            10 ..........########
            11 ....C..........*#......T..d
            12 ============================
        }
        28 {
            7  .........o......o
            8  ........o.o....o.o
            10 .....<..M...>.<...M...>
            12 =====..................=====
        }
        32 {
            2  o
            4  *...........oooooo
            5  -
            6  ..<.....R..>-------
            8  .......................??
            11 ..K......d....T.s.....d....C
            12 ================================
        }
        30 {
            8  ............BB?BB.......ooo
            9  ......ooo
            11 .....................d....d
            12 =====.....=============..=====
            13 .......L
        }
        26 {
            8  ...........####
            9  ........--.####
            10 ....--.....####
            11 ...T..d....####....T...d
            12 ==========================
        }
        34 {
            7  .............o..........o
            8  ............o.o........o.o
            9  ...........o...o......o...o
            11 .oooooo......O..........O....ooo
            12 ==================================
        }
        20 {
            10 ...ooo
            11 ..............G
            12 ====================
        }
    }
    set MAPS(1) {
        24 {
            9  ............ooo
            11 ..P.....C.....d....d
            12 ========================
        }
        26 {
            4  .............oooooo
            7  .............######
            8  .............######
            9  .......ooo...######
            10 .............######
            11 .......~~~...######
            12 ==========================
        }
        28 {
            2  ..............*
            6  .......o..............o
            9  ......~~~....~~~....~~~
            12 ====......................==
            13 ..........L........L
        }
        26 {
            7  .....###################
            10 ...........o.....o
            11 ..K.....v.....v.....v
            12 ==========================
        }
        30 {
            3  ........................*
            4  .......................---
            5  ................o.o
            6  ................-----
            8  .........-----
            9  ....N
            10 ...-----
            11 .......................T..d
            12 ==============================
        }
        28 {
            7  .......o.....ooo....o
            9  ...<..M..>..~~~..<..M..>
            12 ===......................===
        }
        28 {
            6  ........#######
            7  ........#..*..#
            8  ........###B###
            11 ...d..............T....d
            12 ============================
        }
        26 {
            5  ............oooo
            8  .............###
            9  .............###
            10 .............###
            11 ..v....~~~...###...v
            12 ==========================
        }
        20 {
            10 ......ooo
            11 ..C...........G
            12 ====================
        }
    }
    set MAPS(2) {
        26 {
            8  ................???
            9  ..........ooo
            11 ..P...C......d......d
            12 ==========================
        }
        26 {
            9  .....ooo
            10 ................o
            11 ..............v...v..d
            12 =====...==================
        }
        30 {
            7  ..................*
            8  .................o.o
            9  ................o...o
            11 ..oooo.oooo.......O......T
            12 ==============================
        }
        28 {
            2  ...........*
            5  .................---
            8  ..............---
            11 ....d.....~~~......T.....d
            12 ============================
        }
        30 {
            0  ..........................####
            1  ..........................####
            2  ..........................####
            3  ..........................####
            4  ..........................####
            5  ..........................####
            6  ..........................####
            7  ..........................WWWW
            8  .........o..o.............WWWW
            9  ........------............WWWW
            10 ..........................WWWW
            11 .K..C..o..o..o..o.........ZWWW
            12 ==============================
        }
        28 {
            6  ......#######
            7  ......#..*..#
            8  ......###B###
            11 .K.C..................G
            12 ============================
        }
    }
    set MAPS(3) {
        24 {
            9  .............ooo
            11 ..P...C...........d
            12 ========================
        }
        30 {
            5  ................*
            6  ...............---
            9  ..........---
            10 ......ooo...........ooo
            11 .X..........T
            12 ====================...=======
        }
        30 {
            8  ............o
            9  ............x
            10 ....o......---.......o
            11 ........d...........##....d
            12 ==============================
        }
        34 {
            7  ................o
            8  ...............o.o
            9  ..............o...o
            11 .oooooo.........O............Y
            12 ==================================
        }
        28 {
            8  .........#####
            9  .........######
            10 .........######
            11 .K..C........*#....v....d
            12 ============================
        }
        30 {
            9  .......ooo
            11 ..X...........T...........~~~
            12 =======...====================
        }
        30 {
            2  ...*
            5  ..---
            9  .......x...#########
            10 ............t..t..t
            11 .......................d
            12 ==============================
        }
        28 {
            9  ......<..M..>.......ooo
            11 .......................Y
            12 =====..........=============
        }
        22 {
            10 ....ooo
            11 .C..............G
            12 ======================
        }
    }
    variable Tile              ;# "column,row" -> its letter, of what does not move
    variable Things {}         ;# {letter column row ?from to?} each
    variable Wide 0
    array set Tile {}
}

proc ::kinesinquest::level::names {} { variable NAMES; return $NAMES }
proc ::kinesinquest::level::wide {} { variable Wide; return $Wide }
proc ::kinesinquest::level::things {} { variable Things; return $Things }

# The letter at a place; . for nothing. Beyond both ends there is a wall.
proc ::kinesinquest::level::at {c r} {
    variable Tile
    variable Wide
    if {[info exists Tile($c,$r)]} { return $Tile($c,$r) }
    if {$c < 0 || $c >= $Wide} { return "#" }
    return .
}

# Level n is the one asked about from now on.
proc ::kinesinquest::level::use {n} { variable MAPS; read_map $MAPS($n) }

proc ::kinesinquest::level::read_map {map} {
    variable Tile
    variable Things {}
    variable Wide 0
    variable ROWS
    array unset Tile
    foreach {w rows} $map {
        foreach {r text} $rows {
            if {[string length $text] > $w || $r < 0 || $r >= $ROWS} { error "level: row $r of the section at column $Wide does not fit" }
            for {set i 0} {$i < [string length $text]} {incr i} {
                set k [string index $text $i]
                set c [expr {$Wide + $i}]
                switch -glob -- $k {
                    . - < - > {}
                    M - R { lappend Things [list $k $c $r [expr {$Wide + [string last < $text $i]}] [expr {$Wide + [string first > $text $i]}]] }
                    [dLPGKOvZXY] { lappend Things [list $k $c $r] }
                    N { set Tile($c,$r) $k; lappend Things [list $k $c $r] }
                    [-=#B?o*TtsCWx~] { set Tile($c,$r) $k }
                    default { error "level: there is no \"$k\"" }
                }
            }
        }
        incr Wide $w
    }
}

package provide kinesinquest::level 0.1.0
