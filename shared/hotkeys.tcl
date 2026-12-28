# vmdgames::hotkeys — the keys of VMD's 3D window, taken for a game and given back
# after it. What was taken is returned to the game, which keeps it. Two games may
# hold the keys at once and end in any order: so that a game ended never keeps a
# key, this keeps, for each key, the games holding it in the order they took it
# (Holders), and one that ends hands what it had to the one that took the key from
# it.
#
# VMD runs a command for a key pressed in its 3D window (user add key), and
# never says when the key is let go. So a key pressed there does one thing: it
# is handed to the game. VMD has a command for each letter, arrow and Escape from
# the start, so what is taken can be given back. The description of a key is not
# touched (user add key's last argument writes it over the command). The space bar
# cannot be taken: VMD keeps its command under an empty name, where a press never
# finds it, and it could not be given back.

package require Tcl 8.6-

namespace eval ::vmdgames::hotkeys {
    # key → {{its command, the one before} …}, the first taken first
    variable Holders
    if {![info exists Holders]} { set Holders [dict create] }
}

# Is there a window to hand the keys to?
proc ::vmdgames::hotkeys::able {} { expr {[info commands ::winfo] ne ""} }

# Each of the keys runs command with the key's keysym. Returns key → {what it did, what it
# does now}, for put_back; a key VMD has no command for is left alone.
proc ::vmdgames::hotkeys::take {keys command} {
    variable Holders
    set was [Now]
    set kept [dict create]
    foreach key $keys {
        if {![dict exists $was $key]} continue
        dict set kept $key [list [dict get $was $key] "$command $key"]
        dict lappend Holders $key [list "$command $key" [dict get $was $key]]
        user add key $key "$command $key"
    }
    return $kept
}

# A key that was given another command meanwhile, by the user or a plugin, keeps it.
# A key another game took after this one is left to that game, which will give it
# what this one had.
proc ::vmdgames::hotkeys::put_back {kept} {
    variable Holders
    if {![dict size $kept]} { return "" }
    set now [Now]
    dict for {key pair} $kept {
        foreach {was ours} $pair break
        set list {}
        if {[dict exists $Holders $key]} { set list [dict get $Holders $key] }
        set i [lsearch -exact -index 0 $list $ours]
        if {$i >= 0} {
            set was [lindex $list $i 1]
            set list [lreplace $list $i $i]
            if {$i < [llength $list]} {
                # (the next one, if it took the key from this one, gives back what this
                # one had; one that took it from the user gives the user's back)
                if {[lindex $list $i 1] eq $ours} { lset list $i 1 $was }
                dict set Holders $key $list
                continue
            }
            dict set Holders $key $list
        }
        if {[dict exists $now $key] && [dict get $now $key] eq $ours} { user add key $key $was }
    }
    return ""
}

# A window and all that is in it.
proc ::vmdgames::hotkeys::below {top} {
    set out [list $top]
    foreach child [winfo children $top] { lappend out {*}[below $child] }
    return $out
}

# Every part of a window hears a bind tag ahead of its own, so that a key of the game is no
# key of a button; but leaves the parts named alone (an entry: typing there is not playing).
proc ::vmdgames::hotkeys::tagged {top tag {but {}}} {
    foreach part [below $top] {
        if {$part in $but} continue
        bindtags $part [linsert [bindtags $part] 0 $tag]
    }
}

# A game's own keeper of its keys, in a namespace of the game's that has KEYS: able, take
# command and put_back there take those keys once and give them back once. (Its Able: 1 or
# 0, said by tests, or "" to look for a window. Its Kept: what the keys did, "" while they
# are the user's.)
proc ::vmdgames::hotkeys::keeper {ns} {
    namespace eval $ns {
        variable Able ""
        variable Kept ""
        proc able {} {
            variable Able
            if {$Able ne ""} { return $Able }
            ::vmdgames::hotkeys::able
        }
        # Each key of the game runs command with the key's keysym.
        proc take {command} {
            variable KEYS
            variable Kept
            if {$Kept ne ""} return
            set Kept [::vmdgames::hotkeys::take $KEYS $command]
            return ""
        }
        proc put_back {} {
            variable Kept
            if {$Kept eq ""} return
            set was $Kept
            set Kept ""
            ::vmdgames::hotkeys::put_back $was
        }
    }
    return
}

# key → command, as VMD has them.
proc ::vmdgames::hotkeys::Now {} {
    set now [dict create]
    foreach k [user list keys] { dict set now [lindex $k 0] [lindex $k 1] }
    return $now
}

package provide vmdgames::hotkeys 0.1.0
