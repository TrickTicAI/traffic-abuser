#!/usr/bin/env bash
# Screenshots of the HUD with every element on screen at once
# (tools/capture/hud_shots.gd), at every resolution the layout test checks and
# at UI scale 0.8, 1.0 and 1.3, over level 1-1 played by the runner bot
# (automated). Renders with the game's own renderer on lavapipe in a private
# Xvfb, like tools/record.sh (run tools/capture/setup.sh once per machine).
#
#   tools/capture/hud-shots.sh OUT-FOLDER [level.gd] [sizes] [scales]
#   tools/capture/hud-shots.sh .local/hud/shots
#   tools/capture/hud-shots.sh /tmp/s res://levels/w1/04_double_decker.gd "1280x720 2560x1080" "1.0"
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${1:?usage: hud-shots.sh OUT-FOLDER [level] [sizes] [scales]}"
level="${2:-res://levels/w1/01_clock_in.gd}"
sizes="${3:-1280x720 1920x1080 2560x1440 1680x1050 1920x1200 2560x1080 3440x1440 5120x1440}"
scales="${4:-0.8 1.0 1.3}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
  for x in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || { echo "hud-shots: Xvfb missing; run tools/capture/setup.sh" >&2; exit 1; }
icd=""
for f in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
  [ -r "$f" ] && { icd="$f"; break; }
done
[ -n "$icd" ] || { echo "hud-shots: lavapipe missing; run tools/capture/setup.sh" >&2; exit 1; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-hud-shots.XXXXXX")"
xvfb_pid=""
cleanup() { [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
"$godot" --headless --path "$here" --import >"$tmp/import.log" 2>&1 || true
cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export XAUTHORITY="$tmp/xauth"
: >"$XAUTHORITY"
mkfifo "$tmp/displayfd"
"$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 5120x1440x24 3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
xvfb_pid=$!
display=""
read -r -t 30 display <"$tmp/displayfd" || true
[[ "$display" =~ ^[0-9]+$ ]] || { cat "$tmp/xvfb.log" >&2; exit 1; }
xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
export DISPLAY=":$display"
unset WAYLAND_DISPLAY
status=0
scale_list="$(echo $scales | tr ' ' ',')"
for size in $sizes; do
  for s in "$scale_list"; do
    echo "hud-shots: $size at $s" >&2
    VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" timeout 900 "$godot" --path "$here" \
      --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
      --resolution "$size" --position 0,0 --script res://tools/capture/hud_shots.gd -- \
      --out="$out" --level="$level" --scale="$s" >"$tmp/godot.log" 2>&1 || { tail -20 "$tmp/godot.log" >&2; status=1; }
    grep -E "SCRIPT ERROR|Parse Error" "$tmp/godot.log" >&2 && status=1
    grep '^HUD_SHOT ' "$tmp/godot.log" || true
  done
done
exit $status
