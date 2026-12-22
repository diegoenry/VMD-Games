# Plays the controller's helper: says what it is told to in its arguments, then repeats what it
# hears to a file until its input ends.
fconfigure stdout -buffering line
foreach line [lrange $argv 1 end] { puts $line }
set f [open [lindex $argv 0] w]
fconfigure $f -buffering line
while {[gets stdin line] >= 0} { puts $f $line }
puts $f ended
