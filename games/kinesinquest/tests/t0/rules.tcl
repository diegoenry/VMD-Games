# T0 · The rules: running, jumping and its kindnesses, big and small, what hurts, what is taken.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
testkit begin rules
package require kinesinquest::rules
namespace eval R { namespace import ::kinesinquest::rules::* }
set MAPS ::kinesinquest::level::MAPS
# a level of one section; the player safe from the start no longer
proc made {w rows} { set ::kinesinquest::level::MAPS(9) [list $w $rows]; set st [R::fresh 9]; dict set st safe 0.0; return $st }
proc key {args} { dict merge {mx 0 jump 0 hop 0 shoot 0 put 0 duck 0 boost 0} $args }
# n steps with the same keys (a key just pressed: in the first only); all that happened is in ::ev
set ev {}
proc go {var n args} {
    upvar 1 $var st
    for {set i 0} {$i < $n} {incr i} {
        lappend ::ev {*}[R::step st [key {*}$args]]
        foreach k {hop shoot put} { dict set args $k 0 }
    }
}
proc said {word} { lsearch -all -inline -index 0 $::ev $word }
proc of {st args} { lmap k $args { set v [dict get $st $k]; if {[string is double -strict $v]} { set v [expr {round($v)}] }; set v } }
set FLAT {11 "..P" 12 "========================================"}

# --- running
set st [made 40 $FLAT]
testkit same "it stands where the map says" [of $st x y ground big] {120 576 1 0}
go st 60 mx 1
testkit near "a second of running is at full speed" [dict get $st vx] 330 0.01
set x [dict get $st x]; go st 20
testkit check "let go, it stops within a tile" {[dict get $st vx] == 0 && [dict get $st x] - $x < 48}
go st 200 mx -1
testkit near "a wall at the start" [dict get $st x] 16 0.01

# --- jumping
proc height {hold} { set st [made 40 $::FLAT]; set top 1e9; for {set i 0} {$i < 90} {incr i} { R::step st [key jump [expr {$i < $hold}] hop [expr {$i == 0}]]; set top [expr {min($top, [dict get $st y])}] }; expr {(576 - $top) / 48} }
testkit check "held, a jump rises over 4 tiles, tapped less than half of it ([format "%.1f, %.1f" [height 60] [height 2]])" {[height 60] > 4.1 && [height 60] < 4.8 && [height 2] < 0.5 * [height 60]}
set EDGE {11 "..P" 12 "======......"}
proc late {n} { set st [made 40 $::EDGE]; dict set st x 280.0; while {[dict get $st ground]} { R::step st [key mx 1] }; go st $n mx 1; set ::ev {}; go st 1 mx 1 jump 1 hop 1; llength [said jump] }
testkit same "a jump just after the ledge counts, a late one does not" [list [late 3] [late 8]] {1 0}
proc soon {n} { set st [made 40 $::FLAT]; foreach {k v} {y 400.0 ground 0} { dict set st $k $v }; set k $st; set i 0; while {![dict get $k ground]} { R::step k [key]; incr i }
    go st [expr {$i - $n}]; set ::ev {}; go st 1 jump 1 hop 1; go st 14 jump 1; llength [said jump] }
testkit same "one pressed just before landing is kept, an early one is not" [list [soon 5] [soon 12]] {1 0}
set st [made 40 $FLAT]; go st 1 jump 1 hop 1; go st 20 jump 1; set ev {}; go st 1 jump 1 hop 1
testkit same "no second jump in the air" [said jump] {}
set st [made 10 {9 "....#" 11 "..P" 12 "=========="}]; dict set st x 184.0; go st 1 jump 1 hop 1; go st 25 jump 1
testkit check "a head that grazes a corner slips past it" {[dict get $st y] < 480 && [dict get $st x] <= 176}
set st [made 10 {9 "....#" 11 "..P" 12 "=========="}]; dict set st x 200.0; set ev {}; go st 1 jump 1 hop 1; go st 25 jump 1
testkit same "a head well under it is stopped" [llength [said bump]] 1
set st [made 10 {8 "..-" 11 "..P" 12 "=========="}]; go st 1 jump 1 hop 1; go st 90 jump 1
testkit same "actin is jumped through, and stood on" [of $st y ground] {384 1}
set st [made 12 {6 "" 11 "..Ps" 12 "============"}]; set ev {}; go st 30 mx 0.5; go st 30
testkit same "a spring throws it" [llength [said spring]] 1
go st 1 jump 1 hop 1; go st 5 jump 1; set n [llength [said jump]]; go st 1 jump 1 hop 1
testkit same "and allows one more jump in the air" [list $n [llength [said jump]]] {1 1}

# --- the gaps: small and big, from the edge at full speed, over so many tiles
proc over {tiles big} {
    set st [made 40 [list 11 "..P" 12 "==========[string repeat . $tiles]===================="]]
    dict set st big $big
    while {[dict get $st x] < 478} { R::step st [key mx 1] }
    go st 1 mx 1 jump 1 hop 1; go st 70 mx 1 jump 1
    expr {[dict get $st mode] eq "play" && [dict get $st y] == 576}
}
testkit same "gaps of 3, 5 and 6 tiles, small and big; 8 is too wide" [lmap {n b} {3 0 5 0 6 0 3 1 5 1 6 1 8 0} { over $n $b }] {1 1 1 1 1 1 0}

# --- the cargo
set st [made 30 {11 "..P..C" 12 "=============================="}]
set ev {}; go st 60 mx 1
testkit same "a station's cargo makes it big" [list [dict get $st big] [llength [said grab]]] {1 1}
go st 20; go st 1 put 1
testkit same "put down it stays there, and it is small" [list [dict get $st big] [expr {[dict get $st cargo] ne ""}]] {0 1}
go st 60
testkit same "not taken up by standing there" [dict get $st big] 0
go st 30 mx 1; go st 45 mx -1
testkit same "but by coming back" [dict get $st big] 1
set st [made 30 {10 "....####" 11 "..P" 12 "=============================="}]; go st 90 mx 1
testkit check "small, it goes through a gap of one tile" {[dict get $st x] > 400}
set st [made 30 {10 "....####" 11 "..P" 12 "=============================="}]; dict set st big 1; go st 90 mx 1
testkit near "big, it does not" [dict get $st x] 176 0.01
set st [made 30 {10 "....####" 11 "..P..C" 12 "=============================="}]; go st 60 mx 0.5
testkit check "where there is no room it does not grow" {[dict get $st big] == 0 && [dict get $st x] > 270}
set st [made 30 {8 "..B" 11 "..P" 12 "=============================="}]; set ev {}; go st 1 jump 1 hop 1; go st 60 jump 1
testkit same "small, crust holds" [list [llength [said crust]] [llength [said bump]]] {0 1}
dict set st big 1; go st 1 jump 1 hop 1; go st 60 jump 1
testkit same "big, it breaks" [llength [said crust]] 1
set st [made 30 {8 "..?" 11 "..P" 12 "=============================="}]; foreach - {1 2} { go st 1 jump 1 hop 1; go st 60 jump 1 }
testkit same "a vesicle gives its ATP once" [dict get $st atp] 3

# --- shots
set SHOOT {11 "..P...T..B..d" 12 "==============================" 9 "............-"}
set st [made 30 $SHOOT]; set ev {}; go st 1 shoot 1
testkit same "small, it cannot shoot" $ev {}
dict set st big 1; go st 1 shoot 1
testkit same "without ATP neither" $ev dry
dict set st atp 5; set ev {}; foreach - {1 2 3} { go st 60 shoot 1 }
testkit same "tau, crust and dynein give way to a shot" [list [llength [said tau]] [llength [said crust]] [llength [said down]] [dict get $st atp]] {1 1 1 2}

# --- hurt
set st [made 30 {11 "..P..T" 12 "=============================="}]; set ev {}; go st 40 mx 1
testkit same "small, tau costs a life" [list [dict get $st mode] [dict get $st lives] [llength [said die]]] {dead 3 1}
go st 90
testkit same "and back at the checkpoint" [of $st mode x big] {play 120 0}
set st [made 30 {11 "..P..T" 12 "=============================="}]; dict set st big 1; set ev {}; while {[dict get $st big]} { go st 1 mx 1 }
testkit same "big, the cargo flies off and it lives" [list [dict get $st lives] [llength [said loose]] [expr {[dict get $st safe] > 1}]] {4 1 1}
set c $st; go c 380 mx -1; set c2 $c
testkit check "which can be had back" {[dict get $c big] || [llength [said grab]]}
set ev {}; dict set st x 1000.0; go st 400
testkit same "or is gone after a while" [list [dict get $st cargo] [llength [said gone]]] {{} 1}
set st [made 30 {11 "..P....d" 12 "=============================="}]; go st 1 jump 1 hop 1; go st 20 jump 1; set ev {}
while {[dict get $st y] < 575 && ![llength [said stomp]]} { dict set st x [dict get $st foes 2 x]; go st 1 jump 1 }
testkit same "from above, dynein is stomped" [list [llength [said stomp]] [dict get $st foes] [dict get $st lives]] {1 {} 4}
set st [made 30 {11 "..P....d" 12 "=============================="}]; set ev {}; go st 200
testkit same "from the side it hurts" [llength [said die]] 1
set st [made 30 {11 "..P....T..d..T" 12 "=============================="}]; set far {}; for {set i 0} {$i < 600} {incr i} { go st 1; lappend far [expr {[dict get $st foes 2 x] / 48}] }
testkit check "it turns at tau, both ways" {[tcl::mathfunc::min {*}$far] > 8 && [tcl::mathfunc::max {*}$far] < 13 && [dict get $st lives] == 4}
set st [made 30 {11 "..P....d" 12 "=====.=====....."}]; go st 600
testkit check "and at a ledge" {[dict get $st foes 2 x] > 288 && [dict get $st lives] == 4}
set st [made 30 {11 "..P" 12 "=====......" 13 "..L"}]; dict set st x 120.0; dict set st at {60.0 576.0}
set seen {}; for {set i 0} {$i < 200} {incr i} { set d [R::drop_at $st [lindex [dict get $st acid] 0]]; if {$d ne ""} { lappend seen [lindex $d 1] }; go st 1 }
testkit check "acid is thrown up over 5 tiles and falls back" {[tcl::mathfunc::min {*}$seen] < 13 * 48 - 5 * 48 && [lindex $seen end] < 760}
set st [made 30 {11 "..P" 12 "===......"}]; set ev {}; go st 200 mx 1
testkit check "a gap costs a life" {[llength [said die]] >= 1}
for {set i 0} {$i < 1500 && [dict get $st mode] ne "over"} {incr i} { go st 1 mx 1 }
testkit same "the fourth life ends it" [list [dict get $st mode] [dict get $st lives]] {over 0}

# --- long legs
set LEGS {11 "..P..N" 12 "=============================="}
set st [made 30 $LEGS]; set ev {}; go st 40 mx 1
testkit same "the item makes the legs long, and it tall" [list [dict get $st legs] [::kinesinquest::rules::High $st] [llength [said legs]]] {1 84 1}
proc rise {legs} { set st [made 40 $::FLAT]; dict set st legs $legs; set top 1e9; for {set i 0} {$i < 90} {incr i} { R::step st [key jump 1 hop [expr {$i == 0}]]; set top [expr {min($top, [dict get $st y])}] }; expr {(576 - $top) / 48} }
testkit check "with them it jumps a tile higher ([format "%.1f, %.1f" [rise 0] [rise 1]])" {[rise 1] - [rise 0] > 1 && [rise 0] < 4.8 && [rise 1] > 5.2}
set st [made 30 {11 "..P..T" 12 "=============================="}]; dict set st big 1; dict set st legs 1; set got {}
foreach - {1 2 3} { dict set st x 264.0; dict set st safe 0.0; go st 1; lappend got [list [dict get $st legs] [dict get $st big] [dict get $st mode]] }
testkit same "a hit takes the legs, the next the cargo, the third a life" $got {{0 1 play} {0 0 play} {0 0 dead}}
set st [made 30 {8 "....####" 11 "..P.C..N" 12 "=============================="}]; go st 80 mx 1
testkit same "with a cargo and long legs it is higher still" [::kinesinquest::rules::High $st] 108
set st [made 30 {9 ".....###" 11 "..P...N" 12 "=============================="}]; dict set st big 1; go st 60 mx 0.5
testkit check "where there is no room for them they stay there" {[dict get $st legs] == 0 && [dict get $st x] > 270}
set st [made 30 $LEGS]; go st 40 mx 1; dict set st y 790.0; dict set st ground 0; go st 100
testkit same "a life lost, the item is there again" [list [dict get $st legs] [dict exists $st taken 5,11]] {0 0}

# --- ducking and crawling
set st [made 40 $FLAT]; set got {}
foreach {legs big} {0 0 1 0 0 1 1 1} { dict set st legs $legs; dict set st big $big; go st 2 duck 1; lappend got [::kinesinquest::rules::High $st]; go st 2 }
testkit same "ducked it is lower" $got {24 40 56 56}
go st 60 mx 1 duck 1
testkit near "ducked and moving, it crawls" [dict get $st vx] 150 0.01
set st [made 40 $FLAT]; go st 60 mx 1; set x [dict get $st x]; go st 60 duck 1
testkit check "ducked at a run, it slides" {[dict get $st x] - $x > 80 && [dict get $st vx] == 0}
set LOW {10 "....########" 11 "..P" 12 "=============================="}
proc through {legs big} { set st [made 30 $::LOW]; dict set st legs $legs; dict set st big $big; dict set st x 150.0; go st 30 duck 1; go st 60 mx 1 duck 1; go st 60 mx 1; list [expr {[dict get $st x] > 240}] [dict get $st down] }
testkit same "long legs crawl through a gap of one tile, and stay down in it; a carrier does not fit" [list [through 1 0] [through 1 1]] {{1 1} {0 0}}
proc under {duck} { set st [made 30 {9 "....########" 10 "......t" 11 "..P" 12 "=============================="}]; dict set st big 1; go st 5 duck $duck; go st 150 mx 1 duck $duck; dict get $st big }
testkit same "hanging tau: a carrier goes under it ducked, not standing" [list [under 1] [under 0]] {1 0}

# --- the boost
set st [made 80 [list 11 "..P" 12 [string repeat = 80]]]; dict set st atp 3; set ev {}; go st 60 mx 1 boost 1
testkit near "burning ATP it is nearly twice as fast" [dict get $st vx] 600 0.01
testkit same "an ATP lasts half a second" [list [dict get $st atp] [llength [said boost]]] {1 1}
go st 90 mx 1 boost 1
testkit check "without any left it runs as ever" {[dict get $st atp] == 0 && [dict get $st vx] < 340 && [llength [said dry]] == 1}
go st 30; set st [made 40 $FLAT]; dict set st atp 3; go st 60 boost 1
testkit same "standing, nothing burns" [dict get $st atp] 3
for {set i 0} {$i < 10} {incr i} { go st 1 mx 0.2 boost 1; go st 1 mx 0.2 }
testkit same "tapping it is not free, nor dearer" [dict get $st atp] 2

# --- loops
set ROUND [list 11 "..P[string repeat . 17]O" 12 [string repeat = 60]]
set st [made 60 $ROUND]; set ev {}; go st 240 mx 1
testkit same "at a run it goes past a loop" [list [said loop] [dict get $st ground]] {{} 1}
foreach {legs big} {0 0 1 1} {
    set st [made 60 $ROUND]; dict set st legs $legs; dict set st big $big; dict set st atp 9; set ev {}; set low 1e9; set i 0
    while {![llength [said looped]] && [incr i] < 400} { go st 1 mx 1 boost 1; set low [expr {min($low, [dict get $st y])}] }
    testkit check "at a boost it runs round it and on (legs $legs, cargo $big)" {[llength [said loop]] == 1 && abs($low - 336) < 2 && [dict get $st y] == 576 && [dict get $st vx] > 450 && $i < 200}
    go st 20 mx 1; testkit same "once" [llength [said loop]] 1
}

# --- rides
set st [made 30 {11 "..P" 12 "=====.<..M...>.====="}]; dict set st x 456.0; dict set st y 560.0; dict set st ground 0; go st 12
set dx [expr {[dict get $st x] - [dict get $st movers 2 x]}]; go st 400
testkit check "standing on a vesicle it is carried" {[dict get $st lives] == 4 && abs([dict get $st x] - [dict get $st movers 2 x] - $dx) < 1}

# --- a Golgi membrane
set SAC {8 "" 11 "..P~~~" 12 "=============================="}
proc thrown {args} { set st [made 30 $::SAC]; dict set st x 216.0; dict set st y 500.0; dict set st ground 0; set top 1e9; set ::ev {}; set i 0
    while {[incr i] < 200 && [llength [lsearch -all -index 0 $::ev boing]] < 2} { lappend ::ev {*}[R::step st [key {*}$args]]; if {[llength $::ev]} { set top [expr {min($top, [dict get $st y])}] } }; expr {(528 - $top) / 48} }
testkit check "a membrane throws up, over 7 tiles with the jump key held ([format "%.1f, %.1f" [thrown] [thrown jump 1]])" {[thrown] > 2 && [thrown] < 3 && [thrown jump 1] > 7 && [thrown jump 1] < 8}
set st [made 30 $SAC]; dict set st x 216.0; dict set st y 528.0; dict set st down 1; go st 30 duck 1
testkit same "ducked one stays on it" [of $st y ground] {528 1}

# --- a SNARE
set st [made 30 {11 "..P..v" 12 "=============================="}]
set all {}; for {set i 0} {$i < 288} {incr i} { go st 1; lappend all [R::shut_at $st [lindex [dict get $st snares] 0]] }
testkit same "it is open, trembles, is shut" [list [expr {0.0 in $all}] [expr {1.0 in $all}] [expr {[llength [lsearch -all -inline -glob $all 0.?*]] > 60}]] {1 1 1}
proc in_snare {shut} { set st [made 30 {11 "..P..v" 12 "=============================="}]; dict set st x 264.0; while {([R::shut_at $st [lindex [dict get $st snares] 0]] >= 1) != $shut} { dict set st safe 1.0; go st 1 }; dict set st safe 0.0; go st 1; dict get $st mode }
testkit same "shut it hurts, open it does not" [list [in_snare 1] [in_snare 0]] {dead play}
set st [made 30 {11 "..P..v" 12 "=============================="}]; set ev {}; go st 288
testkit same "two snaps in two rounds" [llength [said snap]] 2

# --- the track that falls apart
set FALLS [list 9 "..................x" 11 "..P....X.......T.................Y" 12 [string repeat = 60]]
set st [made 60 $FALLS]; set ev {}; go st 200
testkit same "nothing falls before one is there" [list [said crumble] [dict get $st gone]] {{} {}}
dict set st x 360.0; go st 1; go st 1600
testkit check "waiting there costs a life" {[llength [said crumble]] >= 1 && [llength [said die]] >= 1}
set st [made 60 $FALLS]; set ev {}; set i 0
while {[dict get $st x] < 34 * 48 && [incr i] < 900} { dict set st safe 1.0; go st 1 mx 1 }
testkit same "running one is faster" [llength [said die]] 0
go st 200
testkit same "it falls so far, and no further; tau goes with it" [list [dict get $st gone] [dict get $st chase] [dict exists $st taken 15,11] [dict get $st ground]] {{7 33} {} 1 1}
proc held {taxol} { set st [made 60 $::FALLS]; dict set st x 360.0; go st 1; if {$taxol} { dict set st x 888.0; dict set st y 470.0; dict set st safe 9.0; go st 2 } else { go st 2 }; set x [dict get $st chase x]; go st 60; expr {[dict get $st chase x] - $x} }
testkit same "taxol holds it up" [list [expr {[held 0] > 280}] [held 1]] {1 0.0}
set st [made 60 $FALLS]; dict set st x 360.0; go st 500; dict set st y 790.0; dict set st mode play; set ev {}; go st 200
testkit same "a life lost, the track is whole again" [list [dict get $st gone] [dict exists $st taken 15,11]] {{} 0}

# --- the proteasome
set DEN {7 "........................WWWW" 8 "........................WWWW" 9 "........................WWWW" 10 "........................WWWW" 11 "..P...o.................ZWWW" 12 "========================================"}
proc den {} { set st [made 40 $::DEN]; dict set st x 700.0; dict set st big 1; dict set st atp 20; return $st }
set st [den]; set ev {}; go st 1 shoot 1; go st 50
testkit same "shut, a shot does nothing" [list [llength [said clang]] [dict get $st boss hp]] {1 6}
proc does {what} { upvar 1 st st; set i 0; while {[R::boss_does $st] ne $what && [incr i] < 600} { dict set st safe 1.0; go st 1 } }
does open; set x [dict get $st x]; go st 20
testkit check "open, it pulls" {[dict get $st x] > $x + 30}
set x [dict get $st x]; go st 20 duck 1
testkit check "but not who ducks" {[dict get $st x] - $x < 3}
does shut; does open; set ev {}; for {set i 0} {$i < 12} {incr i} { dict set st safe 1.0; dict set st x 900.0; go st 10 shoot 1 }
testkit same "two shots in its mouth, and it shuts" [list [llength [said bosshit]] [dict get $st boss hp]] {2 4}
set st [den]; set ev {}; set i 0; while {![llength [said bossdead]] && [incr i] < 400} { dict set st safe 1.0; dict set st x 900.0; dict set st atp 9; go st 10 shoot 1 }
testkit same "after six it is gone, and the way is open" [list [dict get $st boss hp] [R::Solid $st 25 11]] {0 0}
dict set st y 790.0; dict set st safe 0.0; go st 200
testkit same "a life lost later, it stays so" [dict get $st boss hp] 0
set st [den]; dict set st safe 0.0; set ev {}; go st 60
testkit same "it spits three pieces" [list [llength [said spit]] [llength [dict get $st frags]]] {1 3}
set st [den]; dict set st atp 0; dict set st taken 6,11 1; for {set i 0} {$i < 330} {incr i} { dict set st safe 1.0; dict set st x 700.0; go st 1 }
testkit same "there is ATP again for who has none" [dict exists $st taken 6,11] 0
set st [den]; does open; dict set st x 1120.0; dict set st safe 0.0; go st 12
testkit same "its mouth hurts, and throws back" [list [dict get $st big] [expr {[dict get $st vx] < 0}]] {0 1}

# --- the end
set st [made 30 {11 "..P....G" 12 "=============================="}]; dict set st big 1; go st 120 mx 1
testkit same "delivered" [list [dict get $st mode] [dict get [R::result $st] medal]] {won bronze}
dict set st secrets {a b}; set two [dict get [R::result $st] medal]; dict set st secrets {a b c}; set three [dict get [R::result $st] medal]; dict set st lost 1
testkit same "medals: two hidden cargoes, three, three with a life lost" [list $two $three [dict get [R::result $st] medal]] {silver gold silver}
dict set st delivered 0
testkit same "empty-handed: none" [dict get [R::result $st] medal] none

# never inside a wall, whatever the keys: a thousand turns of a fixed die in level 1
set st [R::fresh 0]; set seed 5; set bad 0; set in [key]
for {set i 0} {$i < 20000} {incr i} {
    if {$i % 9 == 0} { set seed [expr {($seed * 16807) % 2147483647}]; set in [key mx [expr {$seed % 5 ? 1 : -1}] jump [expr {$seed % 3 > 0}] hop 1 shoot [expr {$seed % 7 == 0}] put [expr {$seed % 31 == 0}] duck [expr {$seed % 4 == 0}] boost [expr {$seed % 11 < 5}]]; if {$seed % 13 == 0 && [::kinesinquest::rules::Room $st [dict get $st x] [dict get $st y] [::kinesinquest::rules::High $st legs 1]]} { dict set st legs 1; dict incr st atp 5 } } else { dict set in hop 0 }
    if {[dict get $st mode] ne "play"} { dict set st lives 4; if {[dict get $st mode] ne "dead"} { set st [R::fresh 0] } }
    R::step st $in
    if {[dict get $st mode] eq "play" && ![::kinesinquest::rules::Room $st [dict get $st x] [dict get $st y] [::kinesinquest::rules::High $st]]} { incr bad }
}
testkit same "never inside a wall" $bad 0
testkit done -min 84
