#!/usr/bin/env bash
# Still pictures looking BACK down the road while the level bot plays a level
# (tools/level/look_back.gd), on a private virtual display with the software
# Vulkan driver, as tools/record.sh does. Needs tools/capture/setup.sh once.
#   tools/level/look-back.sh <level.gd> <out-folder> [--at=12,16,20] [--seed=1] [--profile=safe]
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[ $# -ge 2 ] || { echo "usage: tools/level/look-back.sh <level.gd> <out-folder> [--at=..] [--seed=N] [--profile=safe|fast]" >&2; exit 2; }
level="$1"; out="$2"; shift 2
case "$level" in res://*) ;; *) level="res://${level#"$here"/}" ;; esac
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
home="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then for x in "$home"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done; fi
[ -n "$xvfb" ] || { echo "look-back: Xvfb is not installed (run tools/capture/setup.sh)" >&2; exit 1; }
icd=""
for f in "$home"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
  [ -r "$f" ] && { icd="$f"; break; }
done
[ -n "$icd" ] || { echo "look-back: the lavapipe Vulkan driver is missing (run tools/capture/setup.sh)" >&2; exit 1; }
mkdir -p "$out"; out="$(cd "$out" && pwd)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-look-back.XXXXXX")"
xvfb_pid=""
cleanup() { [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export XAUTHORITY="$tmp/xauth"; : >"$XAUTHORITY"
mkfifo "$tmp/displayfd"
"$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 1280x720x24 3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
xvfb_pid=$!
read -r -t 30 display <"$tmp/displayfd" || { cat "$tmp/xvfb.log" >&2; exit 1; }
xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
export DISPLAY=":$display"; unset WAYLAND_DISPLAY
VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" timeout -k 15 "${TA_LOOK_BACK_TIMEOUT:-1500}" "$godot" --path "$here" \
  --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus --resolution 1280x720 --fixed-fps 120 \
  --script res://tools/level/look_back.gd -- "$level" --out="$out" "$@" 2>&1 | grep -E "^LOOK_BACK|SCRIPT ERROR|Parse Error" || true
ls "$out"/back_*.png >/dev/null 2>&1 || { echo "look-back: no picture was written" >&2; exit 1; }
