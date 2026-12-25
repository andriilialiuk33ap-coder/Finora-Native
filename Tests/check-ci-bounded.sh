#!/usr/bin/env bash
# CI build 151: `simctl shutdown` ignored SIGKILL, bounded() then waited for it without a limit, and the part was
# cancelled after 83 silent minutes. The function is taken from the workflow itself.
set -uo pipefail
cd "$(dirname "$0")/.."
# CI build 156: sed on macOS refuses `1i text` and `$a text` in one line, which GNU sed accepts, so only the Mac failed.
one_line="sed .*['\"]([0-9]+|\\$|/[^/]*/)[iac] *[^\\\\ ]"
if grep -nE "$one_line" Tests/*.sh; then echo "FAIL: this sed works only with GNU sed; print the line with echo"; exit 1; fi
echo "PASS: no sed command that only GNU sed understands"
# CI build 157: `sed … | sed '/x/q'` leaves early, the first sed then fails with a broken pipe and pipefail ends the check.
if grep -nE "\\| *(sed ['\"][^'\"]*/q['\"]|head )" $(grep -l pipefail Tests/*.sh | grep -v check-ci-bounded); then echo "FAIL: the reader of this pipe leaves early; let one sed do both"; exit 1; fi
echo "PASS: no pipe whose reader leaves before the end"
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

# CI builds 150-159: the first tests after a boot ran out of time, because the simulator was still busy with its own start.
body=$(tr -d '\r' < .github/workflows/simulator.yml | awk '/^          settle\(\) \{/{on=1} on{sub(/^          /,""); print} on&&/^\}/{exit}')
[ -n "$body" ] || fail "settle() is not in simulator.yml"
eval "$body"
looks=$(mktemp)
top() { echo look >> "$looks"; echo "CPU usage: 1.0% user, 1.0% sys, 98.0% idle"; if [ "$(grep -c look "$looks")" -lt "$free_from" ]; then echo "CPU usage: 70.5% user, 20.0% sys, 9.5% idle"; else echo "CPU usage: 9.0% user, 9.5% sys, 81.5% idle"; fi; }
free_from=4; settle 600 > /dev/null || fail "settle never fails the part"
[ "$(grep -c look "$looks")" -eq 5 ] || fail "settle waits until the machine is free twice in a row"
: > "$looks"; free_from=1000; out=$(settle 60) || fail "a busy machine must not stop the tests"
case "$out" in *"still busy"*) ;; *) fail "a machine that stays busy is named";; esac
case "$out" in *"Busiest: "*"idle"*) ;; *) fail "what keeps the machine busy is named";; esac
top() { return 1; }; settle 600 > /dev/null || fail "an unreadable load must not stop the tests"
unset -f top; rm -f "$looks"
[ "$(tr -d '\r' < .github/workflows/simulator.yml | grep -cE '^ +settle [0-9]+$')" -eq 2 ] || fail "both the first run and the retry wait for a free simulator"
echo "PASS: tests start on a simulator that has finished its own start"

# CI build 161: what kept the machines busy was Spotlight, the photo analysis and the system log, none of which the tests need.
body=$(tr -d '\r' < .github/workflows/simulator.yml | awk '/^          quiet_machine\(\) \{/{on=1} on{sub(/^          /,""); print} on&&/^\}/{exit}')
[ -n "$body" ] || fail "quiet_machine() is not in simulator.yml"
calls=$(mktemp)
( eval "$body"; bounded() { shift; echo "$*" >> "$calls"; return 1; }; SIM_DEVICE=device; quiet_machine > /dev/null ) || fail "a refused command must not stop the tests"
for want in "sudo -n mdutil -a -i off" "sudo -n launchctl unload -w /System/Library/LaunchDaemons/com.apple.diagnosticd.plist" "simctl spawn device killall diagnosticd" "simctl spawn device launchctl disable system/com.apple.mediaanalysisd"; do
  grep -qF -- "$want" "$calls" || fail "quiet_machine: missing $want"
done
rm -f "$calls"
[ "$(tr -d '\r' < .github/workflows/simulator.yml | grep -A1 -E '^ +quiet_machine$' | grep -cE '^ +settle [0-9]+$')" -eq 2 ] || fail "the machine is quieted before each wait for a free simulator"
echo "PASS: system programs the tests do not need are switched off before the tests and before the retry"

# CI build 160: a test gave the search field 5 s to disappear, while one look at the screen took up to 14 s, and failed twice.
short=$(tr -d '\r' < UITests/FinamiUITests.swift | grep -nE 'waitFor(Expectations|Existence|NonExistence)\(timeout: ([0-9]|1[0-4])(\.[0-9]+)?\)|(for|evaluatedWith): .*timeout: ([0-9]|1[0-4])(\.[0-9]+)?\)' | grep -v 'XCTAssertFalse')
[ -z "$short" ] || { echo "$short"; fail "a UI test waits less than 15 s, which is one look at the screen on a busy machine"; }
echo "PASS: UI tests wait long enough for a busy machine"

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

# The whole regression run: a failed check does not hide the ones after it, and the run still fails.
body=$(tr -d '\r' < Tests/run-regression.sh | sed -n -e '/^# BEGIN_KEEP_GOING/,/^# END_KEEP_GOING/p')
ending=$(tr -d '\r' < Tests/run-regression.sh | sed -n -e '/^# BEGIN_RESULT/,$p')
[ -n "$body" ] && [ -n "$ending" ] || fail "run-regression.sh stops at the first failed check"
printf 'echo "first reason"; exit 3\n' > "$tmp/bad.sh"; printf 'echo "second ran"\n' > "$tmp/good.sh"
run() { { echo 'set -euo pipefail'; echo "tmp='$tmp'"; echo "$body"; for f in "$@"; do echo "bash '$tmp/$f'"; done; echo "$ending"; } > "$tmp/all.sh"; command bash "$tmp/all.sh" 2>&1; }
out=$(run bad.sh good.sh); status=$?
[ "$status" -ne 0 ] || fail "a failed check must fail the run"
case "$out" in *"second ran"*"FAILED CHECK"*bad.sh*"first reason"*) ;; *) fail "the checks after a failed one run, and its last lines are repeated at the end";; esac
run good.sh good.sh > /dev/null || fail "a run without failures must pass"
echo "PASS: one failed check does not hide the others, and the run fails with its reason at the end"
