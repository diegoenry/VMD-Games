# kinesinquest::sound — what is heard: the arcade part of that name, and what each event of
# this game sounds like. The music has a layer more while a cargo is carried.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require kinesinquest::records 0.1

::vmdgames::arcade::use sound ::kinesinquest::sound [list TITLE "Kinesin Quest" HERE [file dirname [file dirname [file normalize [info script]]]]]

namespace eval ::kinesinquest::sound {
    # event -> its sound and how loud
    variable SOUNDS {
        jump {jump 0.3} land {land 0.2} spring {spring 0.55} bump {bump 0.4} atp {atp 0.35} vesicle {vesicle 0.5}
        crust {crust 0.5} grab {grab 0.7} drop {drop 0.5} loose {loose 0.85} gone {gone 0.5} shot {shot 0.35}
        dry {dry 0.4} poof {poof 0.3} tau {tau 0.5} stomp {stomp 0.6} down {down 0.5} acid {acid 0.22} secret {secret 0.8}
        check {check 0.6} die {die 0.8} back {back 0.4} won {won 0.9} over {over 0.8}
        legs {legs 0.7} short {short 0.8} boost {boost 0.45} loop {loop 0.6} looped {looped 0.7}
        boing {boing 0.5} snap {snap 0.4} crumble {crumble 0.8} taxol {taxol 0.7} spit {spit 0.5} clang {clang 0.45}
        bosshit {bosshit 0.75} bossdead {bossdead 0.95}
        begin {begin 0.6} pause {pause 0.5} menu {menu 0.3}
    }
}

# An event of the rules (or begin, pause, menu), at a state of them.
proc ::kinesinquest::sound::heard {event st} {
    variable SOUNDS
    set what [lindex $event 0]
    lassign [dict get $SOUNDS $what] name volume
    if {$st ne "" && $what eq "jump" && [dict get $st big]} { set name leap }
    Play $name $volume
    switch $what {
        grab - back - check { music_for $st }
        loose { if {![muted]} { Say dip }; music_for $st }
        drop { music_for $st }
        die - won - over { quiet }
    }
}

proc ::kinesinquest::sound::music_for {st} {
    if {$st eq ""} { leg 1; return }
    leg [expr {[dict get $st big] ? 4 : 2}]
}

package provide kinesinquest::sound 0.1.0
