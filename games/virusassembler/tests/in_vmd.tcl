# Runs one suite inside VMD: vmd -dispdev text -startup /dev/null -e tests/in_vmd.tcl, with
# PLUGIN_ROOT the plugin's folder and PLUGIN_TEST the suite's file. The
# suite writes its verdict; whatever happens, VMD quits at the end.

if {[catch {source -encoding utf-8 $::env(PLUGIN_TEST)} err]} {
    puts "FAIL [file tail $::env(PLUGIN_TEST)]: $err"
    puts $::errorInfo
    # (VMD with a window may lose stdout: the log has it)
    if {[info exists ::env(VMDKIT_TESTLOG)] && $::env(VMDKIT_TESTLOG) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_TESTLOG) a]
            fconfigure $ch -encoding utf-8
            puts $ch "FAIL [file tail $::env(PLUGIN_TEST)]: $err\n$::errorInfo"
            close $ch
        }
    }
    # (an error fails the run, even one after the suite wrote its verdict)
    if {[info exists ::env(VMDKIT_VERDICT)] && $::env(VMDKIT_VERDICT) ne ""} {
        catch {
            set ch [open $::env(VMDKIT_VERDICT) w]
            fconfigure $ch -encoding utf-8
            puts $ch "RESULT suite=[file rootname [file tail $::env(PLUGIN_TEST)]] pass=0 fail=1 skip=0 (the suite raised an error: [string range [string map {"\n" " "} $err] 0 200])"
            close $ch
        }
    }
}
quit
