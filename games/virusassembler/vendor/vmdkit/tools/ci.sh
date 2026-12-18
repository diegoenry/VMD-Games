#!/bin/sh
# A project's tests in a clean Linux, on this computer (decision 0010,
# criterion 6): the kit's, or a plugin's (its copy of the kit brings this
# tool). They ran on GitLab for every push until the user's compute credits
# there were spent (2026-11-07: "we'll have to do the CI locally"); since
# 2026-11-08 in Apple's container only (the user: "from now on we'll only
# use Apple container for CI"; colima and docker before).
# The project's committed tree (git HEAD) is cloned to
# <project>/tests/out/ci/<stamp>/tree, mounted read-only in a Debian
# container (Apple's `container`; its services started for the run and
# stopped after when they were not running) and copied inside; the job
# beside this tool (ci_job.sh) runs its T0 in Debian's Tcl 8.6 and 9 there,
# so nothing here changes. The report comes back through a second mount.
# Run it before every push and every release (decision 0002). Its report:
# <project>/tests/out/ci/<stamp>/. Exit 0 when the job passed.
#
#   sh tools/ci.sh                     the kit at HEAD
#   sh vendor/vmdkit/tools/ci.sh       in a plugin: the plugin at HEAD
#   sh tools/ci.sh PROJECT             PROJECT's folder (a git folder)
#   CI_IMAGE=debian:trixie-slim CI_DNS=192.168.0.1 sh tools/ci.sh
#
# The image stays in container's store for the next run
# (`container image rm debian:trixie-slim` removes it).

TOOLS=$(cd "$(dirname "$0")" && pwd) || exit 2
KIT=$(dirname "$TOOLS")
if [ $# -gt 0 ]; then
    PROJECT=$(cd "$1" 2> /dev/null && pwd) || { echo "ci: there is no folder $1"; exit 2; }
elif [ "$(basename "$KIT")" = vmdkit ] && [ "$(basename "$(dirname "$KIT")")" = vendor ]; then
    PROJECT=$(dirname "$(dirname "$KIT")")
else
    PROJECT=$KIT
fi
[ -f "$PROJECT/tests/run.sh" ] || { echo "ci: $PROJECT has no tests/run.sh"; exit 2; }
git -C "$PROJECT" rev-parse --git-dir > /dev/null 2>&1 || { echo "ci: $PROJECT is not a git folder (what is committed is what is tested)"; exit 2; }
IMAGE=${CI_IMAGE:-debian:trixie-slim}
command -v container > /dev/null 2>&1 || { echo "ci: Apple's container is not here (https://github.com/apple/container; brew install container)"; exit 2; }
started=""
if ! container system status > /dev/null 2>&1; then
    echo "ci: starting container's services (they are stopped again after)"
    container system start --enable-kernel-install > /dev/null 2>&1 || { echo "ci: container's services did not start"; exit 2; }
    started=1
fi
stop_services() { if [ -n "$started" ]; then container system stop > /dev/null 2>&1; fi; }
stamp=$(date +%Y%m%d-%H%M%S)-$$
dir="$PROJECT/tests/out/ci/$stamp"
mkdir -p "$dir/out"
# (a clone, not the working folder: what is committed is what is tested)
if ! git clone -q "$PROJECT" "$dir/tree"; then stop_services; echo "ci: git clone failed"; exit 2; fi
echo "ci: $(basename "$PROJECT") $(git -C "$dir/tree" log --oneline -1) in $IMAGE (Apple's container)"
# Names are looked up by this computer's own DNS server (container's own
# forwarder at its network's gateway did not answer on 2026-11-08); CI_DNS
# names another. One on this computer itself (127.x, ::1) cannot be reached
# from the container: then container's default.
dns=${CI_DNS:-$(scutil --dns 2> /dev/null | awk '/nameserver\[0\]/ { print $3; exit }')}
[ -n "$dns" ] || dns=$(awk '/^nameserver/ { print $2; exit }' /etc/resolv.conf 2> /dev/null)
case "$dns" in 127.*|::1|"") set -- ;; *) set -- --dns "$dns" ;; esac
container run --rm --cpus 4 --memory 4G "$@" \
    --mount "type=bind,source=$dir/tree,target=/src,readonly" \
    --mount "type=bind,source=$TOOLS,target=/ci,readonly" \
    --mount "type=bind,source=$dir/out,target=/out" \
    "$IMAGE" sh -c 'cp -a /src /work && sh /ci/ci_job.sh; s=$?; cp /work/run.txt /out/run.txt 2> /dev/null; exit $s' \
    > "$dir/job.txt" 2>&1
code=$?
[ -f "$dir/out/run.txt" ] && cp "$dir/out/run.txt" "$dir/run.txt"
stop_services
grep -v -E '^(debconf|\[[0-9]+/[0-9]+\])' "$dir/job.txt" | tail -3
echo "ci: exit $code; the report in $dir"
exit "$code"
