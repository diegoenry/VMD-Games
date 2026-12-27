# T0 · held keys (lib/keys.tcl): a key is held from its press to its
# release, through the system's auto-repeat, whether it repeats presses
# and releases (X11) or presses only (Aqua).

source [file join [file dirname [file dirname [file normalize [info script]]]] setup.tcl]
package require racetrack::keys
testkit begin keys
set K ::racetrack::keys

set k [${K}::press [${K}::new] Up 0]
testkit same "keys_hold: held after the press" [${K}::held $k 10] throttle
testkit same "keys_hold: still held later" [${K}::held $k 500] throttle
set k [${K}::press [${K}::release [${K}::press [${K}::new] Up 0] Up 100] Up 110]
testkit same "keys_x11_repeat: a release and a press 10 ms apart is a repeat" [${K}::held $k 120] throttle
set k [${K}::release $k Up 300]
testkit same "keys_x11_repeat: within 30 ms of the release still held" [${K}::held $k 320] throttle
testkit same "keys_x11_repeat: released after 30 ms" [${K}::held $k 331] {}
set k [${K}::new]
foreach t {0 40 80} { set k [${K}::press $k Up $t] }
set k [${K}::release $k Up 100]
testkit same "keys_aqua_repeat: presses only, then the release" [${K}::held $k 131] {}
set k [${K}::press [${K}::press [${K}::new] Left 0] Right 5]
testkit same "keys_both_steer: both held" [${K}::held $k 10] {left right}
testkit same "keys_both_steer: steering nowhere" [dict get [${K}::input $k 10] steer] 0
set k [${K}::press [${K}::press [${K}::new] Left 0] Down 0]
testkit same "keys_steer_sign: brake and left, left is +" [${K}::input $k 10] {throttle 0 brake 1 steer 1 boost 0}
testkit same "keys_blur: nothing held after the window loses the keyboard" [${K}::held [${K}::blur $k] 10] {}
testkit same "keys_wasd: w is the throttle" [${K}::held [${K}::press [${K}::new] w 0] 1] throttle
testkit same "keys_wasd: D is right" [${K}::held [${K}::press [${K}::new] D 0] 1] right
testkit same "keys_unknown: x ignored" [${K}::held [${K}::press [${K}::new] x 0] 1] {}
testkit same "keys_unknown: a release never pressed" [${K}::held [${K}::release [${K}::new] Up 0] 1] {}
testkit same "action: the keysym's" [list [${K}::action Up] [${K}::action space] [${K}::action p]] {throttle boost {}}
testkit same "keys_boost: space boosts" [${K}::input [${K}::press [${K}::new] space 0] 1] {throttle 0 brake 0 steer 0 boost 1}
# a key pressed in the 3D window: VMD never says when it is let go
set k [${K}::press [${K}::new] Up 0 700]
testkit same "keys_provisional: held at first" [${K}::held $k 600] throttle
testkit same "keys_provisional: let go when nothing more is heard of it" [${K}::held $k 701] {}
set k [${K}::press $k Up 500]
testkit same "keys_provisional: a repeat makes it a key like any other" [${K}::held $k 5000] throttle
testkit same "keys_provisional: until its release" [${K}::held [${K}::release $k Up 5000] 5031] {}
set k [${K}::press [${K}::press [${K}::new] Up 0 700] Up 300 1000]
testkit same "keys_provisional: pressed again in the 3D window, held longer" [${K}::held $k 800] throttle
testkit same "keys_provisional: and let go after the later time" [${K}::held $k 1001] {}
set k [${K}::press [${K}::press [${K}::new] Up 0] Up 300 1000]
testkit same "keys_provisional: a key held in the panel is not made provisional" [${K}::held $k 5000] throttle
testkit done -min 23
