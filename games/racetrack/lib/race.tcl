# racetrack::race — the race round the car: the lights, the medals, the rival
# to beat, where a ghost is, and the records kept between sessions (no VMD).
#
# A race has one clock, from the lights to the line after the last lap. The
# rivals drive whole races of the same length from the same lights; medals go
# by that time. Records belong to the road (fingerprint), not to a molecule's
# name: another crystal form or another frame is another circuit.
#
# A record is a dict: best (s) and its trace, lap (the best, s), medal (gold
# silver bronze none), rivals (name → {t trace}), name, chain, mutations. What
# is not there yet has no key. Records are files in the kit's folder,
# RaceTrack/records/<fingerprint>.json.

package require Tcl 8.6-
package require vmdkit
package require vmdkit::files
package require vmdkit::json

namespace eval ::racetrack::race {
    variable LIGHTS 3.0        ;# s before the start
    variable VERSION 1         ;# of what a fingerprint is made of
    variable MEDALS {none bronze silver gold}
    variable LADDER {flat-out bronze careful silver expert gold}
    variable RADIUS 9.0        ;# m: about a loop's, to share a tenth of a second between loop and road
    variable Told 0            ;# warnings given that records cannot be written
}

# The lights at t s from the start (before it, t < 0): 3, 2, 1, go, then "".
proc ::racetrack::race::lights {t} {
    if {$t >= 1} { return "" }
    if {$t >= 0} { return go }
    expr {min(3, int(ceil(-$t)))}
}

# Where a ghost is t s after the lights, from its trace ({s phi d z} ten times
# a second): {s phi d z}, between two of its points by the time; at the first
# before, at the last ever after.
proc ::racetrack::race::at {trace t} {
    variable RADIUS
    set last [expr {[llength $trace] - 1}]
    set x [expr {max(0.0, $t * 10)}]
    set i [expr {int($x)}]
    if {$i >= $last} {
        set a [lindex $trace end]
        return [dict create s [lindex $a 0] phi [lindex $a 1] d [lindex $a 2] z [lindex $a 3]]
    }
    set u [expr {$x - $i}]
    # (lindex, not VMD's lassign, which is a script: this is asked every tick)
    set a [lindex $trace $i]; set b [lindex $trace $i+1]
    set s0 [lindex $a 0]; set p0 [lindex $a 1]; set d0 [lindex $a 2]; set z0 [lindex $a 3]
    set s1 [lindex $b 0]; set p1 [lindex $b 1]; set d1 [lindex $b 2]; set z1 [lindex $b 3]
    set s [expr {$s0 + $u * ($s1 - $s0)}]
    set phi ""
    if {$p0 ne "" && $p1 ne "" && $s0 == $s1} {
        set s $s0
        set phi [expr {$p0 + $u * ($p1 - $p0)}]
    } elseif {$p0 eq "" && $p1 ne "" && $s1 >= $s0} {
        # into a loop: the road to its foot first
        set way [expr {$u * ($s1 - $s0 + $RADIUS * $p1)}]
        set s [expr {min($s1, $s0 + $way)}]
        if {$way > $s1 - $s0} { set phi [expr {($way - ($s1 - $s0)) / $RADIUS}] }
    } elseif {$p0 ne "" && $p1 eq "" && $s1 >= $s0} {
        # out of it: the rest of the loop first
        set rest [expr {$RADIUS * (2 * acos(-1) - $p0)}]
        set way [expr {$u * ($rest + $s1 - $s0)}]
        if {$way < $rest} {
            set s $s0
            set phi [expr {$p0 + $way / $RADIUS}]
        } else {
            set s [expr {$s0 + $way - $rest}]
        }
    }
    dict create s $s phi $phi d [expr {$d0 + $u * ($d1 - $d0)}] z [expr {$z0 + $u * ($z1 - $z0)}]
}

# The medal of a race of t s, times the rivals' (name → s, those known): the
# best whose rival is beaten, and every rival before them. (On a short chain the
# flat-out driver may be the faster of two.) One who never gets there is not
# counted.
proc ::racetrack::race::medal {t times} {
    variable LADDER
    set medal none
    foreach {who what} $LADDER {
        if {![dict exists $times $who]} { continue }
        set his [dict get $times $who]
        if {$his == Inf} { continue }
        if {$t >= $his} { break }
        set medal $what
    }
    return $medal
}

# The rival to race: by choice auto the slowest not beaten by best ("" when
# there is none yet), then your own best; by name, that one; "" for nobody.
proc ::racetrack::race::target {best times {choice auto}} {
    variable LADDER
    switch -- $choice {
        off { return "" }
        best { if {$best ne ""} { return best }; return "" }
        auto {}
        default { if {[dict exists $times $choice]} { return $choice }; return "" }
    }
    foreach {who what} $LADDER {
        if {![dict exists $times $who] || [dict get $times $who] == Inf} { continue }
        if {$best eq "" || $best >= [dict get $times $who]} { return $who }
    }
    if {$best ne ""} { return best }
    return ""
}

# Sixteen hex digits for the road raced: its segments, what stands on it, its
# pickups, its grip, and the laps.
proc ::racetrack::race::fingerprint {c laps} {
    variable VERSION
    set said [list version $VERSION laps $laps]
    set degree [expr {180 / acos(-1)}]
    foreach s [dict get $c segs] {
        lappend said [list [lindex $s 0] [expr {round([lindex $s 1])}] [expr {round([lindex $s 2] * $degree)}] [lrange $s 5 5]]
    }
    foreach o [dict get $c stands] { lappend said [list [lindex $o 0] [expr {round([lindex $o 1])}] [format %.1f [lindex $o 2]]] }
    foreach p [dict get $c pickups] { lappend said [list [expr {round([lindex $p 0])}] [expr {round([lindex $p 1])}]] }
    set i 0
    foreach g [dict get $c grip] {
        if {$i % 10 == 0} { lappend said [expr {round($g * 20)}] }
        incr i
    }
    string range [vmdkit files sha256_text $said] 0 15
}

# --- records --------------------------------------------------------------------------------------

proc ::racetrack::race::record_file {id} {
    file join [vmdkit files home] RaceTrack records $id.json
}

# The record of a circuit, {} when there is none. A file that does not read as
# one is set aside (<name>.bad-<seconds>), never deleted.
proc ::racetrack::race::read_record {id} {
    set f [record_file $id]
    if {![file exists $f]} { return {} }
    if {![catch { Checked [vmdkit json parse [vmdkit files read_text $f]] } rec]} { return $rec }
    set aside $f.bad-[clock seconds]
    set n 0
    while {[file exists $aside]} { set aside $f.bad-[clock seconds]-[incr n] }
    if {[catch {file rename $f $aside} why]} { set aside $f }
    vmdkit log warning "RaceTrack: a circuit's record could not be read, and is set aside: $aside"
    return {}
}

# A record as its file holds it, as read_record gives it; an error when it is not one.
proc ::racetrack::race::Checked {said} {
    variable MEDALS
    set rec [dict create]
    dict for {k v} $said {
        switch -- $k {
            version { if {$v != 1} { error "version $v" } }
            best - lap { if {![string is double -strict $v]} { error "$k $v" }; dict set rec $k $v }
            medal { if {$v ni $MEDALS} { error "medal $v" }; dict set rec medal $v }
            trace { dict set rec trace [Points $v] }
            rivals {
                set all [dict create]
                dict for {who his} $v {
                    set t [dict get $his t]
                    if {$t eq "never"} { set t Inf }
                    if {![string is double -strict $t]} { error "rival $t" }
                    dict set all $who [dict create t $t trace [Points [dict get $his trace]]]
                }
                dict set rec rivals $all
            }
            name - chain - mutations { dict set rec $k $v }
        }
    }
    if {[dict exists $rec best] && ![dict exists $rec trace]} { error "a best race without its trace" }
    return $rec
}

# A trace as a file holds it: one string of numbers, s phi d z each, phi −1 off
# the loops (a JSON number each took VMD a fifth of a second).
proc ::racetrack::race::Points {numbers} {
    if {[llength $numbers] % 4} { error "a trace of [llength $numbers] numbers" }
    set out {}
    foreach {s phi d z} $numbers {
        foreach x [list $s $phi $d $z] { if {![string is double -strict $x]} { error "a trace with \"$x\"" } }
        set s [expr {double($s)}]; set d [expr {double($d)}]; set z [expr {double($z)}]
        if {$phi < 0} { set phi "" } else { set phi [expr {double($phi)}] }
        lappend out [list $s $phi $d $z]
    }
    return $out
}

proc ::racetrack::race::Numbers {trace} {
    set out {}
    foreach p $trace {
        foreach {s phi d z} $p break
        if {$phi eq ""} { set phi -1 }
        lappend out [format "%.2f %.3f %.2f %.2f" $s $phi $d $z]
    }
    vmdkit json str [join $out]
}

# Keep a record: 1, or 0 when it cannot be written (said once a session). What
# another VMD has written meanwhile is taken in: the better race, the better
# lap, the rivals of both.
proc ::racetrack::race::keep_record {id rec} {
    variable Told
    if {[catch {
        set rec [Merged [read_record $id] $rec]
        set pairs [list version 1]
        dict for {k v} $rec {
            switch -- $k {
                best - lap { lappend pairs $k [vmdkit json num $v] }
                trace { lappend pairs trace [Numbers $v] }
                rivals {
                    set his {}
                    dict for {who x} $v {
                        if {[dict get $x t] == Inf} {
                            set t [vmdkit json str never]
                        } else {
                            set t [vmdkit json num [dict get $x t]]
                        }
                        lappend his $who [vmdkit json obj [list t $t trace [Numbers [dict get $x trace]]]]
                    }
                    lappend pairs rivals [vmdkit json obj $his]
                }
                default { lappend pairs $k [vmdkit json str $v] }
            }
        }
        set f [record_file $id]
        file mkdir [file dirname $f]
        vmdkit files write_text $f [vmdkit json obj $pairs]\n -by RaceTrack -replace 1
    } why]} {
        if {!$Told} { vmdkit log warning "RaceTrack: records cannot be kept, the race goes on without: $why" }
        set Told 1
        return 0
    }
    return 1
}

proc ::racetrack::race::Merged {there rec} {
    variable MEDALS
    if {[dict exists $there best] && (![dict exists $rec best] || [dict get $there best] < [dict get $rec best])} {
        dict set rec best [dict get $there best]
        if {[dict exists $there trace]} { dict set rec trace [dict get $there trace] }
    }
    if {[dict exists $there lap] && (![dict exists $rec lap] || [dict get $there lap] < [dict get $rec lap])} {
        dict set rec lap [dict get $there lap]
    }
    if {[dict exists $there medal] && (![dict exists $rec medal]
        || [lsearch $MEDALS [dict get $there medal]] > [lsearch $MEDALS [dict get $rec medal]])} {
        dict set rec medal [dict get $there medal]
    }
    if {[dict exists $there rivals]} {
        set mine {}
        if {[dict exists $rec rivals]} { set mine [dict get $rec rivals] }
        dict set rec rivals [dict merge [dict get $there rivals] $mine]
    }
    return $rec
}

# The player's races forgotten, the rivals' kept: 1, or 0 when it cannot be.
proc ::racetrack::race::forget_record {id} {
    set rec [dict remove [read_record $id] best lap trace medal]
    set f [record_file $id]
    # (an empty record first: keep_record takes in what is there)
    if {[file exists $f] && [catch { vmdkit files write_text $f "{\"version\":1}\n" -by RaceTrack -replace 1 } why]} {
        vmdkit log warning "RaceTrack: the record could not be changed: $why"
        return 0
    }
    keep_record $id $rec
}

# A race taken into a record: {record new}. run is {t lap trace}; new says what
# it bettered: best, lap, medal.
proc ::racetrack::race::improve {rec run} {
    variable MEDALS
    set new {}
    if {![dict exists $rec best] || [dict get $run t] < [dict get $rec best]} {
        dict set rec best [dict get $run t]
        dict set rec trace [dict get $run trace]
        lappend new best
    }
    if {![dict exists $rec lap] || [dict get $run lap] < [dict get $rec lap]} {
        dict set rec lap [dict get $run lap]
        lappend new lap
    }
    if {[dict exists $rec rivals]} {
        set medal [medal [dict get $run t] [times $rec]]
        set had none
        if {[dict exists $rec medal]} { set had [dict get $rec medal] }
        if {[lsearch $MEDALS $medal] > [lsearch $MEDALS $had]} {
            dict set rec medal $medal
            lappend new medal
        }
    }
    list $rec $new
}

# The rivals' times in a record: name → s.
proc ::racetrack::race::times {rec} {
    set out [dict create]
    if {[dict exists $rec rivals]} {
        dict for {who his} [dict get $rec rivals] { dict set out $who [dict get $his t] }
    }
    return $out
}

package provide racetrack::race 0.2.0
