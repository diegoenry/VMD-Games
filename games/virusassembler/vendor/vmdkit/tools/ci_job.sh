#!/bin/sh
# The clean-Linux job (decision 0010, criterion 6), run by tools/ci.sh
# inside a Debian container, in /work: a copy of a project's committed tree
# (the kit, or a plugin; the plugin's copy of the kit brings this job).
# Debian's Tcl 8.6 and 9 installed; the project's T0 (TIERS=t0 sh
# tests/run.sh) run as a user, not root (root writes a read-only file:
# the kit's tests/t0/files.tcl), in a UTF-8 locale (suites are UTF-8: tclsh
# reads them in the locale's encoding). A suite skipped fails the job,
# unless for want of VMD or listed in the project's tests/ci_skips.txt (a
# line each: the suite, then why a clean Linux cannot run it all; # and
# blank lines skipped). The Debian packages a project's tests need beyond
# Tcl and git (Ghostscript for figures, say) are in its
# tests/ci_packages.txt (since 1.6.0): a name a line, # and blank lines
# skipped, each name checked as a Debian package's (lower-case letters,
# digits, + - .; two characters at least) before any is installed.
# Its report: /work/run.txt.
#
#   sh ci_job.sh --packages FOLDER   the packages FOLDER's tests ask for, a
#                                    line each, checked (exit 1 for a name
#                                    that is not a package's); nothing run

# The packages a project's tests/ci_packages.txt names, checked.
ci_packages() {
    f="$1/tests/ci_packages.txt"
    [ -f "$f" ] || return 0
    names=""
    lines=$(sed -e 's/#.*//' "$f" | awk 'NF')
    old_ifs=$IFS
    # (no pattern expanded anywhere here: "lib*" would be the folder's lib)
    set -f
    IFS='
'
    for line in $lines; do
        IFS=$old_ifs
        # shellcheck disable=SC2086
        set -- $line
        if [ $# -ne 1 ]; then
            echo "ci: tests/ci_packages.txt: one package a line, not \"$line\"" >&2
            set +f; return 1
        fi
        if ! printf '%s\n' "$1" | grep -q -E '^[a-z0-9][a-z0-9+.-]+$'; then
            echo "ci: tests/ci_packages.txt: \"$1\" is not the name of a Debian package" >&2
            set +f; return 1
        fi
        names="$names $1"
        IFS='
'
    done
    IFS=$old_ifs
    set +f
    for n in $names; do echo "$n"; done
}
if [ "${1:-}" = "--packages" ]; then
    ci_packages "${2:-.}"
    exit $?
fi

set -e
cd /work
export TIERS=t0 LANG=C.UTF-8 LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends tcl8.6 tcl9.0 git ca-certificates > /dev/null 2>&1
command -v tclsh8.6 > /dev/null
command -v tclsh9.0 > /dev/null
pk=$(ci_packages .) || exit 1
if [ -n "$pk" ]; then
    echo "ci: the project's packages:" $pk
    # shellcheck disable=SC2086
    apt-get install -y -qq --no-install-recommends $pk > /dev/null 2>&1 || { echo "ci: apt-get could not install:" $pk; exit 1; }
fi
id ci > /dev/null 2>&1 || useradd -m ci
chown -R ci:ci .
status=0
su ci -s /bin/sh -c 'sh tests/run.sh' > run.txt 2>&1 || status=$?
tail -3 run.txt
[ "$status" -eq 0 ] || exit "$status"
allowed=""
if [ -f tests/ci_skips.txt ]; then
    allowed=$(sed -e 's/#.*//' tests/ci_skips.txt | awk 'NF { print $1 }')
fi
# (one entry a line: "name.where(reason)" has a space in its reason)
sed -n 's/.*skipped:\(.*\))$/\1/p' run.txt | grep -o -E '[A-Za-z0-9_.]+(\([^)]*\))?' > skipped.txt || true
bad=""
while IFS= read -r entry; do
    case "$entry" in *"(no VMD)") continue ;; esac
    suite=${entry%%.*}
    ok=""
    for a in $allowed; do [ "$a" = "$suite" ] && ok=1; done
    [ -n "$ok" ] || bad="$bad $entry"
done < skipped.txt
if [ -n "$bad" ]; then
    echo "skipped here, and not for want of VMD nor in tests/ci_skips.txt:$bad"
    exit 1
fi
# (decision 0023) the compiled twins: every suite again with them on (the
# library built for Tcl 8.6 and 9), then the twins' suite built with
# AddressSanitizer and UndefinedBehaviorSanitizer (a read out of bounds or
# undefined arithmetic stops it). The kit's own job; a plugin's has no
# lib/native of its own.
if [ -f lib/native/core.c ] && command -v gcc > /dev/null; then
    if ! su ci -s /bin/sh -c 'NATIVE=on sh tests/run.sh' > run_native.txt 2>&1; then
        tail -20 run_native.txt
        echo "ci: with the compiled twins on, the suites failed"
        exit 1
    fi
    echo "ci: the twins on: $(tail -1 run_native.txt)"
    asan=$(gcc -print-file-name=libasan.so)
    for t in tclsh8.6 tclsh9.0; do
        # (every native suite: the loader's and each area's)
        for s in tests/t0/native*.tcl; do
            n=$(basename "$s" .tcl)
            if ! su ci -s /bin/sh -c "VMDKIT_NATIVE_FLAGS='-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -g' ASAN_OPTIONS=detect_leaks=0 LD_PRELOAD=$asan $t $s" > "native_asan_${n}_$t.txt" 2>&1; then
                tail -20 "native_asan_${n}_$t.txt"
                echo "ci: the compiled twins under the sanitizers failed in $t ($n)"
                exit 1
            fi
            echo "ci: the sanitizers, $t, $n: $(tail -1 "native_asan_${n}_$t.txt")"
        done
    done
fi
echo "ci: passed"
