#!/usr/bin/env bash
# Screenshots of the game's face as the game draws it (tools/capture/face_shots.gd):
# the loading sign of the boot scene, the main menu on a fresh save and with
# progress (focus on Continue, then Levels) and the pause menu, at each size.
# Renders with the game's own renderer on lavapipe in a private Xvfb, like
# tools/record.sh (run tools/capture/setup.sh once per machine).
#
#   tools/capture/face.sh OUT-FOLDER [sizes]
#   tools/capture/face.sh .local/face/shots "1920x1080"
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="${1:?usage: face.sh OUT-FOLDER [sizes]}"
sizes="${2:-1280x720 1920x1080 2560x1440}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
godot="${GODOT:-$(command -v godot || echo "$HOME/.local/bin/godot")}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
  for x in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || { echo "face: Xvfb missing; run tools/capture/setup.sh" >&2; exit 1; }
icd=""
for f in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
  [ -r "$f" ] && { icd="$f"; break; }
done
[ -n "$icd" ] || { echo "face: lavapipe missing; run tools/capture/setup.sh" >&2; exit 1; }

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-face.XXXXXX")"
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
for size in $sizes; do
  echo "face: $size" >&2
  VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" timeout 900 "$godot" --path "$here" \
    --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
    --resolution "$size" --position 0,0 --script res://tools/capture/face_shots.gd -- \
    --out="$out" >"$tmp/godot.log" 2>&1 || { tail -20 "$tmp/godot.log" >&2; status=1; }
  grep -E "SCRIPT ERROR|Parse Error" "$tmp/godot.log" >&2 && status=1
  grep '^FACE_SHOT ' "$tmp/godot.log" || true
done
exit $status
