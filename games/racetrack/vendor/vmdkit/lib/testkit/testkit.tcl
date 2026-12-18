# vmdkit::testkit — the test harness. A suite counts its checks and ends
# by writing a verdict: a RESULT line to stdout, to the log
# ($VMDKIT_TESTLOG) and to a verdict file ($VMDKIT_VERDICT, else
# <suite>.verdict in $VMDKIT_OUT or the current folder). A runner reads
# the verdict file, never the exit code: VMD exits 0 even when a script
# failed. A suite with no verdict file failed; so did one with fewer
# checks than it promised (done -min). docs/testing.md has the contract.
# Promise mode ($VMDKIT_PROMISE 1: an earlier release's suites run on the
# kit as it is now, decision 0010): checks of what the 1.0 promise does not
# cover (testkit outside) are skipped, an error is compared by its code, not
# its words, and done's minimum is not held.
# From the first VMDKit's testkit (itself after the template plugin's
# tests/common.tcl). This package writes to stdout: reporting is its job.

package require Tcl 8.6-

namespace eval ::vmdkit::testkit {
    variable suite ""
    variable pass 0
    variable fail 0
    variable skips {}
    variable started 0
    namespace export {[a-z]*}
    namespace ensemble create
}

# A line of the report: stdout, and the log when there is one (in a VMD
# window stdout is its console, and a pipe holds lines back).
proc ::vmdkit::testkit::_say {msg} {
    if {[info exists ::env(VMDKIT_TESTLOG)] && $::env(VMDKIT_TESTLOG) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_TESTLOG) a]
            fconfigure $ch -encoding utf-8
            puts $ch $msg
            close $ch
        }
    }
    puts $msg
    flush stdout
}

proc ::vmdkit::testkit::_short {v} {
    if {[string length $v] > 300} { return "[string range $v 0 299]… ([string length $v] characters)" }
    return $v
}

proc ::vmdkit::testkit::begin {name} {
    if {![regexp {^[A-Za-z0-9_.-]+$} $name]} {
        throw {VMDKIT TESTKIT USAGE} "vmdkit testkit begin: a suite's name is letters, digits, _ . and -, not \"$name\""
    }
    variable suite $name
    variable pass 0
    variable fail 0
    variable skips {}
    variable started [clock milliseconds]
    return
}

# A check that an expression, evaluated where the check is called, is true.
proc ::vmdkit::testkit::check {name cond} {
    variable pass; variable fail
    if {[catch {uplevel 1 [list expr $cond]} ok]} {
        incr fail; _say "FAIL $name: error: $ok"; return
    }
    if {[string is boolean -strict $ok] && $ok} { incr pass } else { incr fail; _say "FAIL $name" }
    return
}

# A check that a value is exactly the one expected (as text).
proc ::vmdkit::testkit::same {name got want} {
    variable pass; variable fail
    if {$got eq $want} { incr pass; return }
    incr fail
    _say "FAIL $name:\n    got  [_short $got]\n    want [_short $want]"
    return
}

# A check that a number is within tol of the one expected.
proc ::vmdkit::testkit::near {name value expected tol} {
    variable pass; variable fail
    if {[string is double -strict $value] && $value == $value && abs($value - $expected) <= $tol} {
        incr pass
    } else {
        incr fail; _say "FAIL $name: [_short $value], expected $expected ± $tol"
    }
    return
}

# A check that a script, run where the check is called, fails with a
# message matching pattern (string match) and, when given, an error code
# matching codepattern. In promise mode the message is not compared: its
# words may change from release to release, its code may not.
proc ::vmdkit::testkit::err {name script pattern {codepattern ""}} {
    variable pass; variable fail
    if {![catch {uplevel 1 $script} msg opts]} {
        incr fail; _say "FAIL $name: no error (the result: [_short $msg])"
    } elseif {![promise] && ![string match $pattern $msg]} {
        incr fail; _say "FAIL $name: the error \"[_short $msg]\" does not match \"$pattern\""
    } elseif {$codepattern ne "" && ![string match $codepattern [dict get $opts -errorcode]]} {
        incr fail; _say "FAIL $name: the error code \"[dict get $opts -errorcode]\" does not match \"$codepattern\""
    } else {
        incr pass
    }
    return
}

# Is this a promise run ($VMDKIT_PROMISE 1)? An earlier release's suites
# on the kit as it is now: what the 1.0 promise covers must still hold.
proc ::vmdkit::testkit::promise {} {
    expr {[info exists ::env(VMDKIT_PROMISE)] && [string is true -strict $::env(VMDKIT_PROMISE)]}
}

# Checks of what the 1.0 promise does not cover (decision 0010): a
# procedure whose name begins with _, a namespace's variables, the words of
# a message or of a text meant for people, how a window looks. Run where
# called, as any check; in a promise run not run, and said so (one skip:
# why). Returns "".
proc ::vmdkit::testkit::outside {why script} {
    if {[string trim $why] eq ""} { throw {VMDKIT TESTKIT USAGE} "vmdkit testkit outside: say why the checks are outside the promise" }
    if {[promise]} {
        skip "checks outside the promise" $why
        return
    }
    uplevel 1 $script
    return
}

# A check not made, and why: reported, and counted toward done's minimum.
proc ::vmdkit::testkit::skip {name reason} {
    variable skips
    lappend skips "$name ($reason)"
    _say "SKIP $name: $reason"
    return
}

proc ::vmdkit::testkit::note {msg} {
    _say "NOTE $msg"
    return
}

# The counts so far, for a test of the harness itself.
proc ::vmdkit::testkit::counts {} {
    variable pass; variable fail; variable skips
    return [dict create pass $pass fail $fail skip [llength $skips]]
}

# A suite's state, kept and put back: another suite (a node's test file)
# can then run inside one that is going on (vmdkit nodetest).
proc ::vmdkit::testkit::_save {} {
    variable suite; variable pass; variable fail; variable skips; variable started
    list $suite $pass $fail $skips $started
}
proc ::vmdkit::testkit::_restore {state} {
    variable suite; variable pass; variable fail; variable skips; variable started
    lassign $state suite pass fail skips started
    return
}

# The verdict: the RESULT line, in the report and in the verdict file.
proc ::vmdkit::testkit::done {args} {
    variable suite; variable pass; variable fail; variable skips; variable started
    set min 1
    foreach {opt value} $args {
        if {$opt ne "-min" || ![string is integer -strict $value]} {
            throw {VMDKIT TESTKIT USAGE} "vmdkit testkit done: the only option is -min n"
        }
        set min $value
    }
    if {[llength $args] % 2} { throw {VMDKIT TESTKIT USAGE} "vmdkit testkit done: the only option is -min n" }
    if {$suite eq ""} { throw {VMDKIT TESTKIT USAGE} "vmdkit testkit done: no suite; call begin first" }
    # (a named skip is reported, not hidden: it counts toward the minimum)
    set ran [expr {$pass + $fail + [llength $skips]}]
    # (in a promise run, checks outside the promise are left out: no minimum)
    if {$ran < $min && ![promise]} {
        incr fail
        _say "FAIL $suite: only $ran checks ran, expected at least $min"
    }
    set vmd none
    if {[llength [info commands ::vmdinfo]]} { catch {::vmdinfo version} vmd }
    set seconds [format %.2f [expr {([clock milliseconds] - $started) / 1000.0}]]
    set line "RESULT suite=$suite pass=$pass fail=$fail skip=[llength $skips] seconds=$seconds tcl=[info patchlevel] vmd=$vmd"
    if {[promise]} { append line " promise=1" }
    _say $line
    if {[info exists ::env(VMDKIT_VERDICT)] && $::env(VMDKIT_VERDICT) ne ""} {
        set file $::env(VMDKIT_VERDICT)
    } elseif {[info exists ::env(VMDKIT_OUT)] && $::env(VMDKIT_OUT) ne ""} {
        set file [file join $::env(VMDKIT_OUT) $suite.verdict]
    } else {
        set file $suite.verdict
    }
    set ch [open $file w]
    fconfigure $ch -encoding utf-8
    puts $ch $line
    foreach s $skips { puts $ch "skipped: $s" }
    close $ch
    return $line
}

package provide vmdkit::testkit 1.9.0
