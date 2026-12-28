# T1 · the scene in VMD (lib/scene.tcl): what is built shown and nothing else, the
# piece where it belongs, the frame and the cursor, the user's own molecules hidden
# and back as they were.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
source [file join $::plugintest::root tests fixture.tcl]
package require virusassembler::scene
package require virusassembler::players
package require vmdkit::json
testkit begin scene
set S ::virusassembler::scene
set G ::virusassembler::game
set P ::virusassembler::players
set W ::virusassembler::view
set V ::virusassembler::vec
proc shown {what} {
    set m [${::S}::mol_of $what]
    set out {}; set i 0
    foreach c [dict get $::l open] { if {[mol showrep $m $i]} { lappend out $c }; incr i }
    return $out
}
proc settle {} { after 60 {set ::settled 1}; vwait ::settled }
proc state {} { list [molinfo list] [molinfo top] [vmdkit vmd views [molinfo list]] [lmap m [molinfo list] {molinfo $m get drawn}] [lmap m [molinfo list] {molinfo $m get active}] }

# the user's own: one shown, one hidden
set mine [mol new atoms 4]; animate dup $mine; set a [atomselect $mine all]; $a set {x y z} {{0 0 0} {1 0 0} {0 1 0} {0 0 5}}; $a delete
set hidden [mol new atoms 2]; animate dup $hidden; molinfo $hidden set drawn 0
mol top $mine
molinfo $mine set rotate_matrix {{{0 1 0 0} {-1 0 0 0} {0 0 1 0} {0 0 0 1}}}
set before [state]

foreach e $vatest::ENTRIES {
    set l [vatest::level $e]
    set t0 [clock milliseconds]
    ${S}::open_level $l
    set ms [expr {[clock milliseconds] - $t0}]
    set m [${S}::mol_of shell]
    set body [llength [dict get $l body]]
    testkit same "scene_open: $e: one representation a capsomer, all hidden, the body drawn" [list [molinfo $m get numreps] [shown shell] [shown weak]] [list [expr {[llength [dict get $l open]] + ($body > 0)}] {} {}]
    testkit note "scene_open: $e opened in $ms ms"
    testkit check "scene_open: $e: in time" {$ms < [lindex {3000 12000} [expr {$e eq "3J3Y"}]]}
    if {$body} { testkit same "scene_open: $e: the body is there" [mol showrep $m [llength [dict get $l open]]] 1 }
    # a game, the scene after each docking
    set g [${G}::start $l clock 4]; set wrong 0; set most 0; set moves 0; set slow 0
    for {set k 0} {$k < 8 && [dict get $g over] eq ""} {incr k} {
        lassign [${P}::choose $g anywhere] site spin
        set us [lindex [time { ${S}::piece $g $site $spin; ${S}::cursor $g $site $spin; ${S}::follow }] 0]
        set slow [expr {max($slow, $us)}]
        set g [${G}::dock $g $site $spin]
        set most [expr {max($most, [lindex [time { ${S}::sync $g }] 0])}]
        set trembling [lsort -integer [concat {*}[lmap id [dict keys [dict get $g weak]] {dict get $g pieces $id}]]]
        set steady [lsort -integer [lmap c [dict keys [dict get $g shell]] { if {$c in $trembling || $c in [dict get $l body]} continue; set c }]]
        if {[shown shell] ne $steady || [shown weak] ne $trembling} { incr wrong }
    }
    testkit same "scene_sync: $e: shown as the game has it, $k dockings" $wrong 0
    testkit check "scene_times: $e: a docking [expr {$most / 1000}] ms, a move [expr {$slow / 1000}] ms" {$most < 100000 && $slow < 20000}
    # back to the beginning
    ${S}::sync [${G}::again $g]
    testkit same "scene_sync: $e: empty again" [list [shown shell] [shown weak]] {{} {}}
    ${S}::shut
}
testkit same "scene_shut: only the user's things, as they were" [state] $before

# the piece
set l [vatest::level 1QGT]
${S}::open_level $l
set m [${S}::mol_of piece]
set g [${G}::start $l calm 3]
set g [${G}::dock $g {*}[${P}::choose $g best]]
proc slots {} { set out {}; for {set i 0} {$i < 4} {incr i} { if {[mol showrep $::m $i]} { lappend out $i } }; return $out }
proc slot_centre {i} {
    set s [atomselect $::m [lindex [molinfo $::m get "{selection $i}"] 0]]
    set c [measure center $s]; set n [$s num]; $s delete; list $c $n
}
lassign [${P}::choose $g best] site spin
${S}::piece $g $site $spin
set sites [dict get [${G}::here $g $site $spin] sites]
testkit same "scene_piece: as many capsomers as it has" [llength [slots]] [llength [dict get $g piece joins]]
set far 0
foreach i [slots] c $sites {
    lassign [slot_centre $i] at n
    set pts [::virusassembler::level::points $l $c]
    if {$n != [llength $pts] || [${V}::dist $at [${V}::mean $pts]] > 0.05} { incr far }
}
testkit same "scene_piece: where it fits, that place's own capsomers" $far 0
# where it does not fit: as cut, and carried
set bad ""
foreach s [${G}::stands $g] { foreach sp {0 1 2 3 4 5} { if {![dict get [${G}::here $g $s $sp] fits]} { set bad [list $s $sp] } } }
${S}::piece $g {*}$bad
set far 0
foreach i [slots] c [dict get $g piece from] { if {[${V}::dist [lindex [slot_centre $i] 0] [${V}::mean [::virusassembler::level::points $l $c]]] > 0.05} { incr far } }
testkit same "scene_piece: where it does not, as it was cut" $far 0

# the views: the piece's follows the shell's
set R [${W}::turned $::virusassembler::vec::SAME $l $site]
${S}::piece $g $site $spin
${S}::look_from $R [${W}::pivot $l $site]
${S}::follow -out 60
# where a point of a molecule is on the screen, by its matrices
proc seen {m p} { foreach M [lindex [dict values [vmdkit vmd views $m]] 0] { set p [coordtrans $M $p] }; return $p }
set c [lindex $sites 0]; set p [lindex [::virusassembler::level::points $l $c] 10]
set k [lindex [molinfo [${S}::mol_of shell] get scale_matrix] 0 0 0]
set d [${V}::sub [seen $m $p] [seen [${S}::mol_of shell] $p]]
set want [${V}::mul [${V}::moved $R [lindex [dict get $l normal] $site]] [expr {60 * $k}]]
testkit near "scene_follow: the piece held 60 Å off along the site's axis" [${V}::dist $d $want] 0 1e-3
testkit check "scene_follow: to the right, as the eye has it" {[lindex $d 0] > 0 && abs([lindex $d 1]) < 1e-3}
# the mouse turns everything: the rest goes with the shell
rotate y by 25
${S}::follow -out 60
set d2 [${V}::sub [seen $m $p] [seen [${S}::mol_of shell] $p]]
testkit near "scene_follow: after the mouse too" [${V}::len $d2] [${V}::len $d] 1e-4
testkit check "scene_follow: turned with it" {[${V}::dist $d $d2] > 0.2 * [${V}::len $d]}

# the frame and the cursor
proc kinds {m what} { llength [lsearch -all -exact [lmap i [graphics $m list] {lindex [graphics $m info $i] 0}] $what] }
proc colours {m} { lsort -unique [lmap i [graphics $m list] { set x [graphics $m info $i]; if {[lindex $x 0] ne "color"} continue; lindex $x 1 }] }
set f [${S}::mol_of frame]
${S}::sync $g
set edges [dict create]
foreach c [dict keys [dict get $g free]] { foreach d [lindex [dict get $l nb] $c] { dict set edges [lsort -integer [list $c $d]] 1 } }
${S}::cursor "" 0 0
testkit same "scene_frame: an edge for each side of an empty site, once" [kinds $f line] [dict size $edges]
${S}::cursor $g $site $spin
set sides [tcl::mathop::+ {*}[lmap c $sites {lindex [dict get $l ring] $c}]]
testkit same "scene_cursor: where it fits: the sides of all its sites, green or yellow" [list [kinds $f cylinder] [dict get [${G}::here $g $site $spin] holds]] [list $sides 1]
set col1 [colours $f]
${S}::cursor $g {*}$bad
testkit check "scene_cursor: where it does not: its own site, in another colour" {[kinds $f cylinder] == [lindex [dict get $l ring] [lindex $bad 0]] && [colours $f] ne $col1}

# the loose protein
${S}::loose 9.7
testkit same "scene_loose: a ring of five or six beads for each" [expr {[kinds [${S}::mol_of loose] sphere] >= 45 && [kinds [${S}::mol_of loose] sphere] <= 54}] 1
${S}::loose 0
testkit same "scene_loose: none" [kinds [${S}::mol_of loose] sphere] 0

# hidden while paused
${S}::hide_shell 1
testkit same "scene_hide: the shell, the piece and the frame" [lmap w {shell weak piece frame} {molinfo [${S}::mol_of $w] get drawn}] {0 0 0 0}
${S}::hide_shell 0
testkit same "scene_hide: and back" [lmap w {shell weak piece frame} {molinfo [${S}::mol_of $w] get drawn}] {1 1 1 1}

# its molecules are asked for a dozen times a step: the kit is asked once for each
set ::asked 0
proc asked {args} { incr ::asked }
set first [lmap w {shell weak piece frame loose} {${S}::mol_of $w}]
trace add execution ::vmdkit::vmd::owned enter asked
for {set i 0} {$i < 20} {incr i} { ${S}::mols; ${S}::follow -out 1.0 -shake 0.001 }
testkit same "scene_mol_of: the kit is not asked again while they are there" [list $::asked [lmap w {shell weak piece frame loose} {${S}::mol_of $w}]] [list 0 $first]
# (one deleted by hand is not given: the game ends by that)
mol delete [${S}::mol_of loose]
testkit same "scene_mol_of: not one that was deleted" [list [${S}::mol_of loose] [llength [${S}::mols]] [expr {$::asked > 0}]] {{} 4 1}
trace remove execution ::vmdkit::vmd::owned enter asked

# theirs
testkit same "scene_theirs_hidden: not drawn while the game is" [lmap x [list $mine $hidden] {molinfo $x get drawn}] {0 0}
set late [mol new atoms 3]; animate dup $late
# (VMD says so when it gets to it)
for {set i 0} {$i < 50 && [molinfo $late get drawn]} {incr i} { settle }
testkit same "scene_theirs_hidden: nor one loaded meanwhile" [molinfo $late get drawn] 0
${S}::shut
testkit same "scene_theirs_hidden: shown or not again as they were" [lmap x [list $mine $hidden $late] {molinfo $x get drawn}] {1 0 1}
testkit same "scene_shut: one loaded meanwhile seen as the user's others" [dict get [vmdkit vmd views $late] $late] [dict get [vmdkit vmd views $mine] $mine]
testkit same "scene_shut: no molecule of the game's left" [list [vmdkit vmd owned_all -host VirusAssembler] [${S}::mols] [${S}::mol_of shell]] {{} {} {}}
foreach x [list $mine $hidden $late] { mol delete $x }
testkit done -min 48
