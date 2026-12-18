# vmdkit::job — work in the background, without update (trap T-TK4): a
# command run in a coroutine that starts from the event loop (after 0),
# says how far it is, stops when asked, and gives the event loop its turn
# every slice ms at its ticks (vmdkit job tick, a progress command of the
# kit's kind), so that VMD's window and the plugin's stay usable. A stop is
# a host's (a plugin's name, "" for scripts): vmdkit job stop stops that
# host's jobs, and the nodes it runs (vmdkit node stop asks the same). The
# command's result or error goes to -done; an error with no -done is
# logged, never lost (VMD has no background error handler). Code run in a
# job is its host's: vmdkit vmd host gives it. From VMDFlow's run (lib/
# run.tcl: _job, _tick) and DihedralView's analysis (whose progress called
# update). docs/modules/job.md describes the commands.

package require Tcl 8.6-
package require vmdkit 1.9

namespace eval ::vmdkit::job {
    # token -> {cmd host label slice progress done state started ended
    # last donec total result error code after cancel co}
    variable jobs {}
    variable n 0
    # a running job's coroutine -> its token
    variable cos {}
    # a stop asked, per host: host -> 1, until the host runs nothing (its
    # jobs, and its node runs: vmdkit node run counts in with _enter)
    variable stops {}
    # what each host runs now, per coroutine: {coroutine host} -> how many
    variable active {}
    # the jobs ended, oldest first, and how many are kept to be asked about
    variable ended {}
    variable keep 50
    # set when a job ends (await waits for it): token -> 1
    variable over
    array set over {}
    namespace export {[a-z]*}
    namespace ensemble create
}

# Start a job: cmd (a command prefix) is called with no more words, in a
# coroutine, once the event loop has its turn (the caller gets control
# back first). -host: whose job it is (a plugin's name; by default the
# host of the job this is called in, else ""); -label: its name in words;
# -progress: a command prefix called with (done, total) at its ticks, at
# most once a slice (an error it raises stops the job, as vmdkit tick has
# it); -done: a command prefix called with the job's status when it ends;
# -slice: how often, in ms, its ticks give the event loop its turn.
# Returns the job's token.
proc ::vmdkit::job::start {cmd args} {
    set call "vmdkit job start"
    variable jobs; variable n; variable cos
    set o [::vmdkit::opts JOB $call {-host "\0" -label "" -progress "" -done "" -slice 40} $args]
    if {![string is list $cmd] || ![llength $cmd]} { ::vmdkit::fail {JOB USAGE} $call "cmd is a command prefix" }
    foreach k {-progress -done} {
        if {![string is list [dict get $o $k]]} { ::vmdkit::fail {JOB USAGE} $call "$k is a command prefix" }
    }
    set slice [dict get $o -slice]
    if {![string is integer -strict $slice] || $slice < 0} { ::vmdkit::fail {JOB USAGE} $call "-slice is a whole number of ms, 0 or more, not \"$slice\"" }
    set h [dict get $o -host]
    if {$h eq "\0"} { set h [host] }
    _host_name $call $h
    set t job[incr n]
    set co ::vmdkit::job::co$n
    dict set jobs $t [dict create cmd $cmd host $h label [dict get $o -label] slice [expr {$slice + 0}] \
        progress [dict get $o -progress] done [dict get $o -done] state waiting started "" ended "" last 0 \
        donec "" total "" result "" error "" code "" after "" cancel 0 co $co]
    coroutine $co ::apply {{t} {
        yield
        ::vmdkit::job::_run $t
    }} $t
    trace add command $co delete [list ::vmdkit::job::_gone $t]
    dict set cos $co $t
    # (the host runs it from now, waiting too: a stop asked while it ran
    # nothing is forgotten now; one asked from now on keeps it from
    # beginning)
    _enter $h $co
    dict set jobs $t after [after 0 [list $co]]
    return $t
}

# The progress command of a job's work (the kit's kind: done, total): in a
# job, the job's progress said (at most once a slice, and when done reaches
# total), a stop asked seen ({VMDKIT JOB CANCEL}), and the event loop given
# its turn every slice ms. Outside a job, nothing. So `-progress {vmdkit
# job tick}` makes a long computation of the kit a job's.
proc ::vmdkit::job::tick {done total} {
    variable jobs
    set t [_mine]
    if {$t eq ""} return
    if {![string is double -strict $done] || ![string is double -strict $total]} {
        ::vmdkit::fail {JOB USAGE} "vmdkit job tick" "done and total are numbers, not \"$done\" and \"$total\""
    }
    dict set jobs $t donec $done
    dict set jobs $t total $total
    if {[_asked $t]} { throw {VMDKIT JOB CANCEL} "[_name $t]: stopped" }
    set j [dict get $jobs $t]
    set now [clock milliseconds]
    set due [expr {$now - [dict get $j last] >= [dict get $j slice]}]
    if {$due || $done >= $total} { ::vmdkit::tick [dict get $j progress] $done $total }
    if {$due} {
        _turn $t
        if {[_asked $t]} { throw {VMDKIT JOB CANCEL} "[_name $t]: stopped" }
    }
    return
}

# Stop a host's jobs, and the nodes it runs (vmdkit node run): each at its
# next tick. -host: by default the host of the job this is called in, else
# "" (the scripts': from a button, a plugin names itself). A stop asked
# while the host runs nothing is forgotten when it next begins something.
# Returns the host.
proc ::vmdkit::job::stop {args} {
    set call "vmdkit job stop"
    set o [::vmdkit::opts JOB $call {-host "\0"} $args]
    set h [dict get $o -host]
    if {$h eq "\0"} { set h [host] }
    _host_name $call $h
    _ask $h
    return $h
}

# Stop one job, at its next tick (a job not begun yet does not begin): 1
# when it was going on, 0 when it had ended.
proc ::vmdkit::job::cancel {token} {
    variable jobs
    _of "vmdkit job cancel" $token
    if {[dict get $jobs $token state] ni {waiting running}} { return 0 }
    dict set jobs $token cancel 1
    return 1
}

# Is a stop asked for a host (by default the host of the job this is
# called in, else "")? For code between its steps, where it ticks not.
proc ::vmdkit::job::stopping {args} {
    set call "vmdkit job stopping"
    variable stops
    set o [::vmdkit::opts JOB $call {-host "\0"} $args]
    set h [dict get $o -host]
    if {$h eq "\0"} { set h [host] }
    _host_name $call $h
    set t [_mine]
    if {$t ne "" && [_asked $t]} { return 1 }
    expr {[dict exists $stops $h]}
}

# The jobs not ended (waiting or running), oldest first: a host's, with
# -host; every host's without.
proc ::vmdkit::job::running {args} {
    set call "vmdkit job running"
    variable jobs
    set o [::vmdkit::opts JOB $call {-host "\0"} $args]
    set h [dict get $o -host]
    if {$h ne "\0"} { _host_name $call $h }
    set out {}
    dict for {t j} $jobs {
        if {[dict get $j state] ni {waiting running}} continue
        if {$h ne "\0" && [dict get $j host] ne $h} continue
        lappend out $t
    }
    return $out
}

# The host of the job running now (the code calling this is in it), else
# "". vmdkit vmd host gives it to code that names no host.
proc ::vmdkit::job::host {} {
    variable jobs
    set t [_mine]
    if {$t eq ""} { return "" }
    dict get $jobs $t host
}

# A job's status: {token host label state done total seconds result error
# code}; state waiting, running, done, failed, stopped (a stop asked: an
# error {VMDKIT … CANCEL}) or gone (its coroutine deleted before it ended).
# The last 50 jobs ended are kept to be asked about.
proc ::vmdkit::job::status {token} {
    variable jobs
    _of "vmdkit job status" $token
    set j [dict get $jobs $token]
    set secs ""
    if {[dict get $j started] ne ""} {
        set until [dict get $j ended]
        if {$until eq ""} { set until [clock milliseconds] }
        set secs [expr {($until - [dict get $j started]) / 1000.0}]
    }
    dict create token $token host [dict get $j host] label [dict get $j label] state [dict get $j state] \
        done [dict get $j donec] total [dict get $j total] seconds $secs result [dict get $j result] \
        error [dict get $j error] code [dict get $j code]
}

# Wait for a job to end, and give its result; its error, with its code,
# when it failed, was stopped or is gone. From a script or a test the event
# loop runs meanwhile (vwait, never update: T-TK4); from a job, the job
# gives the event loop its turn until then. -timeout: at most so many ms
# (0: no limit), then a STATE error (the job goes on).
proc ::vmdkit::job::await {token args} {
    set call "vmdkit job await"
    variable jobs; variable over
    _of $call $token
    set o [::vmdkit::opts JOB $call {-timeout 0} $args]
    set ms [dict get $o -timeout]
    if {![string is integer -strict $ms] || $ms < 0} { ::vmdkit::fail {JOB USAGE} $call "-timeout is a whole number of ms, 0 or more, not \"$ms\"" }
    if {[_mine] eq $token} { ::vmdkit::fail {JOB USAGE} $call "a job cannot wait for itself" }
    set end ""
    if {$ms > 0} { set end [expr {[clock milliseconds] + $ms}] }
    set co [info coroutine]
    while {[dict get $jobs $token state] in {waiting running}} {
        if {$end ne "" && [clock milliseconds] >= $end} {
            ::vmdkit::fail {JOB STATE} $call "[_name $token] is still [dict get $jobs $token state] after $ms ms"
        }
        if {$co ne ""} {
            after 1 [list $co]
            yield
            continue
        }
        set w ::vmdkit::job::over($token)
        set id ""
        if {$end ne ""} { set id [after [expr {max(1, $end - [clock milliseconds])}] [list set $w timeout]] }
        vwait $w
        if {$id ne ""} { after cancel $id }
        if {[info exists over($token)] && $over($token) eq "timeout"} { unset over($token) }
    }
    set j [dict get $jobs $token]
    if {[dict get $j state] eq "done"} { return [dict get $j result] }
    set code [dict get $j code]
    if {$code eq ""} { set code {VMDKIT JOB STATE} }
    return -code error -errorcode $code [dict get $j error]
}

#---------------------------------------------------------------------------
# Inside: a job's life
#---------------------------------------------------------------------------

proc ::vmdkit::job::_run {t} {
    variable jobs; variable cos
    set j [dict get $jobs $t]
    set co [dict get $j co]
    dict set jobs $t after ""
    # (stopped before it began: it does not begin)
    if {[_asked $t]} {
        _finish $t stopped "" "[_name $t]: stopped before it began" {VMDKIT JOB CANCEL}
        return
    }
    dict set jobs $t state running
    set now [clock milliseconds]
    dict set jobs $t started $now
    dict set jobs $t last $now
    set code [catch {{*}[dict get $j cmd]} res opts]
    if {$code == 0 || $code == 2} {
        # (a command that ends with return gives its value)
        _finish $t done $res "" ""
    } elseif {$code == 1} {
        set ec NONE
        if {[dict exists $opts -errorcode]} { set ec [dict get $opts -errorcode] }
        if {[lindex $ec 0] eq "VMDKIT" && [lindex $ec 2] eq "CANCEL"} {
            _finish $t stopped "" $res $ec
        } else {
            _finish $t failed "" $res $ec
        }
    } else {
        _finish $t failed "" "[_name $t]: its command ended with [dict get {3 break 4 continue} $code]" {VMDKIT JOB VALUE}
    }
}

# A job ended: its status kept, its -done called (its error logged when it
# has none), its waiters woken.
proc ::vmdkit::job::_finish {t state result err code} {
    variable jobs; variable cos; variable ended; variable keep; variable over
    set j [dict get $jobs $t]
    dict unset cos [dict get $j co]
    _leave [dict get $j host] [dict get $j co]
    dict set jobs $t state $state
    dict set jobs $t ended [clock milliseconds]
    dict set jobs $t result $result
    dict set jobs $t error $err
    dict set jobs $t code $code
    if {[dict get $j after] ne ""} { after cancel [dict get $j after]; dict set jobs $t after "" }
    lappend ended $t
    while {[llength $ended] > $keep} {
        set old [lindex $ended 0]
        set ended [lrange $ended 1 end]
        dict unset jobs $old
        unset -nocomplain over($old)
    }
    set done [dict get $j done]
    if {[llength $done]} {
        if {[catch {{*}$done [status $t]} e]} { ::vmdkit::log error "vmdkit job: the -done command of [_name $t] failed: $e" }
    } elseif {$state eq "failed"} {
        ::vmdkit::log error "vmdkit job: [_name $t] failed: $err"
    } elseif {$state eq "gone"} {
        ::vmdkit::log error "vmdkit job: $err"
    }
    set over($t) 1
}

# A job's coroutine deleted before it ended (a plugin reloaded mid-job):
# what it ran is let go, its -done told (state gone).
proc ::vmdkit::job::_gone {t args} {
    variable jobs
    if {![dict exists $jobs $t] || [dict get $jobs $t state] ni {waiting running}} return
    set co [dict get $jobs $t co]
    _co_gone $co
    _finish $t gone "" "[_name $t]: its coroutine was deleted before it ended" {VMDKIT JOB STATE}
}

# The event loop's turn, in a job: back after 1 ms (the events waiting run
# first: clicks, redraws, a Stop pressed).
proc ::vmdkit::job::_turn {t} {
    variable jobs
    set co [dict get $jobs $t co]
    dict set jobs $t after [after 1 [list $co]]
    yield
    if {[dict exists $jobs $t]} {
        dict set jobs $t after ""
        dict set jobs $t last [clock milliseconds]
    }
}

# The token of the job the code running now is in, else "".
proc ::vmdkit::job::_mine {} {
    variable cos
    set co [info coroutine]
    if {$co ne "" && [dict exists $cos $co]} { return [dict get $cos $co] }
    return ""
}
proc ::vmdkit::job::_asked {t} {
    variable jobs; variable stops
    expr {[dict get $jobs $t cancel] || [dict exists $stops [dict get $jobs $t host]]}
}
proc ::vmdkit::job::_name {t} {
    variable jobs
    set l [dict get $jobs $t label]
    if {$l eq ""} { return $t }
    return "$t ($l)"
}
proc ::vmdkit::job::_of {call t} {
    variable jobs
    if {![dict exists $jobs $t]} { ::vmdkit::fail {JOB USAGE} $call "there is no job $t (or it ended long ago: the last 50 are kept)" }
}
# A host's name checked: "" (scripts), or a letter then letters, digits,
# _ . - (as vmdkit vmd has it).
proc ::vmdkit::job::_host_name {call h} {
    if {$h ne "" && ![regexp {^[A-Za-z][A-Za-z0-9_.-]{0,63}$} $h]} {
        ::vmdkit::fail {JOB USAGE} $call "-host is a plugin's name (a letter, then letters, digits, _ . -), or \"\" for scripts, not \"$h\""
    }
    return $h
}

#---------------------------------------------------------------------------
# What a host runs, and its stop: shared with the node host (vmdkit node)
#---------------------------------------------------------------------------

# A stop asked for a host (vmdkit job stop, vmdkit node stop).
proc ::vmdkit::job::_ask {h} {
    variable stops
    dict set stops $h 1
}
# Is a stop asked for a host?
proc ::vmdkit::job::_asked_host {h} {
    variable stops
    dict exists $stops $h
}
# A host begins something in a coroutine (a job, a node run): a stop asked
# while it ran nothing is forgotten.
proc ::vmdkit::job::_enter {h co} {
    variable active; variable stops
    if {![_busy $h]} { dict unset stops $h }
    dict incr active [list $co $h]
}
# ... and ends it: when it runs nothing more, its stop is let go.
proc ::vmdkit::job::_leave {h co} {
    variable active; variable stops
    set k [list $co $h]
    if {[dict exists $active $k]} {
        dict incr active $k -1
        if {[dict get $active $k] <= 0} { dict unset active $k }
    }
    if {![_busy $h]} { dict unset stops $h }
}
# Does a host run something (a job, a node run), in any coroutine?
proc ::vmdkit::job::_busy {h} {
    variable active
    dict for {k n} $active {
        if {[lindex $k 1] eq $h && $n > 0} { return 1 }
    }
    return 0
}
# A coroutine deleted while paused: what it ran is let go.
proc ::vmdkit::job::_co_gone {co} {
    variable active; variable stops
    foreach k [dict keys $active] {
        if {[lindex $k 0] ne $co} continue
        dict unset active $k
        if {![_busy [lindex $k 1]]} { dict unset stops [lindex $k 1] }
    }
}
# A node's tick in a job (vmdkit node's api tick): the event loop's turn
# every slice ms; 1 when the job, or its host, is asked to stop.
proc ::vmdkit::job::_pause {} {
    variable jobs
    set t [_mine]
    if {$t eq ""} { return 0 }
    if {[_asked $t]} { return 1 }
    if {[clock milliseconds] - [dict get $jobs $t last] >= [dict get $jobs $t slice]} { _turn $t }
    _asked $t
}

package provide vmdkit::job 1.9.0
