# T0 · foldpark's commands: the version, the subcommands offered, and the
# values refused before anything is done.

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require foldpark
testkit begin foldpark

testkit same "version: the package's" [foldpark version] [package provide foldpark]
testkit same foldpark_subcommands [lsort [dict keys [namespace ensemble configure ::foldpark -map]]] \
    [lsort {open build pieces ride pause resume restart overview seek speed cruise camera color scenery cart pillars tour contacts clear status gui version}]
testkit err foldpark_speed_refused {foldpark speed 9} {*0.2 to 3.5*} {FOLDPARK VALUE*}
testkit err foldpark_camera_refused {foldpark camera sideways} {*sideways*} {FOLDPARK VALUE*}
testkit err foldpark_color_refused {foldpark color sideways} {*sideways*} {FOLDPARK VALUE*}
testkit err foldpark_tour_refused {foldpark tour sideways} {*start*} {FOLDPARK USAGE*}
testkit err foldpark_build_option_refused {foldpark build -smoothing 2} {foldpark build: -smoothing*} {FOLDPARK VALUE*}
testkit err foldpark_build_spine_refused {foldpark build -spine maybe} {foldpark build: -spine*} {FOLDPARK VALUE*}
testkit err foldpark_build_unknown_option {foldpark build -wobble 1} {foldpark build*} {FOLDPARK USAGE*}
testkit err foldpark_ride_needs_track {foldpark ride} {*build*} {FOLDPARK STATE*}
testkit done -min 10
