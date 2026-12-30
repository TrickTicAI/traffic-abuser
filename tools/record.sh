#!/usr/bin/env bash
# Record a 1280x720, 30 fps H.264 MP4 of a Traffic Abuser run on a machine with
# no screen. The game renders with its own renderer (Forward+, Vulkan) on the
# Mesa lavapipe CPU driver into a private virtual X server (Xvfb), and Godot's
# Movie Maker writes one frame per 1/30 s of game time, however slow the
# rendering is. The video's length is the game time, not the wall time.
#
#   tools/record.sh OUT.mp4 [game arguments...]
#   tools/record.sh /tmp/run.mp4 --track=a --bot=random --seed=3 --seconds=20
#
# The game arguments are the ones the game takes after `--` (see src/game.gd);
# one of --seconds=N or --quit-on-end is required, so the run ends. Prints the
# game's TA_RESULT line on stdout and a summary on stderr; exits non-zero with a
# message when anything fails. First time on a host: tools/capture/setup.sh.
#
# Environment (all optional):
#   GODOT                  Godot binary (default: godot on PATH, then ~/.local/bin/godot)
#   TA_RECORD_TIMEOUT      wall-clock limit in seconds (default 180 + 40 per game second)
#   TA_RECORD_VK_ICD       Vulkan driver manifest (default: lavapipe from setup.sh, else the system's)
#   TA_RECORD_PROJECT      record another Godot project (used by tools/capture/audio-check.sh)
#   TA_RECORD_GAME         record an exported game instead: the path of its executable
#                          (traffic-abuser.x86_64 in an unpacked Linux zip). It runs from
#                          its own folder with an empty home folder, so no save is touched;
#                          nothing is imported (used by the release checks)
#   LP_NUM_THREADS         lavapipe render threads (default: lavapipe's own choice)
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project="${TA_RECORD_PROJECT:-$here}"
W=1280 H=720 FPS=30

say() { echo "record: $*" >&2; }
die() { echo "record: ERROR: $*" >&2; exit 1; }
need_setup() { die "$* -- run $here/tools/capture/setup.sh first"; }

[ $# -ge 1 ] || die "usage: tools/record.sh OUT.mp4 [game arguments...] (for example --track=a --bot=random --seconds=20)"
out="$1"
shift
case "$out" in *.mp4) ;; *) die "the output must be an .mp4 file, got '$out'" ;; esac
out_dir="$(dirname "$out")"
[ -d "$out_dir" ] && [ -w "$out_dir" ] || die "the output folder '$out_dir' does not exist or is not writable"
out="$(cd "$out_dir" && pwd)/$(basename "$out")"

seconds=""
quit_on_end=0
for a in "$@"; do
  case "$a" in
    --seconds=*) seconds="${a#--seconds=}" ;;
    --quit-on-end) quit_on_end=1 ;;
    --seconds) die "write --seconds=N (with '='), the game reads only that form" ;;
  esac
done
if [ -n "$seconds" ]; then
  [[ "$seconds" =~ ^[0-9]+([.][0-9]+)?$ ]] && [ "$(awk -v s="$seconds" 'BEGIN{print (s>0)}')" = 1 ] \
    || die "--seconds must be a positive number, got '$seconds'"
elif [ "$quit_on_end" = 0 ]; then
  die "give --seconds=N or --quit-on-end, or the game never ends"
fi

# Tools
godot="${GODOT:-$(command -v godot || true)}"
[ -n "$godot" ] || godot="$HOME/.local/bin/godot"
[ -x "$godot" ] || die "Godot not found (set GODOT, or put godot on PATH or at ~/.local/bin/godot)"
xvfb="$(command -v Xvfb || true)"
if [ -z "$xvfb" ]; then
  for x in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/xvfb-*/usr/bin/Xvfb; do [ -x "$x" ] && xvfb="$x"; done
fi
[ -n "$xvfb" ] || need_setup "Xvfb is not installed"
for tool in xauth xkbcomp ffmpeg ffprobe; do
  command -v "$tool" >/dev/null || need_setup "$tool is missing"
done
icd="${TA_RECORD_VK_ICD:-}"
if [ -z "$icd" ]; then
  # setup.sh's copy first (the same driver on the host and in validation pods), then the system's.
  for f in "${TA_CAPTURE_HOME:-$HOME/.local/opt/ta-capture}"/lavapipe-*/lvp_icd.json \
    /usr/share/vulkan/icd.d/lvp_icd.json /usr/share/vulkan/icd.d/lvp_icd.x86_64.json; do
    [ -r "$f" ] && { icd="$f"; break; }
  done
fi
[ -n "$icd" ] && [ -r "$icd" ] || need_setup "the lavapipe Vulkan driver is missing"
game_exe="${TA_RECORD_GAME:-}"
if [ -n "$game_exe" ]; then
  [ -x "$game_exe" ] || die "TA_RECORD_GAME '$game_exe' is not an executable"
  game_exe="$(cd "$(dirname "$game_exe")" && pwd)/$(basename "$game_exe")"
else
  [ -f "$project/project.godot" ] || die "no Godot project at $project"
fi

limit="${TA_RECORD_TIMEOUT:-}"
if [ -z "$limit" ]; then
  if [ -n "$seconds" ]; then limit="$(awk -v s="$seconds" 'BEGIN{printf "%d", 180 + 40 * s}')"; else limit=3600; fi
fi

# Private scratch; everything started here is stopped and removed on exit.
tmp="$(mktemp -d "${TMPDIR:-/tmp}/ta-record.XXXXXX")"
xvfb_pid=""
godot_pid=""
cleanup() {
  local code=$?
  trap - EXIT INT TERM HUP
  [ -n "$godot_pid" ] && kill "$godot_pid" 2>/dev/null && wait "$godot_pid" 2>/dev/null
  [ -n "$xvfb_pid" ] && kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
  rm -rf "$tmp"
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
started="$(date +%s.%N)"

# Import (fast when up to date). Serialised per project, so parallel recordings
# of one checkout do not import at the same time.
if [ -z "$game_exe" ]; then
  (
    flock 9
    timeout 900 "$godot" --headless --path "$project" --import >"$tmp/import.log" 2>&1
  ) 9<"$project" || { tail -30 "$tmp/import.log" >&2; die "the Godot import failed (log above)"; }
  if grep -E "SCRIPT ERROR|Parse Error" "$tmp/import.log" >&2; then die "the project has script errors"; fi
fi

# A private X server on a free display (Xvfb picks it and reports it on fd 3),
# reachable only through the unix socket and with a random cookie.
cookie="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
export XAUTHORITY="$tmp/xauth"
: >"$XAUTHORITY"
xauth -q -f "$XAUTHORITY" add "ta-record/unix:0" . "$cookie"
mkfifo "$tmp/displayfd"
"$xvfb" -displayfd 3 -nolisten tcp -auth "$XAUTHORITY" -noreset -screen 0 "${W}x${H}x24" \
  3>"$tmp/displayfd" >"$tmp/xvfb.log" 2>&1 &
xvfb_pid=$!
display=""
read -r -t 30 display <"$tmp/displayfd" || true
[[ "$display" =~ ^[0-9]+$ ]] || { tail -20 "$tmp/xvfb.log" >&2; die "Xvfb did not start (log above)"; }
xauth -q -f "$XAUTHORITY" add ":$display" . "$cookie"
export DISPLAY=":$display"
unset WAYLAND_DISPLAY
say "virtual display $DISPLAY; recording (wall-clock limit ${limit}s)"

# Render. Movie Maker forces fixed steps: 30 frames per game second, four of
# the game's 120 Hz physics ticks per frame. Audio goes into the AVI as PCM.
set +e
if [ -n "$game_exe" ]; then
  mkdir -p "$tmp/home"
  (cd "$(dirname "$game_exe")" && HOME="$tmp/home" XDG_DATA_HOME="$tmp/home/.local/share" XDG_CONFIG_HOME="$tmp/home/.config" \
    XDG_CACHE_HOME="$tmp/home/.cache" VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
    exec timeout -k 15 "$limit" "$game_exe" \
    --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
    --resolution "${W}x${H}" --fixed-fps "$FPS" --write-movie "$tmp/movie.avi" \
    --log-file "$tmp/godot-file.log" -- "$@") >"$tmp/godot.log" 2>&1 &
else
  VK_DRIVER_FILES="$icd" VK_ICD_FILENAMES="$icd" \
    timeout -k 15 "$limit" "$godot" --path "$project" \
    --display-driver x11 --rendering-driver vulkan --rendering-method forward_plus \
    --resolution "${W}x${H}" --fixed-fps "$FPS" --write-movie "$tmp/movie.avi" \
    --log-file "$tmp/godot-file.log" -- "$@" >"$tmp/godot.log" 2>&1 &
fi
godot_pid=$!
wait "$godot_pid"
code=$?
godot_pid=""
set -e
kill "$xvfb_pid" 2>/dev/null && wait "$xvfb_pid" 2>/dev/null
xvfb_pid=""

fail_log() { grep -v '^\s*$' "$tmp/godot.log" | tail -30 >&2; die "$*"; }
[ "$code" -ne 124 ] || fail_log "the game ran past the ${limit}s wall-clock limit (TA_RECORD_TIMEOUT); log above"
[ "$code" -eq 0 ] || fail_log "Godot exited with code $code (log above)"
if grep -E "SCRIPT ERROR|Parse Error" "$tmp/godot.log" >&2; then fail_log "the game reported script errors"; fi
renderer="$(grep -m1 -E '^(Vulkan|OpenGL)' "$tmp/godot.log" || true)"
case "$renderer" in
  *Forward+*) ;;
  "") fail_log "Godot did not report a renderer" ;;
  *) say "WARNING: not the Forward+ renderer: $renderer" ;;
esac
result="$(grep -m1 '^TA_RESULT ' "$tmp/godot.log" || true)"
[ -n "$result" ] || [ -n "${TA_RECORD_PROJECT:-}" ] || fail_log "the game printed no TA_RESULT line"
[ -s "$tmp/movie.avi" ] || fail_log "Godot wrote no movie"

# Keep the audio track only if the game made a sound.
audio=()
audio_note="none (the game was silent)"
if [ -n "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$tmp/movie.avi")" ]; then
  peak="$(ffmpeg -nostdin -hide_banner -i "$tmp/movie.avi" -map 0:a:0 -af volumedetect -f null - 2>&1 \
    | sed -n 's/.*max_volume: \(-\?[0-9.inf]*\) dB.*/\1/p' | tail -1)"
  if [ -n "$peak" ] && [ "$peak" != "-inf" ] && awk -v p="$peak" 'BEGIN{exit !(p > -90)}'; then
    audio=(-map 0:a:0 -c:a aac -b:a 160k)
    audio_note="AAC (peak ${peak} dB)"
  fi
fi

# With --seconds=N the video is cut to N seconds. After its time limit the
# game waits for the audio thread to let go of its sounds before it quits,
# and that wait runs on the real clock: Movie Maker goes on writing frames
# meanwhile, a few or many with the host's speed (7 on this host).
cut=()
if [ -n "$seconds" ]; then cut=(-t "$seconds"); fi

say "encoding H.264"
ffmpeg -nostdin -v error -y -i "$tmp/movie.avi" "${cut[@]}" -map 0:v:0 "${audio[@]}" \
  -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -r "$FPS" -movflags +faststart \
  "$tmp/out.mp4" || die "ffmpeg could not encode the video"

# Check what we made before handing it over.
probe="$(ffprobe -v error -select_streams v:0 -count_packets \
  -show_entries stream=codec_name,width,height,r_frame_rate,nb_read_packets -of default=nw=1 "$tmp/out.mp4")"
val() { echo "$probe" | sed -n "s/^$1=//p"; }
[ "$(val codec_name)" = h264 ] && [ "$(val width)" = "$W" ] && [ "$(val height)" = "$H" ] && [ "$(val r_frame_rate)" = "$FPS/1" ] \
  || die "the encoded video is not H.264 ${W}x${H} at $FPS fps: $(echo "$probe" | tr '\n' ' ')"
frames="$(val nb_read_packets)"
if [ -n "$seconds" ]; then
  want="$(awk -v s="$seconds" -v f="$FPS" 'BEGIN{printf "%d", s * f + 0.5}')"
  # With --quit-on-end as well, the run may end before the limit: shorter is right.
  awk -v a="$frames" -v b="$want" -v q="$quit_on_end" 'BEGIN{d=a-b; exit !(d <= 1 && (d >= -1 || q == 1))}' \
    || die "the video has $frames frames, expected $want (${seconds}s at $FPS fps)"
fi
mv -f "$tmp/out.mp4" "$out"

[ -z "$result" ] || echo "$result"
wall="$(awk -v a="$started" -v b="$(date +%s.%N)" 'BEGIN{printf "%.1f", b - a}')"
length="$(awk -v n="$frames" -v f="$FPS" 'BEGIN{printf "%.2f", n / f}')"
say "wrote $out: H.264 ${W}x${H} $FPS fps, ${length}s ($frames frames), audio: $audio_note"
say "renderer: $renderer"
say "wall time ${wall}s ($(awk -v w="$wall" -v l="$length" 'BEGIN{printf "%.1f", w / l}')s per second of video)"
