#!/usr/bin/env bash
# Scripted captures of the first-person hands (tools/capture/hands_motion.gd):
# one short 1280x720 H.264 video and one per-frame trace for each scenario
# (running at three speeds, take-off, long leap, double jump, landing, slide,
# wall kick, ledge, every power, a throw, death, coins, a pickup), on a
# machine with no screen. The game renders with its own renderer (Forward+,
# Vulkan) on the Mesa lavapipe CPU driver into a private virtual X server, and
# Godot's Movie Maker writes one frame per 1/30 s (or 1/60 s) of game time,
# however slow the rendering is, as tools/record.sh does. First time on a
# host: tools/capture/setup.sh.
#
#   tools/capture/hands-motion.sh OUT-DIR [--fps 30|60] [--project DIR] [--jobs N] [scenario ...]
#   tools/capture/hands-motion.sh .local/hands-motion/after/scenarios
#   tools/capture/hands-motion.sh /tmp/h60 --fps 60 run takeoff landing
#   tools/capture/hands-motion.sh /tmp/before --project /path/to/another/checkout/traffic-abuser
#
# No scenario: all of them. --project (or TA_CAPTURE_PROJECT) records another
# checkout's game with this checkout's capture script, so two builds are filmed
# by the same script: join them with tools/capture/hands-side-by-side.sh.
# Writes OUT-DIR/<scenario>.mp4 and OUT-DIR/<scenario>.json (the trace: see the
# script's header). The captures are SCRIPTED and each picture says so.
#
# Environment (all optional): GODOT, TA_CAPTURE_HOME, TA_CAPTURE_PROJECT,
# TA_CAPTURE_TIMEOUT (wall-clock seconds per scenario, default 1500).
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
script="$here/tools/capture/hands_motion.gd"
die() { echo "hands-motion: ERROR: $*" >&2; exit 1; }
say() { echo "hands-motion: $*" >&2; }
[ $# -ge 1 ] || die "usage: tools/capture/hands-motion.sh OUT-DIR [--fps 30|60] [--project DIR] [--jobs N] [scenario ...]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
shift
fps=30
jobs=3
project="${TA_CAPTURE_PROJECT:-$here}"
scenarios=()
while [ $# -gt 0 ]; do
  case "$1" in
    --fps) fps="$2"; shift 2 ;;
    --fps=*) fps="${1#*=}"; shift ;;
    --project) project="$2"; shift 2 ;;
    --project=*) project="${1#*=}"; shift ;;
    --jobs) jobs="$2"; shift 2 ;;
    --jobs=*) jobs="${1#*=}"; shift ;;
    --*) die "unknown option $1" ;;
    *) scenarios+=("$1"); shift ;;
  esac
done
case "$fps" in 30|60) ;; *) die "--fps is 30 or 60" ;; esac
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || die "--jobs is a positive number"
project="$(cd "$project" && pwd)"
[ -f "$project/project.godot" ] || die "no Godot project at $project"

godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
[ -x "$godot" ] || die "Godot not found (set GODOT)"
cap="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
  for x in "$cap"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || die "Xvfb is missing (run tools/capture/setup.sh)"
icd=""
for f in "$cap"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
  [ -r "$f" ] && { icd="$f"; break; }
done
[ -n "$icd" ] || die "the lavapipe Vulkan driver is missing (run tools/capture/setup.sh)"
for tool in xauth ffmpeg ffprobe python3; do
  command -v "$tool" >/dev/null || die "$tool is missing"
done
limit="${TA_CAPTURE_TIMEOUT:-1500}"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-hands-motion.XXXXXX")"
cleanup() {
  local code=$?
  trap - EXIT INT TERM HUP
  # shellcheck disable=SC2046 # the pids are words
  kill $(jobs -p) 2>/dev/null || true
  [ -f "$tmp/xvfb.pids" ] && xargs -r kill <"$tmp/xvfb.pids" 2>/dev/null || true
  wait 2>/dev/null || true
  rm -rf "$tmp"
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

# Import (fast when up to date), serialised per project.
(
  flock 9
  timeout 1800 "$godot" --headless --path "$project" --import >"$tmp/import.log" 2>&1
) 9<"$project" || { tail -30 "$tmp/import.log" >&2; die "the Godot import failed (log above)"; }

if [ ${#scenarios[@]} -eq 0 ]; then
  list="$("$godot" --headless --path "$project" --script "$script" -- --list 2>/dev/null | sed -n 's/^HANDS_SCENARIOS //p')"
  [ -n "$list" ] || die "the capture script did not list its scenarios (does it load in $project?)"
  read -r -a scenarios <<<"$list"
fi

# one <scenario>: its own X server, one Godot run, then the cut and the encode.
one() {
  local s="$1" dir="$tmp/$1"
  mkdir -p "$dir"
  local cookie display=""
  cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  export XAUTHORITY="$dir/xauth"
  : >"$XAUTHORITY"
  mkfifo "$dir/displayfd"
  "$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 1280x720x24 \
    3>"$dir/displayfd" >"$dir/xvfb.log" 2>&1 &
  local xpid=$!
  echo "$xpid" >>"$tmp/xvfb.pids"
  read -r -t 30 display <"$dir/displayfd" || true
  [[ "$display" =~ ^[0-9]+$ ]] || { tail -20 "$dir/xvfb.log" >&2; echo "FAILED $s: Xvfb did not start" >"$dir/result"; return 1; }
  xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
  local code=0
  DISPLAY=":$display" WAYLAND_DISPLAY="" VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
    timeout -k 15 "$limit" "$godot" --path "$project" --display-driver x11 \
    --rendering-driver vulkan --rendering-method forward_plus --resolution 1280x720 --position 0,0 \
    --fixed-fps "$fps" --write-movie "$dir/movie.avi" --script "$script" -- \
    --scenario="$s" --out="$dir" --fps="$fps" >"$dir/godot.log" 2>&1 || code=$?
  kill "$xpid" 2>/dev/null && wait "$xpid" 2>/dev/null
  if [ "$code" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$dir/godot.log" || [ ! -s "$dir/$s.json" ] || [ ! -s "$dir/movie.avi" ]; then
    { echo "---- $s (exit $code)"; grep -v '^\s*$' "$dir/godot.log" | tail -25; } >"$dir/fail.log"
    echo "FAILED $s" >"$dir/result"
    return 1
  fi
  local lead frames
  lead="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['lead_frames'])" "$dir/$s.json")"
  frames="$(python3 -c "import json,sys; print(json.load(open(sys.argv[1]))['frames'])" "$dir/$s.json")"
  if ! ffmpeg -nostdin -v error -y -i "$dir/movie.avi" -an \
    -vf "trim=start_frame=${lead},setpts=PTS-STARTPTS" -frames:v "$frames" \
    -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r "$fps" -movflags +faststart "$dir/$s.mp4" 2>"$dir/ffmpeg.log"; then
    { echo "---- $s (ffmpeg)"; tail -10 "$dir/ffmpeg.log"; } >"$dir/fail.log"
    echo "FAILED $s" >"$dir/result"
    return 1
  fi
  mv -f "$dir/$s.mp4" "$out/$s.mp4"
  mv -f "$dir/$s.json" "$out/$s.json"
  rm -f "$dir/movie.avi"
  echo "ok $s: $frames frames at $fps fps ($(grep -m1 -E '^(Vulkan|OpenGL)' "$dir/godot.log" | cut -c1-40))" >"$dir/result"
}

say "project $project, $fps fps, ${#scenarios[@]} scenario(s), $jobs at a time"
for s in "${scenarios[@]}"; do
  while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do wait -n || true; done
  one "$s" &
done
wait || true
status=0
for s in "${scenarios[@]}"; do
  if [ -f "$tmp/$s/result" ]; then cat "$tmp/$s/result"; else echo "FAILED $s (no result)"; fi
  if [ -f "$tmp/$s/fail.log" ]; then cat "$tmp/$s/fail.log" >&2; status=1; fi
  grep -q '^ok ' "$tmp/$s/result" 2>/dev/null || status=1
done
exit $status
