#!/usr/bin/env bash
# Stills of the roof drum and road-end edges in the real game on a machine with no screen (see still.gd):
#   tests/level/hazards3/still.sh OUT-DIR [roofdrum|trench ...]
# writes OUT-DIR/<shot>/still-*.png and OUT-DIR/<shot>/frame_NNNN.png (1280x720). Labelled AUTOMATED on every frame.
# Needs what tools/record.sh needs (tools/capture/setup.sh installs it).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
die() { echo "still: ERROR: $*" >&2; exit 1; }
[ $# -ge 1 ] || die "usage: tests/level/hazards3/still.sh OUT-DIR [roofdrum|trench ...]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
shift
views=("$@")
[ ${#views[@]} -gt 0 ] || views=(roofdrum trench)
godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
cap="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then for x in "$cap"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done; fi
[ -n "$xvfb" ] || die "Xvfb is missing (run tools/capture/setup.sh)"
icd=""
for f in "$cap"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json; do [ -r "$f" ] && { icd="$f"; break; }; done
[ -n "$icd" ] || die "the lavapipe Vulkan driver is missing (run tools/capture/setup.sh)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-still.XXXXXX")"
xvfb_pid=""
cleanup() { [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null; rm -rf "$tmp"; }
trap cleanup EXIT
( flock 9; timeout 900 "$godot" --headless --path "$here" --import >"$tmp/import.log" 2>&1 ) 9<"$here" || die "the Godot import failed"
for view in "${views[@]}"; do
  rm -rf "${out:?}/$view"
  mkdir -p "$out/$view"
  cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
  export XAUTHORITY="$tmp/xauth"
  : >"$XAUTHORITY"
  rm -f "$tmp/displayfd"
  mkfifo "$tmp/displayfd"
  "$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 1280x720x24 3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
  xvfb_pid=$!
  display=""
  read -r -t 30 display <"$tmp/displayfd" || true
  [[ "$display" =~ ^[0-9]+$ ]] || die "Xvfb did not start"
  xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
  set +e
  DISPLAY=":$display" WAYLAND_DISPLAY="" VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
    timeout -k 15 3600 "$godot" --path "$here" --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
    --resolution 1280x720 --position 0,0 --fixed-fps 30 \
    --script res://tests/level/hazards3/still.gd -- --out="$out/$view" --shot="$view" >"$out/$view.log" 2>&1
  code=$?
  set -e
  kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  xvfb_pid=""
  [ "$code" -eq 0 ] && ! grep -qE "SCRIPT ERROR|Parse Error" "$out/$view.log" || { tail -30 "$out/$view.log" >&2; die "Godot failed for $view (exit $code)"; }
  grep -E '^(STILL|SHOT)' "$out/$view.log" || true
  echo "still: $out/$view"
done
