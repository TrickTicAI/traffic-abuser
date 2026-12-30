#!/usr/bin/env bash
# Stills of the first-person hands in real runs (tools/capture/hands_stills.gd),
# at 1280x720 on a machine with no screen: the game renders with its own
# renderer (Forward+, Vulkan) on the Mesa lavapipe CPU driver into a private
# virtual X server (Xvfb), as tools/record.sh does. First time on a host:
# tools/capture/setup.sh.
#
#   tools/capture/hands-stills.sh OUT-DIR [PASS ...]
#
# A pass is fov70, fov90, fov110, night (90 degrees under a stand-in night) or
# compat (90 degrees in the Compatibility renderer, OpenGL on Mesa llvmpipe);
# fov90, fov70, fov110 and night by default. Writes OUT-DIR/<pass>/NN-<clip>-<n>.png and events.json.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
die() { echo "hands-stills: ERROR: $*" >&2; exit 1; }
[ $# -ge 1 ] || die "usage: tools/capture/hands-stills.sh OUT-DIR [fov70|fov90|fov110|night ...]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
shift
passes=("$@")
[ ${#passes[@]} -gt 0 ] || passes=(fov90 fov70 fov110 night)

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
command -v xauth >/dev/null || die "xauth is missing"

tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-hands.XXXXXX")"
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

w=1280 h=720
for pass in "${passes[@]}"; do
  render=(--rendering-driver vulkan --rendering-method forward_plus)
  case "$pass" in
    compat) args=(--fov=90 --seconds=12); render=(--rendering-driver opengl3 --rendering-method gl_compatibility) ;;
    fov70) args=(--fov=70) ;;
    fov90) args=(--fov=90) ;;
    fov110) args=(--fov=110) ;;
    night) args=(--fov=90 --night) ;;
    *) die "unknown pass '$pass'" ;;
  esac
  dir="$out/$pass"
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
    timeout -k 15 1800 "$godot" --path "$here" --display-driver x11 "${render[@]}" \
    --resolution "${w}x${h}" --position 0,0 --fixed-fps 30 \
    --script res://tools/capture/hands_stills.gd -- --out="$dir" "${args[@]}" >"$tmp/godot-$pass.log" 2>&1
  code=$?
  set -e
  kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  xvfb_pid=""
  if [ "$code" -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$tmp/godot-$pass.log"; then
    grep -v '^\s*$' "$tmp/godot-$pass.log" | tail -30 >&2
    die "Godot failed in pass $pass (exit $code)"
  fi
  grep -m1 -E '^(Vulkan|OpenGL)' "$tmp/godot-$pass.log" || true
  echo "hands-stills: $pass: $(ls "$dir"/*.png | wc -l) pictures in $dir"
done
