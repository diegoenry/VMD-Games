# druginvaders::sound — what is heard: the arcade part of that name, and what each event of
# this game sounds like. The music has a layer more every other stage, and all four for a boss.

package require Tcl 8.6-
package require vmdgames::arcade 0.1
package require druginvaders::records 0.1

::vmdgames::arcade::use sound ::druginvaders::sound [list TITLE "Drug Invaders" HERE [file dirname [file dirname [file normalize [info script]]]]]
namespace eval ::druginvaders::sound { namespace export heard music_for }

proc ::druginvaders::sound::names {} {
    concat {fire kill wrong graze hit lose clear win dash blast full charge beam dive twin slow pop capsule took announce mutate bossdown row begin pause menu load} \
        [lmap i {1 2 3 4} { set i music$i }]
}

proc ::druginvaders::sound::music_for {i} { leg [lindex {1 2 4 2 3 4 3 3 4} $i] }

# An event of the rules (or menu, load, begin, pause), at a state of them.
proc ::druginvaders::sound::heard {event st} {
    switch [lindex $event 0] {
        fire { Play fire 0.16 }
        right { Play kill 0.45 }
        wrong - bosswrong { Play wrong 0.4 }
        bossright { Play pop 0.22 }
        virion { Play pop 0.35 }
        graze { Play graze 0.25 }
        hit { Play hit 0.9; if {![muted]} { Say dip } }
        lost { quiet; Play lose 0.8 }
        clear { Play clear 0.7 }
        won { quiet; Play win 0.9 }
        dash { Play dash 0.45 }
        blast { Play blast 0.9 }
        full { Play full 0.6 }
        charge { Play charge 0.4 }
        beam { Play beam 0.55 }
        dive { Play dive 0.4 }
        twin { Play twin 0.45 }
        slow { Play slow 0.6 }
        capsule { Play capsule 0.5 }
        took { Play took 0.7 }
        announce { Play announce 0.5 }
        mutate - rage { Play mutate 0.8 }
        bossdown { Play bossdown 1.0 }
        row { if {[lindex $event 1] > 1} { Play row 0.45 } }
        begin { Play begin 0.6 }
        pause { Play pause 0.5 }
        menu { Play menu 0.3 }
        load { Play load 0.5 }
    }
}

package provide druginvaders::sound 0.1.0
