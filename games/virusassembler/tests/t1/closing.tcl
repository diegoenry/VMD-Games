# T1 · the end of a game: the closed shell turns once, clear of its card; HK97 grows
# from prohead to head, worked out in the background during the game.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
set ::env(VMDKIT_HOME) [file join $::plugintest::out "home-closing-[pid]-[clock clicks]"]
package require virusassembler
testkit begin closing
set A ::virusassembler::play
set S ::virusassembler::scene
set M ::virusassembler::mature
set V ::virusassembler::vec
set ${A}::Timer 0
proc steps {n {dt 0.05}} { for {set i 0} {$i < $n} {incr i} { ::virusassembler::play::step $dt } }
proc settle {ms} { after $ms {set ::settled 1}; vwait ::settled }
proc put {} { lassign [::virusassembler::players::choose $::virusassembler::play::G best] s k; virusassembler site $s; virusassembler turn [expr {$k - [dict get [virusassembler status] spin]}]; virusassembler dock }
# to the moment the last piece is home
proc finish {} { while {[dict get $::virusassembler::play::G over] eq ""} { put }; while {[dict get [virusassembler status] state] ne "closed"} { steps 1 } }
proc working {} { llength [vmdkit job running -host $::virusassembler::mature::JOBS] }

# --- one whole turn, the shell above the card
virusassembler play 2 -mode calm
finish
lassign [${S}::seen] R0
set before [lindex [${S}::seen] 3]
set scale [lindex [${S}::seen] 2]
# (the angle round the screen's upright, followed on from step to step)
set turned 0.0; set was $R0
for {set i 0} {$i < 100} {incr i} {
    steps 1
    lassign [${S}::seen] R
    set by [${V}::compose $R [${V}::back $R0]]
    set a [expr {atan2([lindex $by 2], [lindex $by 0])}]
    while {$a < $turned - 0.5} { set a [expr {$a + 2 * acos(-1)}] }
    set turned $a
    set was $R
}
testkit near "closing_turns: once round" $turned [expr {2 * acos(-1)}] 0.005
testkit near "closing_turns: and back as it was" [lindex [${V}::turn_of [${V}::compose $was [${V}::back $R0]]] 1] 0 0.05
testkit check "closing_turns: raised over the card, and smaller" {[lindex [${S}::seen] 3 1] > [lindex $before 1] + 0.2}
testkit same "closing: only HK97 grows" [working] 0
virusassembler restart
steps 12
testkit check "closing: again, the eye where it was" {abs([lindex [${S}::seen] 3 1] - [lindex $before 1]) < 1e-3 && abs([lindex [${S}::seen] 2] / $scale - 1) < 1e-3}

# --- HK97
virusassembler play 4 -mode calm
testkit same "mature_job: not before the first piece is docked" [working] 0
# the event loop has its turn all along; a busy Mac stops VMD now and then: the best of three
set holds {}
for {set try 0} {$try < 3} {incr try} {
    virusassembler play 4 -mode calm
    put; steps 8
    set huds [vmdkit vmd views [::virusassembler::hud::mols]]
    set ::longest 0; set ::last [clock milliseconds]
    proc beat {} { set now [clock milliseconds]; set ::longest [expr {max($::longest, $now - $::last)}]; set ::last $now; set ::beating [after 5 beat] }
    beat
    set t0 [clock milliseconds]
    while {[working] && [clock milliseconds] - $t0 < 30000} { settle 20 }
    after cancel $::beating
    lappend holds $::longest
    if {$::longest <= 80} break
}
testkit note "mature_job: [expr {[clock milliseconds] - $t0}] ms in all; VMD held at most $holds ms"
testkit check "mature_job: VMD never held longer than 80 ms" {[tcl::mathfunc::min {*}$holds] <= 80}
testkit same "mature_job: the words on the screen stay where they are" [vmdkit vmd views [::virusassembler::hud::mols]] $huds
testkit same "mature_job: ready, and out of sight" [list [${M}::is_ready] [molinfo [${S}::mol_of mature] get drawn]] {1 0}
# its first and last states are the two entries
set l [dict get $::virusassembler::play::G level]
set m [${S}::mol_of mature]
set states [::virusassembler::level::states $l]
set worst 0.0; set r0 0.0; set r1 0.0; set at 0; set k 0
set last [expr {[molinfo $m get numframes] - 1}]
foreach pair $states {
    lassign $pair a b
    set n [llength $a]
    if {$k % 20 == 0} {
        foreach f [list 0 $last] want [list $a $b] {
            set s [atomselect $m "index $at to [expr {$at + $n - 1}]" frame $f]
            set sum 0.0
            foreach p [$s get {x y z}] q $want { set sum [expr {$sum + [${V}::dist $p $q] ** 2}] }
            $s delete
            set worst [expr {max($worst, sqrt($sum / $n))}]
        }
        set r0 [expr {$r0 + [${V}::len [${V}::mean $a]]}]; set r1 [expr {$r1 + [${V}::len [${V}::mean $b]]}]
    }
    incr at $n; incr k
}
testkit check "mature_states: first the prohead, last the head (within [format %.2f $worst] Å rms)" {$worst < 0.1}
testkit check "mature_states: from [format %.0f [expr {$r0 / 21}]] to [format %.0f [expr {$r1 / 21}]] Å" {abs($r0 / 21 - 229) < 12 && abs($r1 / 21 - 281) < 12}
# played
finish
steps 78
testkit same "mature: the prohead first turns" [list [molinfo $m get drawn] [molinfo [${S}::mol_of shell] get drawn]] {0 1}
steps 6
testkit same "mature: then it grows" [list [molinfo $m get drawn] [molinfo [${S}::mol_of shell] get drawn]] {1 0}
set f0 [molinfo $m get frame]
steps 30
testkit check "mature: step by step" {[molinfo $m get frame] > $f0}
steps 60
testkit same "mature: to the end, and stays" [molinfo $m get frame] $last
testkit same "mature: the words still there" [vmdkit vmd views [::virusassembler::hud::mols]] $huds
testkit same "mature: seen as the shell is" [dict get [vmdkit vmd views [list $m]] $m] [dict get [vmdkit vmd views [list [${S}::mol_of shell]]] [${S}::mol_of shell]]
virusassembler restart
testkit same "mature: again: the shell to be built, nothing worked out twice" [list [molinfo $m get drawn] [molinfo [${S}::mol_of shell] get drawn] [${M}::is_ready] [working]] {0 1 1 0}
virusassembler stop
testkit same "mature: gone with the game" [list [vmdkit vmd owned_all -host VirusAssembler] [molinfo list]] {{} {}}

# --- closed before it is ready; stopped in the middle
virusassembler play 4 -mode calm
set ::virusassembler::mature::Hold 1
finish
steps 100
proc texts {} { concat {*}[lmap m [::virusassembler::hud::mols] { lmap i [graphics $m list] { set x [graphics $m info $i]; if {[lindex $x 0] ne "text"} continue; lindex $x 2 } }] }
testkit check "mature: and says so" {[llength [lsearch -all [texts] "*a moment*"]] == 1}
testkit same "mature: not ready at the end of the turn: it waits" [molinfo [${S}::mol_of shell] get drawn] 1
set ::virusassembler::mature::Hold 0
set t0 [clock milliseconds]
while {![${M}::is_ready] && [clock milliseconds] - $t0 < 30000} { settle 20 }
steps 2
testkit same "mature: and grows when it is" [molinfo [${S}::mol_of shell] get drawn] 0
virusassembler stop
virusassembler play 4 -mode calm; put; steps 2; settle 30
set on [working]
virusassembler stop
settle 60
testkit same "mature_job: stopped with the game" [list $on [working] [molinfo list]] {1 0 {}}
# the work fails: the end is the end
virusassembler play 4 -mode calm
rename ::virusassembler::shell::tween ::virusassembler::shell::tween_kept
proc ::virusassembler::shell::tween {args} { error "a fault on purpose" }
set ::heard {}
vmdkit logto [list lappend ::heard]
put; steps 2; settle 200
finish
steps 100
testkit same "mature: it cannot be worked out: nothing is waited for, and it is said once" [list $::virusassembler::play::Moves [llength [lsearch -all $::heard "*will not grow up*"]]] {{} 1}
vmdkit logto ""
rename ::virusassembler::shell::tween {}
rename ::virusassembler::shell::tween_kept ::virusassembler::shell::tween
virusassembler stop
testkit done -min 24
