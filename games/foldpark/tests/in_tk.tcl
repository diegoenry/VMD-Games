# Runs one window suite (tests/t2) in tclsh with Tk: tclsh8.6 tests/in_tk.tcl,
# with PLUGIN_ROOT the plugin's folder and PLUGIN_TEST the suite's file. A
# tclsh that loaded Tk does not end with its script (it waits in Tk's event
# loop): this ends it, whatever happens, and an error fails the verdict.

package require Tk
wm withdraw .
set code [catch {source -encoding utf-8 $::env(PLUGIN_TEST)} err]
if {$code} {
    puts "FAIL [file tail $::env(PLUGIN_TEST)]: $err"
    puts $::errorInfo
    # (stdout may be lost once Tk is loaded on macOS: the log has it)
    if {[info exists ::env(VMDKIT_TESTLOG)] && $::env(VMDKIT_TESTLOG) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_TESTLOG) a]
            fconfigure $ch -encoding utf-8
            puts $ch "FAIL [file tail $::env(PLUGIN_TEST)]: $err\n$::errorInfo"
            close $ch
        }
    }
    if {[info exists ::env(VMDKIT_VERDICT)] && $::env(VMDKIT_VERDICT) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_VERDICT) w]
            fconfigure $ch -encoding utf-8
            puts $ch "RESULT suite=[file rootname [file tail $::env(PLUGIN_TEST)]] pass=0 fail=1 skip=0 (the suite raised an error: [string range [string map {"\n" " "} $err] 0 200])"
            close $ch
        }
    }
}
exit $code
