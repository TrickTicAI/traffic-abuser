#!/usr/bin/env bash
# Pictures of a level's look, with the project's capture method (Xvfb and the
# software renderer, like tools/record.sh). Not a real graphics card: the
# pictures show what is drawn, the timings are only relative.
#
#   tools/look/capture.sh stills LEVEL OUT_DIR [game args]   five stills from the runner bot's eye
#   tools/look/capture.sh fly LEVEL OUT.mp4 [game args]      a camera flight along the road, nobody playing
#   tools/look/capture.sh measure LEVEL - [game args]        the flight unrecorded: draw calls and render time (TA_LOOK)
#   tools/look/capture.sh pieces LEVEL OUT_DIR --look-at=S[,S] --look-pieces=NAME:AHEAD:RIGHT:UP:TURN,...
#                                                             each named model stood on the road at S, from a trailer roof AHEAD m before it
#
# LEVEL is a level file under levels/ (w1/01_clock_in). Game args worth knowing:
# --look-plain (the plain grey look the game had before), --quality=low|medium|high, --difficulty=...,
# --look-at=120,400 (where the stills are taken), --look-speed=45.
# TA_RENDERER=gl_compatibility uses the Compatibility renderer.
set -euo pipefail
cd "$(dirname "$0")/../.."
MODE="${1:?stills or fly}"; LEVEL="${2:?level, for example w1/01_clock_in}"; OUT="${3:?where the pictures go}"
shift 3
here="$(pwd)"
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
if [ "$MODE" = fly ]; then
	# The flight ends itself past the gate.
	exec "$here/tools/record.sh" "$OUT" --level="res://levels/$LEVEL.gd" --look=fly --quit-on-end "$@"
fi
[ "$MODE" = stills ] || [ "$MODE" = measure ] || [ "$MODE" = pieces ] || { echo "unknown mode $MODE (stills, fly, measure or pieces)" >&2; exit 2; }
run_args=(--bot=runner --look=stills --look-out="$OUT")
# measure: the flight at double speed with no recording; OUT is not written, the TA_LOOK line is the result.
[ "$MODE" = measure ] && run_args=(--look=fly --look-speed=90)
[ "$MODE" = pieces ] && run_args=(--look=fly --look-out="$OUT")
godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
icd="${TA_RECORD_VK_ICD:-}"
if [ -z "$icd" ]; then
	for f in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/lavapipe-*/lvp_icd.json \
		/usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
		[ -r "$f" ] && { icd="$f"; break; }
	done
fi
[ -n "$icd" ] || { echo "the lavapipe Vulkan driver is missing (run tools/capture/setup.sh)" >&2; exit 1; }
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
	for x in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || { echo "Xvfb is missing (run tools/capture/setup.sh)" >&2; exit 1; }
renderer="${TA_RENDERER:-forward_plus}"
driver=vulkan
[ "$renderer" = gl_compatibility ] && driver=opengl3
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-look.XXXXXX")"
xvfb_pid=""
cleanup() {
	[ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
	rm -rf "$tmp"
}
trap cleanup EXIT
[ "$MODE" = stills ] && mkdir -p "$OUT"
# A private X server on a free display, as tools/record.sh does.
cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export XAUTHORITY="$tmp/xauth"
: >"$XAUTHORITY"
mkfifo "$tmp/displayfd"
"$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 1280x720x24 3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
xvfb_pid=$!
display=""
read -r -t 30 display <"$tmp/displayfd" || true
[[ "$display" =~ ^[0-9]+$ ]] || { tail -20 "$tmp/xvfb.log" >&2; echo "Xvfb did not start" >&2; exit 1; }
xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
log="$tmp/godot.log"
# A fixed frame rate keeps the bot's run the same however slow the software renderer is.
set +e
DISPLAY=":$display" WAYLAND_DISPLAY="" LIBGL_ALWAYS_SOFTWARE=1 VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
	timeout -k 15 "${TA_LOOK_TIMEOUT:-3000}" "$godot" --path "$here" --display-driver x11 --rendering-driver "$driver" \
	--rendering-method "$renderer" --audio-driver Dummy --resolution 1280x720 --position 0,0 --fixed-fps 30 -- \
	--level="res://levels/$LEVEL.gd" "${run_args[@]}" --seconds=400 "$@" >"$log" 2>&1
set -e
grep -E "^TA_LOOK |SCRIPT ERROR|^ERROR" "$log" | cut -c1-2500 || true
grep -q "^TA_RESULT " "$log" || { echo "no TA_RESULT line: the run did not end cleanly" >&2; tail -20 "$log" >&2; exit 1; }
