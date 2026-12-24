#!/usr/bin/env bash
# CI build 151: `simctl shutdown` ignored SIGKILL, bounded() then waited for it without a limit, and the part was
# cancelled after 83 silent minutes. The function is taken from the workflow itself.
set -uo pipefail
cd "$(dirname "$0")/.."
# CI build 156: sed on macOS refuses `1i text` and `$a text` in one line, which GNU sed accepts, so only the Mac failed.
one_line="sed .*['\"]([0-9]+|\\$|/[^/]*/)[iac] *[^\\\\ ]"
if grep -nE "$one_line" Tests/*.sh; then echo "FAIL: this sed works only with GNU sed; print the line with echo"; exit 1; fi
echo "PASS: no sed command that only GNU sed understands"
body=$(tr -d '\r' < .github/workflows/simulator.yml | awk '/^          bounded\(\) \{/{on=1} on{sub(/^          /,""); print} on&&/^\}/{exit}')
[ -n "$body" ] || { echo "FAIL: bounded() is not in simulator.yml"; exit 1; }
eval "$body"
PART=test
sleep() { command sleep 0.05; }   # the waits of bounded() itself, shortened
fail() { echo "FAIL: $1"; exit 1; }
bounded 20 true || fail "a command that succeeds"
bounded 20 bash -c 'exit 3'; [ $? -eq 3 ] || fail "the exit code of the command is kept"
echo "PASS: a finished command keeps its exit code"
bounded 10 bash -c 'exec sleep 30' > /dev/null; [ $? -ne 0 ] || fail "a stopped command must not look successful"
echo "PASS: a slow command is stopped and reported as failed"
# A process that SIGKILL does not end: kill -KILL does nothing here.
kill() { [ "$1" = "-KILL" ] && { stuck="$2"; return 0; }; command kill "$@"; }
began=$SECONDS
bounded 10 bash -c 'exec sleep 8' > /dev/null; status=$?
took=$((SECONDS - began)); command kill -KILL "$stuck" 2>/dev/null
[ "$status" -ne 0 ] || fail "a stuck command must not look successful"
[ "$took" -lt 6 ] || fail "bounded() waited $took s for a command that cannot be stopped"
echo "PASS: a command that cannot be stopped does not hold the part"

# The same for xcodebuild itself in run_tests(): neither the interrupt nor SIGKILL ends it.
body=$(tr -d '\r' < .github/workflows/simulator.yml | awk '/^          run_tests\(\) \{/{on=1} on{sub(/^          /,""); print} on&&/^\}/{exit}')
[ -n "$body" ] || fail "run_tests() is not in simulator.yml"
eval "$body"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
TEST_PLAN=plan; SIM_DEVICE=device; deadline=$(( $(date +%s) + 3600 )); stall=1
sample_app() { return 1; }
xcodebuild() { echo ran; return 5; }
stall=60; run_tests "$tmp/a.xcresult" "$tmp/a.log" 10 > /dev/null 2>&1; [ $? -eq 5 ] || fail "run_tests keeps the exit code of xcodebuild"
[ ! -e "$tmp/a.log.stopped" ] || fail "a finished run is not marked as stopped"
echo "PASS: run_tests keeps the exit code of xcodebuild"
kill() { case "$1" in -KILL|-INT) return 0;; esac; command kill "$@"; }
xcodebuild() { command sleep 14; }
stall=1; began=$SECONDS
run_tests "$tmp/b.xcresult" "$tmp/b.log" 10 > /dev/null 2>&1; status=$?
took=$((SECONDS - began))
[ "$status" -ne 0 ] || fail "a stuck xcodebuild must not look successful"
[ -s "$tmp/b.log.stopped" ] || fail "the reason is kept for the report"
[ "$took" -lt 11 ] || fail "run_tests() waited $took s for an xcodebuild that cannot be stopped"
echo "PASS: an xcodebuild that cannot be stopped does not hold the part"
