#!/usr/bin/env bash
# Films a crossing in the real game on a machine with no screen (see film.gd):
#   tests/level/crossing/film.sh OUT-DIR [eye|above ...]
# writes OUT-DIR/<view>.mp4 (1280x720, 30 fps) and OUT-DIR/<view>/frame_NNNN.png.
# FILM_LOOK=plain films the plain grey world (no dressing); FILM_DRY=1 films World 2's look
# (dry_run); FILM_SLIDE=1 films the slide fixture. Views: eye, above, signal, ride (see film.gd).
# FILM_BOT=1 runs film_bot.gd instead: the level bot on the crossing-and-bend fixture,
# views bot, late, behind (see film_bot.gd).
# Needs what tools/record.sh needs (tools/capture/setup.sh installs it).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
die() { echo "film: ERROR: $*" >&2; exit 1; }
[ $# -ge 1 ] || die "usage: tests/level/crossing/film.sh OUT-DIR [eye|above|signal ...]"
mkdir -p "$1"
out="$(cd "$1" && pwd)"
shift
views=("$@")
[ ${#views[@]} -gt 0 ] || views=(eye above)
godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
cap="${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then for x in "$cap"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done; fi
[ -n "$xvfb" ] || die "Xvfb is missing (run tools/capture/setup.sh)"
icd=""
for f in "$cap"/lavapipe-*/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.json; do [ -r "$f" ] && { icd="$f"; break; }; done
[ -n "$icd" ] || die "the lavapipe Vulkan driver is missing (run tools/capture/setup.sh)"
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-film.XXXXXX")"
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
    --script "res://tests/level/crossing/film${FILM_BOT:+_bot}.gd" -- --out="$out/$view" --view="$view" ${FILM_LOOK:+--look-$FILM_LOOK} ${FILM_DRY:+--dry} ${FILM_SLIDE:+--slide} >"$out/$view.log" 2>&1
  code=$?
  set -e
  kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  xvfb_pid=""
  [ "$code" -eq 0 ] && ! grep -qE "SCRIPT ERROR|Parse Error" "$out/$view.log" || { tail -30 "$out/$view.log" >&2; die "Godot failed for $view (exit $code)"; }
  grep -E '^FILM' "$out/$view.log" || true
  ffmpeg -loglevel error -y -framerate 30 -i "$out/$view/frame_%04d.png" -c:v libx264 -pix_fmt yuv420p -crf 20 "$out/$view.mp4"
  echo "film: $out/$view.mp4"
done
