#!/bin/sh
# Run the games' tests and read their verdict files (never the exit codes:
# VMD's is 0 even when a script failed).
#
#   sh tests/run.sh             every game's suites in tclsh 8.6 and 9
#   VMD=/path/to/vmd sh tests/run.sh
#                               inside VMD (text mode) too
#   sh tests/run.sh racetrack   one game (racetrack, virusassembler, foldpark, kinesinrun,
#                               odyssey, druginvaders, kinesinquest;
#                               repo: the repository's own suites)
#   sh tests/run.sh racetrack hud car
#                               only these suites of it
#   TIERS=t0 sh tests/run.sh    the tiers named only (t0; t1 and t2 when
#                               there are such suites): the clean-Linux job
#                               (sh vendor/vmdkit/tools/ci.sh) runs t0
#
# tclsh comes from $TCLSH86 and $TCLSH9 (default tclsh8.6, tclsh9.0). The
# reports are in tests/out: <game>_<suite>.<where>.log and .verdict.

cd "$(dirname "$0")/.." || exit 2
ROOT=$(pwd)
# (a run started by another project's tests leaves its settings behind;
# one started from VMD, its Tcl 8.6 library paths, which a tclsh 9.1 reads
# and cannot start with: VMDKit's trap T-VMD30)
unset VMDKIT_ROOT VMDKIT_TEST VMDKIT_VERDICT VMDKIT_TESTLOG VMDKIT_OUT VMDKIT_HOME
unset TCL_LIBRARY TK_LIBRARY
TIERS=${TIERS:-t0 t1 t2}
TCLSH86=${TCLSH86:-tclsh8.6}
# the first Tcl 9 there is (tclsh9.0, 9.1, …), unless TCLSH9 names one
if [ -z "${TCLSH9:-}" ]; then
    TCLSH9=tclsh9.0
    for t in tclsh9.0 tclsh9.1 tclsh9.2 tclsh9.3 tclsh9; do
        if command -v "$t" >/dev/null 2>&1; then TCLSH9=$t; break; fi
    done
fi
OUT="$ROOT/tests/out"
mkdir -p "$OUT"
failed=0; ran=0; skipped=""
# the first word may name a game; the others are suites (one may have a game's name)
GAMES="repo racetrack virusassembler foldpark kinesinrun odyssey druginvaders kinesinquest"
if [ $# -gt 0 ] && { [ "$1" = repo ] || [ -d "games/$1" ]; }; then GAMES=$1; shift; fi
ONLY="$*"
# (a suite asked for that no game asked for has is a mistake, not a pass)
for w in $ONLY; do
    found=""
    for g in $GAMES; do
        if [ "$g" = repo ]; then d=tests; else d="games/$g/tests"; fi
        for t in t0 t1 t2; do if [ -f "$d/$t/$w.tcl" ]; then found=1; fi; done
    done
    if [ -z "$found" ]; then echo "RED: there is no game or suite $w"; exit 1; fi
done

wanted() {  # suite name: in the list given, or every suite when none is
    [ -z "$ONLY" ] && return 0
    for w in $ONLY; do [ "$w" = "$1" ] && return 0; done
    return 1
}

tier() {  # a tier asked for in $TIERS
    for w in $TIERS; do [ "$w" = "$1" ] && return 0; done
    return 1
}

fresh() {  # the verdict and logs an earlier run left for this run, emptied (nothing is deleted)
    for kind in verdict log vmdout; do : > "$OUT/$1.$kind"; done
}

verdict() {  # name
    ran=$((ran+1))
    if [ ! -s "$OUT/$1.verdict" ]; then
        echo "FAIL $1: no verdict (see tests/out/$1.log)"
        failed=$((failed+1))
        return
    fi
    line=$(head -1 "$OUT/$1.verdict")
    echo "$line  [$1]"
    if ! printf '%s\n' "$line" | grep -q ' fail=0 '; then
        failed=$((failed+1)); grep -h -A2 '^FAIL' "$OUT/$1.log"
    fi
    if ! printf '%s\n' "$line" | grep -q ' skip=0 '; then skipped="$skipped $1"; fi
}

in_tclsh() {  # suite file tag shell
    if command -v "$4" >/dev/null 2>&1; then
        fresh "$1.$3"
        VMDKIT_VERDICT="$OUT/$1.$3.verdict" "$4" "$2" > "$OUT/$1.$3.log" 2>&1
        status=$?
        # (an error after the verdict, which would leave a good verdict behind, fails it)
        if [ "$status" -ne 0 ] && [ -s "$OUT/$1.$3.verdict" ]; then
            echo "RESULT suite=$1 pass=0 fail=1 skip=0 (tclsh exited $status after the verdict)" > "$OUT/$1.$3.verdict"
        fi
        verdict "$1.$3"
    else
        skipped="$skipped $1.$3(no $4)"
    fi
}

in_tk() {  # suite file tag shell: a window suite in tclsh with Tk
    if command -v "$4" >/dev/null 2>&1; then
        fresh "$1.$3"
        # (the report goes to a log of its own: once Tk is loaded on macOS,
        # what tclsh writes to a stdout that is not a terminal is lost)
        PLUGIN_TEST="$ROOT/$2" VMDKIT_VERDICT="$OUT/$1.$3.verdict" VMDKIT_TESTLOG="$OUT/$1.$3.log" \
            "$4" tests/in_tk.tcl > "$OUT/$1.$3.vmdout" 2>&1
        verdict "$1.$3"
    else
        skipped="$skipped $1.$3(no $4)"
    fi
}

in_vmd() {  # suite file tag
    if [ -n "${VMD:-}" ]; then
        fresh "$1.$3"
        # (-startup /dev/null: not the user's ~/.vmdrc, which may load this plugin, or another with its copy of the kit, first)
        PLUGIN_TEST="$ROOT/$2" VMDKIT_VERDICT="$OUT/$1.$3.verdict" VMDKIT_TESTLOG="$OUT/$1.$3.log" "$VMD" -dispdev "${4:-text}" -startup /dev/null -e tests/in_vmd.tcl < /dev/null > "$OUT/$1.$3.vmdout" 2>&1
        verdict "$1.$3"
    else
        skipped="$skipped $1.$3(no VMD)"
    fi
}

for game in $GAMES; do
    if [ "$game" = repo ]; then D=tests; else D="games/$game/tests"; fi

    for t in "$D"/t0/*.tcl; do
        tier t0 || break
        [ -f "$t" ] || continue
        suite=$(basename "$t" .tcl)
        wanted "$suite" || continue
        in_tclsh "${game}_$suite" "$t" tcl86 "$TCLSH86"
        in_tclsh "${game}_$suite" "$t" tcl9 "$TCLSH9"
        in_vmd "${game}_$suite" "$t" vmd
    done

    # the suites that need VMD (t1): only inside VMD
    for t in "$D"/t1/*.tcl; do
        tier t1 || break
        [ -f "$t" ] || continue
        suite=$(basename "$t" .tcl)
        wanted "$suite" || continue
        in_vmd "${game}_$suite" "$t" t1
    done

    # the window suites (t2): in tclsh with Tk, and in VMD with a window
    # (windows open and close on the screen while they run)
    for t in "$D"/t2/*.tcl; do
        tier t2 || break
        [ -f "$t" ] || continue
        suite=$(basename "$t" .tcl)
        wanted "$suite" || continue
        # (a suite with a line "# VMD only" has nothing to do in tclsh)
        if ! grep -q '^# VMD only' "$t"; then
            in_tk "${game}_$suite" "$t" tk86 "$TCLSH86"
            in_tk "${game}_$suite" "$t" tk9 "$TCLSH9"
        fi
        in_vmd "${game}_$suite" "$t" t2 win
    done
done

if [ "$ran" -eq 0 ]; then echo "RED: no suite ran"; exit 1; fi
if [ "$failed" -ne 0 ]; then echo "RED: $failed of $ran runs failed"; exit 1; fi
if [ -n "$skipped" ]; then echo "GREEN, NOT COMPLETE ($ran runs; skipped:$skipped)"; else echo "ALL GREEN ($ran runs)"; fi
