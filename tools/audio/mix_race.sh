#!/usr/bin/env bash
# Runs tools/audio/mix_race.gd the way that shows the engine's mixer race
# (see src/audio/mix_guard.gd): the main thread alone on one core, every
# other thread of the game (the audio driver's among them) on a second core
# shared with three busy loops, so a mix is pushed off its core for many
# frames at a time. Linux only. Not part of the test suite: whether the crash
# comes in a given run is up to the scheduler.
#
#   tools/audio/mix_race.sh <guard 0|1> [seconds=120] [players=600] [cores=4,5]
#
# Prints one line: the guard, the exit code (134 or 139 is the crash), the
# seconds it ran and the crash line or the MIX_RACE result. The busy loops
# end with the run.
#
# Measured 2026-12-07 on the development host (Godot 4.7.2, 100 to 240 s a
# run): without the guard 8 of 11 runs crashed, the first after 24 s; with it
# 9 of 9 ran to the end.
set -uo pipefail
guard="${1:?usage: mix_race.sh <guard 0|1> [seconds] [players] [cores a,b]}"
secs="${2:-120}"; players="${3:-600}"; cores="${4:-4,5}"
main_core="${cores%,*}"; side_core="${cores#*,}"
here="$(cd "$(dirname "$0")/../.." && pwd)"
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
log="$(mktemp "${TMPDIR:-/tmp}/mix-race.XXXXXX.log")"
pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; wait 2>/dev/null; }
trap cleanup EXIT
nap() { read -r -t "$1" <> <(:) || true; }
for _ in 1 2 3; do taskset -c "$side_core" timeout "$((secs + 60))" sh -c 'while :; do :; done' & pids+=($!); done
began=$SECONDS
taskset -c "$cores" timeout "$((secs + 40))" "$godot" --headless --fixed-fps 120 --path "$here" \
  --script res://tools/audio/mix_race.gd -- --seconds="$secs" --players="$players" --guard="$guard" >"$log" 2>&1 &
game=$!
# timeout is the parent; the game is its child. Pin the game's threads once they exist.
child=""
for _ in $(seq 1 100); do
  child="$(pgrep -P "$game" | head -1)"
  [ -n "$child" ] && [ "$(ls "/proc/$child/task" 2>/dev/null | wc -l)" -ge 4 ] && break
  nap 0.1
done
if [ -n "$child" ]; then
  for t in /proc/"$child"/task/*; do
    tid="${t##*/}"
    if [ "$tid" = "$child" ]; then taskset -pc "$main_core" "$tid" >/dev/null 2>&1; else taskset -pc "$side_core" "$tid" >/dev/null 2>&1; fi
  done
fi
wait "$game" 2>/dev/null; code=$?
what="$(grep -m1 -E 'handle_crash|corrupted|double free|MIX_RACE' "$log" | cut -c1-160)"
echo "guard=$guard seconds=$secs players=$players exit=$code ran=$((SECONDS - began))s ${what:-no result line} (log: $log)"
