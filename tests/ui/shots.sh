#!/usr/bin/env bash
# Screenshots of every menu screen at 1280x720, 1920x1080 and 2560x1440, on a
# machine with no screen. Same method as core's tools/record.sh: the game
# renders with its own renderer (Forward+, Vulkan) on the Mesa lavapipe CPU
# driver into a private virtual X server (Xvfb). First time on a host, run
# core's tools/capture/setup.sh (it installs Xvfb and lavapipe under
# ~/.local/opt/ta-capture without root).
#
#   tests/ui/shots.sh OUT-DIR [WIDTHxHEIGHT ...]
#
# Writes OUT-DIR/<width>x<height>/<nn>-<screen>.png and checks every picture
# has the right size. Prints one line per size.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
die() { echo "shots: ERROR: $*" >&2; exit 1; }
[ $# -ge 1 ] || die "usage: tests/ui/shots.sh OUT-DIR [WIDTHxHEIGHT ...]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
shift
sizes=("$@")
[ ${#sizes[@]} -gt 0 ] || sizes=(1280x720 1920x1080 2560x1440)

godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
[ -x "$godot" ] || die "Godot not found (set GODOT)"
cap="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
  for x in "$cap"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || die "Xvfb is missing (run core's tools/capture/setup.sh)"
icd=""
for f in "$cap"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
  [ -r "$f" ] && { icd="$f"; break; }
done
[ -n "$icd" ] || die "the lavapipe Vulkan driver is missing (run core's tools/capture/setup.sh)"
command -v xauth >/dev/null || die "xauth is missing"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-shots.XXXXXX")"
xvfb_pid=""
cleanup() {
  [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  rm -rf "$tmp"
}
trap cleanup EXIT

(
  flock 9
  timeout 900 "$godot" --headless --path "$here" --import >"$tmp/import.log" 2>&1
) 9<"$here" || { tail -30 "$tmp/import.log" >&2; die "the Godot import failed"; }

for size in "${sizes[@]}"; do
  [[ "$size" =~ ^([0-9]+)x([0-9]+)$ ]] || die "a size looks like 1920x1080, got '$size'"
  w="${BASH_REMATCH[1]}" h="${BASH_REMATCH[2]}"
  dir="$out/$size"
  rm -rf "$dir"
  mkdir -p "$dir"
  cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  export XAUTHORITY="$tmp/xauth"
  : >"$XAUTHORITY"
  rm -f "$tmp/displayfd"
  mkfifo "$tmp/displayfd"
  "$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 "${w}x${h}x24" \
    3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
  xvfb_pid=$!
  display=""
  read -r -t 30 display <"$tmp/displayfd" || true
  [[ "$display" =~ ^[0-9]+$ ]] || { tail -20 "$tmp/xvfb.log" >&2; die "Xvfb did not start"; }
  xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
  set +e
  DISPLAY=":$display" WAYLAND_DISPLAY="" VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
    timeout -k 15 900 "$godot" --path "$here" --display-driver x11 --rendering-driver vulkan \
    --rendering-method forward_plus --resolution "${w}x${h}" --position 0,0 --fixed-fps 30 \
    --script res://tests/ui/shots.gd -- --out="$dir" >"$tmp/godot-$size.log" 2>&1
  code=$?
  set -e
  kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  xvfb_pid=""
  if [ "$code" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$tmp/godot-$size.log"; then
    grep -v '^\s*$' "$tmp/godot-$size.log" | tail -30 >&2
    die "Godot failed at $size (exit $code)"
  fi
  n=0
  for f in "$dir"/*.png; do
    got="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print("%dx%d" % struct.unpack(">II", d[16:24]))' "$f")"
    [ "$got" = "$size" ] || die "$f is $got, expected $size"
    n=$((n + 1))
  done
  [ "$n" -ge 14 ] || die "only $n screenshots at $size"
  echo "shots: $size: $n screenshots in $dir"
done
