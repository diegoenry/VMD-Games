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
testkit same "keys_input: brake and left" [${K}::input $k 10] {throttle 0 brake 1 steer -1}
testkit same "keys_blur: nothing held after the window loses the keyboard" [${K}::held [${K}::blur $k] 10] {}
testkit same "keys_wasd: w is the throttle" [${K}::held [${K}::press [${K}::new] w 0] 1] throttle
testkit same "keys_wasd: D is right" [${K}::held [${K}::press [${K}::new] D 0] 1] right
testkit same "keys_unknown: x ignored" [${K}::held [${K}::press [${K}::new] x 0] 1] {}
testkit same "keys_unknown: a release never pressed" [${K}::held [${K}::release [${K}::new] Up 0] 1] {}
testkit same "action: the keysym's" [list [${K}::action Up] [${K}::action space]] {throttle {}}
testkit done -min 15
