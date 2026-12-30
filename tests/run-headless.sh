#!/usr/bin/env bash
# Headless checks for Traffic Abuser .
# Imports the project, then runs each test script; a test passes when it exits
# 0 and its TA_RESULT line reports no failures. Tests read the game state and
# count physics ticks; none of them waits on a clock.
#
#   GODOT=/path/to/godot tests/run-headless.sh [evidence-dir]
#   TA_STRESS=full tests/run-headless.sh      # the 20-minute never-inside run instead of the short one
#   TA_ONLY="feel tracks" tests/run-headless.sh   # only these suite lines
#   TA_SHARD=2/5 tests/run-headless.sh            # only shard 2 of 5 (tests/shard.py, weights.txt)
#   TA_LIST_ONLY=1 TA_SHARD=2/5 tests/run-headless.sh   # print the lines it would run, run nothing
# Each test's time is printed as a "TA_TIME <line> <seconds>" line and written
# to <evidence-dir>/timings.txt, for refreshing tests/weights.txt.
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
out="${1:-$here/build/test}"

tests="${TA_ONLY:-$(grep -v '^#' "$here/tests/suite.txt")}"
if [ -n "${TA_SHARD:-}" ]; then
  # shellcheck disable=SC2086 # the suite lines are words
  tests="$(python3 "$here/tests/shard.py" pick "$TA_SHARD" $tests)"
fi
if [ -n "${TA_LIST_ONLY:-}" ]; then
  for test in $tests; do echo "$test"; done
  exit 0
fi

mkdir -p "$out"
: >"$out/timings.txt"
cd "$here"

echo "== import"
timeout 900 "$godot" --headless --import >"$out/import.log" 2>&1 || { tail -40 "$out/import.log"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error|Failed to load" "$out/import.log"; then exit 1; fi

status=0
# run_test <script name>[@fps] [user args...]
# A suite line is a script under tests/ without ".gd" (a folder is fine:
# level/test_builder). "name@30" runs it drawing 30 frames a second instead of
# 120 (the physics rate stays 120 Hz).
run_test() {
  local label="$1"
  local name="${label%@*}"
  local fps=120
  if [ "$label" != "$name" ]; then fps="${label##*@}"; fi
  shift
  echo "== $label $*"
  mkdir -p "$(dirname "$out/$label.log")"
  local started=$SECONDS
  set +e
  timeout "${TA_TEST_TIMEOUT:-1500}" "$godot" --headless --fixed-fps "$fps" --script "res://tests/$name.gd" -- "$@" >"$out/$label.log" 2>&1
  local code=$?
  set -e
  echo "TA_TIME $label $((SECONDS - started))" | tee -a "$out/timings.txt"
  grep -E '^FAIL ' "$out/$label.log" || true
  local line
  line="$(grep '^TA_RESULT ' "$out/$label.log" | tail -1 || true)"
  echo "${line:-no result}"
  echo "${line#TA_RESULT }" >"$out/$label.result.json"
  if grep -E "SCRIPT ERROR|Parse Error" "$out/$label.log"; then code=1; fi
  if [ "$code" -ne 0 ] || [ -z "$line" ] || ! echo "$line" | grep -q '"failures":0'; then
    echo "FAILED: $label (exit $code)"
    tail -25 "$out/$label.log"
    status=1
  else
    echo "ok: $label ($(grep -c '^PASS ' "$out/$label.log") checks)"
  fi
}

echo "== tests: $(echo $tests)"
for test in $tests; do
  run_test "$test"
done
echo "== times (seconds)"
cat "$out/timings.txt"
exit $status
