# What the first Kinesin Run 3D (3d/motor3d, not in this repository) does, written down for
# the tests: tests/fixtures/course_<n>.txt and play_<n>_<player>.txt. Run in VMD:
#
#   GAMES=/path/to/the/first/games vmd -dispdev text -startup /dev/null -e tools/record_today.tcl
#
# from the game's folder. The files are kept: this is run again only if they are doubted.

set out [file join [pwd] tests fixtures]
set ::env(VMDGAMES_SCORES) [file join $::env(TMPDIR) kinesinrun-scores.txt]
source [file join $::env(GAMES) 3d motor3d motor3d.tcl]
upvar #0 ::Motor3D::S S

proc write {file lines} {
    set ch [open $file w]
    fconfigure $ch -encoding utf-8 -translation lf
    puts $ch [join $lines \n]
    close $ch
}

# The keys each player presses before a tick.
proc keys_of {player tick} {
    upvar #0 ::Motor3D::S S
    if {$player eq "idle"} { return {} }
    if {$player eq "hopper"} { return [lindex {{} {space}} [expr {$tick % 20 == 0}]] }
    # (the one of tests/motor_cases.tcl, who wins)
    set keys {}
    lassign [lindex $S(events) $S(next)] d kind lane high
    if {$kind eq ""} { return {} }
    if {$kind in {block mine}} { incr lane }
    if {$kind eq "sweep"} { incr lane [expr {$lane < $S(lane) ? 2 : -2}] }
    if {$kind eq "arch" && $S(y) > 0} { lappend keys Down }
    if {$kind in {gap breach arch}} { set lane $S(lane) }
    if {$kind eq "breach" && !$S(boots) && !$S(mega) && $d - $S(s) < 0.82 * $S(speed) && $::jumped != $S(next)} {
        lappend keys m
        set ::jumped $S(next)
    }
    if {$lane != $S(lane)} { lappend keys [expr {$lane > $S(lane) ? "Right" : "Left"}] }
    if {($high || $kind in {wall gap}) && $d - $S(s) < 0.47 * $S(speed) && $::jumped != $S(next)} {
        lappend keys space
        set ::jumped $S(next)
    }
    return $keys
}

proc row {} {
    upvar #0 ::Motor3D::S S
    list [format %.5f $S(s)] [format %.5f $S(x)] [format %.5f $S(y)] $S(life) $S(score) $S(count)
}

for {set n 0} {$n < 6} {incr n} {
    foreach player {winner idle hopper} {
        array set S [list s 0.0 time 0.0 life 3 score 0 count 0 next 0 events {} notice {} until 0 state playing level $n choice $n]
        ::Motor::prepare ::Motor3D $n
        if {$player eq "winner"} {
            ::Motor3D::buildPath
            set lines [list "speed $S(speed)" "span $S(span)" "length $S(length)" "goal $S(goal)" "motor $S(motor)" "payload $S(payload)" "destination $S(destination)"]
            foreach e $S(events) { lappend lines "event $e" }
            for {set i 0} {$i < 40} {incr i} {
                set d [expr {$S(length) * $i / 39.0}]
                set lane [expr {0.7 * $i - 9}]
                set h [expr {$i % 4}]
                lappend lines "point $lane $h $d [lmap v [::Motor3D::point $lane $h [expr {-$d}]] { format %.4f $v }]"
            }
            write [file join $out course_$n.txt] $lines
        }
        set ::jumped -1
        set lines {}
        for {set t 0} {$t < 4000 && $S(state) eq "playing"} {incr t} {
            set keys [keys_of $player $t]
            foreach k $keys { ::Motor::control ::Motor3D $k }
            ::Voyage::step ::Motor3D 0.05
            if {[llength $keys] || $t % 20 == 0 || $S(state) ne "playing"} { lappend lines "$t {$keys} [row]" }
        }
        lappend lines "end $S(state)"
        write [file join $out play_${n}_$player.txt] $lines
        puts "RECORDED $n $player $S(state) life $S(life) score $S(score) count $S(count) time $S(time)"
    }
}
quit
