#!/usr/bin/env bash
# CI build 151: `simctl shutdown` ignored SIGKILL, bounded() then waited for it without a limit, and the part was
# cancelled after 83 silent minutes. The function is taken from the workflow itself.
set -uo pipefail
cd "$(dirname "$0")/.."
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
